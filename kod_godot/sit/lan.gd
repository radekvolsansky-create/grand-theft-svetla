extends Node
## Playing together without the internet (an aeroplane, a cottage): one device, best the phone that makes the hotspot, is the server and the
## others find it by themselves. The server is a tiny MQTT broker in the game: it only passes sealed packets on, so everything else
## (net.gd, mqtt.gd) works the same as over the internet. Nothing is broadcast that a tablet would need a special permission to hear:
## who looks for the server asks every address of his own small network, the server answers him directly.

const PORT := 18890                      # websocket
const ASK := 18891                       # udp
const Q := "GTS-LAN?1"
const A := "GTS-LAN!1"
const MOST := 24                         # connections
const BIG := 6000                        # bytes in one packet

static var me: Node
var found := ""                          # address of the server
var hosting := false
var seeking := false
var _tcp: TCPServer
var _udp: PacketPeerUDP
var _seek: PacketPeerUDP
var _wait: Array = []                    # [stream or peer, since]
var _cl: Array = []                      # {ws, buf, subs, will, heard, up}
var _kept := {}
var _at := 0
var _next := 0


static func get_me() -> Node:
	if not is_instance_valid(me):
		me = (load("res://scripts/net/lan.gd") as Script).new()
		me.name = "Lan"
		(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(me)
	return me


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


## Called with the settings
static func apply(on: bool) -> void:
	if not on and not is_instance_valid(me):
		return
	var l := get_me()
	if on and not l.hosting:
		l._host()
	elif not on and l.hosting:
		l._close()


func _host() -> void:
	_tcp = TCPServer.new()
	_udp = PacketPeerUDP.new()
	if _tcp.listen(PORT) != OK or _udp.bind(ASK) != OK:
		_close()
		return
	hosting = true
	found = "127.0.0.1"


func _close() -> void:
	for c: Dictionary in _cl:
		c["ws"].close()
	_cl.clear()
	_wait.clear()
	_kept.clear()
	if _tcp:
		_tcp.stop()
	if _udp:
		_udp.close()
	_tcp = null
	_udp = null
	hosting = false
	found = ""


func count() -> int:
	return _cl.size()


## Looks for a server while there is no connection
func seek(on: bool) -> void:
	if hosting or on == seeking:
		return
	seeking = on
	_at = 0
	if on:
		found = ""
	elif _seek:
		_seek.close()
		_seek = null


func _exit_tree() -> void:
	_close()


func _process(_d: float) -> void:
	var now := Time.get_ticks_msec()
	if hosting:
		_serve(now)
	elif seeking:
		_look(now)


# ------------------------------------------------------------------------------------- finding it
func _look(now: int) -> void:
	if _seek == null:
		_seek = PacketPeerUDP.new()
		if _seek.bind(0) != OK:
			_seek = null
			return
		_seek.set_broadcast_enabled(true)
	while _seek.get_available_packet_count() > 0:
		var p := _seek.get_packet().get_string_from_ascii()
		if p == A:
			found = _seek.get_packet_ip()
			seeking = false
			_seek.close()
			_seek = null
			return
	if now < _next:
		return
	_next = now + 60                                        # a few addresses at a time, the whole network in two seconds
	var nets := {}
	for a: String in IP.get_local_addresses():
		var s := a.split(".")
		if s.size() == 4 and (s[0] == "10" or s[0] == "192" and s[1] == "168" or s[0] == "172" and int(s[1]) > 15 and int(s[1]) < 32 or OS.has_environment("GTS_ANYNET") and s[0] != "127"):
			nets["%s.%s.%s." % [s[0], s[1], s[2]]] = true
	for n: String in nets:
		for i in 9:
			var k := (_at + i) % 255 + 1
			_seek.set_dest_address(n + str(k), ASK)
			_seek.put_packet(Q.to_ascii_buffer())
	_at = (_at + 9) % 255
	if _at < 9:
		_next = now + 1500


# ------------------------------------------------------------------------------------- the server
func _serve(now: int) -> void:
	while _udp.get_available_packet_count() > 0:
		if _udp.get_packet().get_string_from_ascii() == Q:
			_udp.set_dest_address(_udp.get_packet_ip(), _udp.get_packet_port())
			_udp.put_packet(A.to_ascii_buffer())
	while _tcp.is_connection_available():
		var t := _tcp.take_connection()
		if _cl.size() >= MOST:
			t.disconnect_from_host()
			continue
		t.set_no_delay(true)
		var ws := WebSocketPeer.new()
		ws.supported_protocols = PackedStringArray(["mqtt"])
		ws.inbound_buffer_size = 1 << 16
		ws.outbound_buffer_size = 1 << 17
		ws.max_queued_packets = 512
		if ws.accept_stream(t) == OK:
			_cl.append({"ws": ws, "buf": PackedByteArray(), "subs": [], "topic": "", "will": PackedByteArray(), "heard": now, "up": false})
	for c: Dictionary in _cl.duplicate():
		var ws: WebSocketPeer = c["ws"]
		ws.poll()
		var s := ws.get_ready_state()
		if s == WebSocketPeer.STATE_CLOSED or now - int(c["heard"]) > (45000 if c["up"] else 10000):
			_gone(c)
			continue
		if s != WebSocketPeer.STATE_OPEN:
			continue
		var n := 0
		while ws.get_available_packet_count() > 0 and n < 120:
			n += 1
			var b: PackedByteArray = c["buf"]
			b.append_array(ws.get_packet())
			c["buf"] = b
			c["heard"] = now
			if not _parse(c):
				_gone(c)
				break


func _gone(c: Dictionary) -> void:
	if not _cl.has(c):
		return
	_cl.erase(c)
	(c["ws"] as WebSocketPeer).close()
	if not (c["will"] as PackedByteArray).is_empty():           # he fell out without a goodbye: his last will is told to the others
		_send(c["topic"], c["will"], null)


static func _packet(head: int, body: PackedByteArray) -> PackedByteArray:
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


func _send(topic: String, data: PackedByteArray, _from) -> void:
	var t := topic.to_utf8_buffer()
	var b := PackedByteArray([t.size() >> 8, t.size() & 255])
	b.append_array(t)
	b.append_array(data)
	b = _packet(0x30, b)
	for c: Dictionary in _cl:
		var ws: WebSocketPeer = c["ws"]
		if topic in c["subs"] and ws.get_ready_state() == WebSocketPeer.STATE_OPEN and ws.get_current_outbound_buffered_amount() < 60000:
			ws.send(b)


static func _text(b: PackedByteArray, at: int, end: int) -> Array:            # [bytes, where the next one begins] or []
	if at + 2 > end:
		return []
	var n := b[at] << 8 | b[at + 1]
	return [b.slice(at + 2, at + 2 + n), at + 2 + n] if at + 2 + n <= end else []


## Takes whole packets out of the buffer. False = goodbye or nonsense.
func _parse(c: Dictionary) -> bool:
	var b: PackedByteArray = c["buf"]
	var ws: WebSocketPeer = c["ws"]
	var at := 0
	while b.size() - at >= 2:
		var n := 0
		var i := 0
		var whole := false
		while at + 1 + i < b.size() and i < 4:
			var d := b[at + 1 + i]
			n |= (d & 127) << (7 * i)
			i += 1
			if d < 128:
				whole = true
				break
		if not whole:
			if i >= 4:
				return false
			break
		if n > BIG:
			return false
		var from := at + 1 + i
		var end := from + n
		if b.size() < end:
			break
		var head := b[at]
		at = end
		var kind := head >> 4
		if kind != 1 and not c["up"]:
			return false
		match kind:
			1:                                       # CONNECT: name, level, flags, keepalive, id, will
				var q := _text(b, from, end)
				if q.is_empty() or int(q[1]) + 4 > end:
					return false
				var flags := b[int(q[1]) + 1]
				q = _text(b, int(q[1]) + 4, end)
				if q.is_empty():
					return false
				if flags & 4:
					var wt := _text(b, q[1], end)
					var wd := _text(b, wt[1], end) if not wt.is_empty() else []
					if wd.is_empty():
						return false
					c["topic"] = (wt[0] as PackedByteArray).get_string_from_utf8()
					c["will"] = wd[0]
				c["up"] = true
				ws.send(PackedByteArray([0x20, 2, 0, 0]))
			3:
				var q := _text(b, from, end)
				if q.is_empty() or head & 6:
					return false
				var t := (q[0] as PackedByteArray).get_string_from_utf8()
				var data := b.slice(q[1], end)
				if head & 1 and (_kept.size() < 20 or _kept.has(t)):
					_kept[t] = data
				_send(t, data, c)
			8:                                       # SUBSCRIBE
				if n < 5:
					return false
				var ok := PackedByteArray([b[from], b[from + 1]])
				var p := from + 2
				var fresh: Array = []
				while p < end:
					var q := _text(b, p, end)
					if q.is_empty() or c["subs"].size() > 8:
						return false
					p = int(q[1]) + 1
					fresh.append((q[0] as PackedByteArray).get_string_from_utf8())
					c["subs"].append(fresh[-1])
					ok.append(0)
				ws.send(_packet(0x90, ok))
				for t: String in fresh:
					if _kept.has(t):
						var tb := t.to_utf8_buffer()
						var k := PackedByteArray([tb.size() >> 8, tb.size() & 255])
						k.append_array(tb)
						k.append_array(_kept[t])
						ws.send(_packet(0x31, k))
			12:
				ws.send(PackedByteArray([0xD0, 0]))
			14:
				c["will"] = PackedByteArray()
				return false
			_:
				return false
	c["buf"] = b.slice(at) if at < b.size() else PackedByteArray()
	return true
