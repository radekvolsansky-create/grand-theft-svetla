extends RefCounted
## A small MQTT 3.1.1 client over WebSocket: one topic, QoS 0, last will, keepalive, reconnecting with growing pauses.

const KEEP := 20                  # seconds, told to the broker
const LIMIT := 60                 # packets handled in one frame; the rest of a flood is thrown away
enum {IDLE, SOCKET, HANDSHAKE, UP}

var url := ""
var user := ""
var password := ""
var topic := ""
var will := Callable()            # () -> PackedByteArray, asked for before every connection
var on_up := Callable()
var on_down := Callable()
var on_data := Callable()         # (PackedByteArray)
var kept := ""                    # a second topic with one message that the broker keeps
var on_kept := Callable()         # (PackedByteArray)
var state := IDLE
var fails := 0
var lazy := false                 # another connection works: try only once a minute
var _ws: WebSocketPeer
var _buf := PackedByteArray()
var _next := 0                    # when to try again (ms)
var _t := 0                       # since when the current step lasts
var _ping := 0
var _heard := 0
var _topic := PackedByteArray()
var _stop := false


func start() -> void:
	_stop = false
	_topic = topic.to_utf8_buffer()
	_next = 0


func stop() -> void:
	_stop = true
	if _ws and state == UP:
		_ws.send(PackedByteArray([0xE0, 0]))        # a proper goodbye: the broker forgets the last will
	if _ws:
		_ws.close()
		_ws.poll()
	_ws = null
	state = IDLE


func up() -> bool:
	return state == UP


func _str(s: PackedByteArray) -> PackedByteArray:
	var b := PackedByteArray([s.size() >> 8, s.size() & 255])
	b.append_array(s)
	return b


func _packet(head: int, body: PackedByteArray) -> PackedByteArray:
	var b := PackedByteArray([head])
	var n := body.size()
	while true:
		var d := n & 127
		n >>= 7
		b.append(d | (128 if n > 0 else 0))
		if n == 0:
			break
	b.append_array(body)
	return b


## Something still waits to be sent
func busy() -> bool:
	return _ws != null and _ws.get_current_outbound_buffered_amount() > 0


func publish(data: PackedByteArray) -> void:
	if state != UP or _ws.get_current_outbound_buffered_amount() > 16384:       # a slow line: old positions are of no use
		return
	var b := _str(_topic)
	b.append_array(data)
	_ws.send(_packet(0x30, b))


## The message that stays with the broker for those who come later
func keep(data: PackedByteArray) -> void:
	if state != UP or kept == "" or _ws.get_current_outbound_buffered_amount() > 16384:
		return
	var b := _str(kept.to_utf8_buffer())
	b.append_array(data)
	_ws.send(_packet(0x31, b))


func _open(now: int) -> void:
	_ws = WebSocketPeer.new()
	_ws.supported_protocols = PackedStringArray(["mqtt"])
	_ws.inbound_buffer_size = 1 << 17
	_ws.outbound_buffer_size = 1 << 16
	_ws.max_queued_packets = 1024
	_buf.clear()
	_t = now
	state = SOCKET
	if _ws.connect_to_url(url, TLSOptions.client() if url.begins_with("wss") else null) != OK:
		_drop(now)


func _drop(now: int) -> void:
	var was := state
	if _ws:
		_ws.close(-1)
	_ws = null
	state = IDLE
	fails += 1
	_next = now + 60000 if lazy else now + int(minf(12.0, pow(2.0, mini(fails, 4))) * randf_range(400.0, 1000.0))
	if was == UP and on_down.is_valid():
		on_down.call()


func poll() -> void:
	if _stop:
		return
	var now := Time.get_ticks_msec()
	if state == IDLE:
		if now >= _next:
			_open(now)
		return
	_ws.poll()
	var rs := _ws.get_ready_state()
	if rs == WebSocketPeer.STATE_CLOSED or state != UP and now - _t > 12000 or state == UP and now - _heard > (KEEP + 15) * 1000:
		_drop(now)
		return
	if rs != WebSocketPeer.STATE_OPEN:
		return
	if state == SOCKET:
		state = HANDSHAKE
		_ws.set_no_delay(true)
		_connect()
	if state == UP and now - _ping > KEEP * 500:
		_ping = now
		_ws.send(PackedByteArray([0xC0, 0]))
	var n := 0
	while _ws and _ws.get_available_packet_count() > 0:
		var d := _ws.get_packet()
		n += 1
		if n > LIMIT and state == UP:
			continue
		if _buf.is_empty():
			_buf = d
		else:
			_buf.append_array(d)
		_heard = now
		if not _parse(now):
			_drop(now)
			return


func _connect() -> void:
	var flags := 0x02 | 0x04                         # clean session, last will (QoS 0, not kept)
	if user != "":
		flags |= 0xC0
	var b := _str("MQTT".to_utf8_buffer())
	b.append_array([4, flags, 0, KEEP])
	b.append_array(_str(("gts" + Crypto.new().generate_random_bytes(9).hex_encode()).to_utf8_buffer()))
	b.append_array(_str(_topic))
	b.append_array(_str(will.call()))
	if user != "":
		b.append_array(_str(user.to_utf8_buffer()))
		b.append_array(_str(password.to_utf8_buffer()))
	_ws.send(_packet(0x10, b))


## Takes whole packets out of the buffer. False = nonsense, the connection is closed.
func _parse(now: int) -> bool:
	var at := 0
	while _buf.size() - at >= 2:
		var n := 0
		var i := 0
		var whole := false
		while at + 1 + i < _buf.size() and i < 4:
			var c := _buf[at + 1 + i]
			n |= (c & 127) << (7 * i)
			i += 1
			if c < 128:
				whole = true
				break
		if not whole:
			if i >= 4:
				return false
			break
		if n > 65536:
			return false
		var from := at + 1 + i
		if _buf.size() < from + n:
			break
		var head := _buf[at]
		at = from + n
		match head >> 4:
			2:                                       # CONNACK
				if n != 2 or _buf[from + 1] != 0 or state != HANDSHAKE:
					return false
				var b := PackedByteArray([0, 1])
				b.append_array(_str(_topic))
				b.append(0)
				if kept != "":
					b.append_array(_str(kept.to_utf8_buffer()))
					b.append(0)
				_ws.send(_packet(0x82, b))
			9:                                       # SUBACK
				if n < 3 or _buf[from + 2] > 2 or state != HANDSHAKE:
					return false
				state = UP
				_ping = now
				_t = now
				if on_up.is_valid():
					on_up.call()
				if _ws == null:
					return true
			3:                                       # PUBLISH
				if n < 2:
					return false
				var tl := _buf[from] << 8 | _buf[from + 1]
				var skip := 2 + tl + (2 if head & 6 else 0)
				if skip > n:
					return false
				if state == UP and n - skip <= 4096 and tl == kept.length() and kept != "" and _buf.slice(from + 2, from + 2 + tl).get_string_from_ascii() == kept:
					if n > skip:
						on_kept.call(_buf.slice(from + skip, from + n))
					if _ws == null:
						return true
				elif state == UP and n - skip <= 512 and tl == _topic.size() and _buf.slice(from + 2, from + 2 + tl) == _topic:
					on_data.call(_buf.slice(from + skip, from + n))
					if _ws == null:                  # somebody left the party meanwhile
						return true
			13:
				if now - _t > 20000:
					fails = 0                        # it held for a while: the next pause is short again
	_buf = _buf.slice(at) if at < _buf.size() else PackedByteArray()
	return true
