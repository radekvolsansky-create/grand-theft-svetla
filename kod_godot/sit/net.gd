extends Node
## The party: everybody with the same code meets here. Lives above the scenes, so changing the map or going to the menu keeps it.
## No server of ours and no accounts: sealed packets (wire.gd) go through public MQTT brokers, which see only a random topic name.
## Joining: everybody says HELLO with his session number and the numbers he has heard. Somebody counts as present only after
## he repeated OUR number, so recorded packets of an older evening are worthless; later each packet needs a higher counter.

const Wire := preload("res://scripts/net/wire.gd")
const Laps := preload("res://scripts/net/laps.gd")
const Mqtt := preload("res://scripts/net/mqtt.gd")
const Lan := preload("res://scripts/net/lan.gd")
## [address, user, password]. All of them are used at once, so that friends meet even if one is blocked or down.
## For the owner's own mosquitto leave one line: ["wss://example.cz:443/mqtt", "gts", "…"].
const BROKERS := [
	["wss://broker.emqx.io:8084/mqtt", "", ""],
	["wss://broker.hivemq.com:8884/mqtt", "", ""],
]
const OPEN := "VLASTNI-NAZEV-%04d"       # no signing in: whoever plays is in the same party; a full one sends to the next number
const FILE := "user://spolu.json"
const MAX := 16                      # players in a party, me included
const SILENT := 12000                # ms without a word: gone
const GRACE := 9000                 # ms somebody stays where he was when his connection breaks: most are back in a moment
const FAST := 100
const SLOW := 1000
const DELAY := 200.0                 # ms the friends are drawn in the past
const RING := 16
const COLORS := [Color("ff8a3c"), Color("5ec8ff"), Color("8ee05a"), Color("ff7fc0"), Color("ffd84a"), Color("b99bff"), Color("5fe0c0"), Color("ff6b5e")]


## A friend. The last positions are kept in fixed arrays, nothing is allocated while drawing.
class Peer:
	var pid := 0
	var nick := ""
	var look: Array = [0, 0, 0, 0]
	var look_n := 0                  # grows with every change of clothes
	var kit := {}                    # tuning of the car he drives
	var kit_n := 0
	var kit_b := PackedByteArray()
	var color := Color.WHITE
	var color_i := 0
	var now := Wire.State.new()      # the newest one
	var has := false
	var greet := -1
	var heard := 0
	var t := PackedFloat64Array()
	var p := PackedVector3Array()
	var r := PackedVector3Array()
	var head := -1
	var count := 0
	var off := 0.0
	var _ms := 0.0
	var late := 0.0                  # how irregularly his packets come (ms): on a hotspot they often wait and come in bunches
	var lag := INF                   # his clock behind ours as he is drawn: off + the delay, by itself more when they are late
	var _last := 0.0
	var cars: Array = []             # the last traffic he sent: [time, {index: ...}]
	var cars_at := -99999
	var cars_late := 140.0              # how old his packets of cars are when they come, the worst of late
	var gone := 0                    # since when nobody hears him (ms), 0 = he is here
	# result of sample()
	var pos := Vector3.ZERO
	var rot := Vector3.ZERO
	var vel := Vector3.ZERO

	func _init() -> void:
		t.resize(RING)
		p.resize(RING)
		r.resize(RING)

	## False when it is older than what we have (the same thing came through the other broker)
	func push(s: Wire.State, tick: float) -> bool:
		var d := float(wrapi(s.ms - now.ms, -32768, 32768)) if has else 0.0
		if has and d <= 0.0:
			return false
		_ms += d
		var o := tick - _ms
		if count == 0 or absf(o - off) > 2000.0 or o < off:
			off = o
		else:
			off += (o - off) * 0.02
		late = clampf(maxf(tick - _ms - off, late - 4.0), 0.0, 420.0)
		if count > 0 and (s.map != now.map or s.mode != now.mode or p[head].distance_squared_to(s.pos) > 1600.0):
			count = 0                    # jumped somewhere else: no gliding across the town
		head = (head + 1) % RING
		t[head] = _ms
		p[head] = s.pos
		r[head] = s.rot
		count = mini(count + 1, RING)
		has = true
		return true

	func sample(tick: float) -> void:
		var want := off + clampf(late + 130.0, DELAY, 550.0)
		lag = want if absf(lag - want) > 1500.0 else move_toward(lag, want, clampf(tick - _last, 0.0, 100.0) * 0.08)      # slowly, nobody sees it
		_last = tick
		var at := tick - lag
		var i := head
		if count < 2 or at >= t[head]:
			pos = p[head]
			rot = r[head]
			vel = Vector3.ZERO
			if count > 1:
				var b := posmod(head - 1, RING)
				var dt := t[head] - t[b]
				if dt < 250.0:           # a late packet: go on for a moment
					vel = (p[head] - p[b]) * (1000.0 / dt)
					pos += vel * (minf(at - t[head], 250.0) * 0.001)
			return
		for k in count - 1:
			var b := posmod(i - 1, RING)
			if at >= t[b]:
				var dt := t[i] - t[b]
				var f := (at - t[b]) / dt
				pos = p[b].lerp(p[i], f)
				rot = Vector3(lerp_angle(r[b].x, r[i].x, f), lerp_angle(r[b].y, r[i].y, f), lerp_angle(r[b].z, r[i].z, f))
				vel = (p[i] - p[b]) * (1000.0 / dt)
				return
			i = b
		pos = p[i]
		rot = r[i]
		vel = Vector3.ZERO


## One connection to one broker, with a session number of its own
class Link:
	var mq := Mqtt.new()
	var sid := 0
	var ctr := 0
	var hello_at := 0
	var sessions := {}               # sid -> [counter, Peer or null, last heard]
	var old := {}                    # sid -> counter of those who left


signal changed                           # somebody came or left, connection state
signal joined(peer)
signal left(nick: String)
signal greeted(peer, what: int)
signal chat(peer, sealed: PackedByteArray)
signal car_taken(index: int)

static var me: Node
var code := ""
var problem := ""                        # shown on the page: "Parta je plná"
var nick := ""
var last_code := ""
var look: Array = [0, 0, 0, 0]
var peers: Array[Peer] = []
var mine := Wire.State.new()             # written by net_world.gd
var _links: Array[Link] = []
var _keys := {}
var _task := -1
var _pid := 0
var _drawn := 0                          # the look drawn by lot on the first start
var _in := Wire.State.new()
var _sent := Wire.State.new()
var _sent_at := 0
var _check_at := 0
var _greet_n := 0
var _was_up := false
var _room := 1


static func get_me() -> Node:
	if not is_instance_valid(me):
		me = (load("res://scripts/net/net.gd") as Script).new()
		me.name = "Party"
		(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(me)
	return me


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_pid = Crypto.new().generate_random_bytes(8).decode_s64(0) & ~0xFF         # the lowest byte says what he looks like
	if FileAccess.file_exists(FILE):
		var r = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		if r is Dictionary:
			nick = Wire.clean_nick(str(r.get("nick", "")))
			last_code = Wire.clean_code(str(r.get("last", "")))
			_drawn = clampi(int(r.get("person", 0)), 0, 60)
	if _drawn == 0:
		_drawn = randi_range(1, 60)


func save() -> void:
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"nick": nick, "last": last_code, "person": _drawn}))


static func brokers() -> Array:
	var e := OS.get_environment("GTS_BROKERS")           # for tests: ws://127.0.0.1:18083/mqtt
	if e == "":
		return BROKERS
	var out := []
	for u in e.split(","):
		out.append([u, "", ""])
	return out


# ------------------------------------------------------------------------------------- joining and leaving
func active() -> bool:
	return code != ""


func online() -> bool:
	for l in _links:
		if l.mq.up():
			return true
	return false


## Who we are: 0 drawn by lot, 1 the original one, 2.. chosen in the settings. Says whether it changed.
func set_person(choice: int) -> bool:
	var Toon: Script = load("res://scripts/cartoon_person.gd")
	var n := _drawn if choice <= 0 else clampi(choice - 1, 0, 60)
	if n == Toon.person and _pid & 0xFF == n:
		return false
	Toon.person = n
	_pid = _pid & ~0xFF | n
	save()
	if code != "":
		var c := code
		leave()
		start(c)
	return true


## Joins the party that is open to everybody, or leaves it
func open_party(on: bool, name_i := 0, own := "") -> void:
	own = Wire.clean_nick(own)
	var n: String = Wire.NAMES[clampi(name_i - 1, 0, Wire.NAMES.size() - 1)] if name_i > 0 else ""
	if own != "":
		set_nick(own)
	elif n != "" and not nick.begins_with(n):
		set_nick("%s %d" % [n, randi() % 90 + 10])
	elif Wire.safe_nick(nick) == "Hráč":
		set_nick("%s %d" % [Wire.NAMES[randi() % Wire.NAMES.size()], randi() % 90 + 10])
	if on and code == "":
		start(OPEN % _room)
	elif not on and code != "":
		leave()


func start(c: String) -> void:
	c = Wire.clean_code(c)
	if c == "":
		return
	leave()
	code = c
	last_code = c
	problem = ""
	if nick == "":
		nick = "Hráč %d" % (randi() % 90 + 10)
	save()
	var box := {}
	_keys = box
	_task = WorkerThreadPool.add_task(func(): box.merge(Wire.keys(c)))
	changed.emit()


func leave() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	for l in _links:
		if l.mq.up():
			l.mq.publish(Wire.seal(_keys, Wire.bye(l.sid)))
		l.mq.stop()
	_links.clear()
	peers.clear()
	code = ""
	_was_up = false
	changed.emit()


func _exit_tree() -> void:
	leave()


func set_nick(n: String) -> void:
	n = Wire.clean_nick(n)
	if n != "" and n != nick:
		nick = n
		save()
		_hurry()


func set_look(l: Array) -> void:
	if l != look:
		look = l.duplicate()
		_hurry()


var _laps_at := 0                        # when to send our table of laps (0 = nothing to send)


func send_laps() -> void:
	_laps_at = Time.get_ticks_msec() + randi_range(300, 1500)


func _on_laps(d: PackedByteArray, _l: Link) -> void:
	var b := Wire.open(_keys, d, 4096)
	if not b.is_empty() and Laps.join(b):
		_laps_at = Time.get_ticks_msec() + randi_range(1500, 9000)       # not everybody at once


var _kit := PackedByteArray()
var _kit_at := 0


## What is changed on the car we drive: when it changes, and now and then for those who came later
func set_kit(k: Dictionary, driving: bool) -> void:
	var b := Wire.kit_bytes(k)
	var now := Time.get_ticks_msec()
	if peers.is_empty() or not driving or b == _kit and now < _kit_at:
		return
	_kit = b
	_kit_at = now + 7000
	_cast(func(l: Link) -> PackedByteArray: return Wire.kit(l.sid, l.ctr, b))


func greet(i: int) -> void:
	_greet_n = (_greet_n + 1) & 31
	mine.greet = _greet_n << 3 | clampi(i, 0, Wire.GREETS.size() - 1)
	_check_at = 0


func _connect() -> void:
	_lan = null
	_dark = Time.get_ticks_msec()
	for b: Array in brokers():
		_link(b)


var _lan: Link = null                    # to the server in our own little network (lan.gd)
var _dark := 0                           # since when nothing is connected


## Without the internet the server of a friend is looked for; with it nobody has to
func _near(now: int) -> void:
	var lan: Node = Lan.get_me()
	if online():
		_dark = now
	for l in _links:
		l.mq.lazy = _lan != null and l != _lan and _lan.mq.up()           # without the internet it is enough to try it now and then
	if _lan == null:
		if lan.found != "":
			_link(["ws://%s:%d/mqtt" % [lan.found, Lan.PORT], "", ""])
			_lan = _links[-1]
			_dark = now
		else:
			lan.seek(now - _dark > 5000)
	elif not _lan.mq.up() and (now - _dark > 15000 or lan.found == ""):           # he has switched it off or gone away
		_lan.mq.stop()
		for s in _lan.sessions.keys():
			_forget(_lan, s)
		_links.erase(_lan)
		_lan = null
		if not lan.hosting:
			lan.found = ""


func _link(b: Array) -> void:
	if b.size() == 3:
		var l := Link.new()
		l.mq.url = b[0]
		l.mq.user = b[1]
		l.mq.password = b[2]
		l.mq.topic = _keys["topic"]
		l.mq.will = func() -> PackedByteArray:
			l.sid = Crypto.new().generate_random_bytes(8).decode_s64(0)
			l.ctr = 0
			return Wire.seal(_keys, Wire.bye(l.sid))
		l.mq.on_up = func():
			l.hello_at = 0
			if not Laps.table().is_empty() and _laps_at == 0:
				_laps_at = Time.get_ticks_msec() + randi_range(6000, 14000)      # the broker may have forgotten
			changed.emit()
		l.mq.on_down = func():
			for s in l.sessions.keys():
				_forget(l, s)
			l.old.clear()                 # the next connection has a new number, nothing old fits it
			changed.emit()
		l.mq.on_data = _on_data.bind(l)
		l.mq.kept = str(_keys["topic"]).left(20) + "/okruh2"                       # 1 was before the short circuit
		l.mq.on_kept = _on_laps.bind(l)
		_links.append(l)
		l.mq.start()


# ------------------------------------------------------------------------------------- every frame
func _process(_delta: float) -> void:
	if code == "":
		return
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_connect()
	var now := Time.get_ticks_msec()
	_near(now)
	for l in _links:
		l.mq.poll()
		if code == "":                    # thrown out while reading (the party is full)
			return
		if l.mq.up() and now >= l.hello_at:
			_hello(l, now)
	for q in peers.duplicate():
		if q.gone > 0 and now - q.gone > GRACE:
			peers.erase(q)
			left.emit(q.nick)
			changed.emit()
	if _laps_at > 0 and now > _laps_at:
		_laps_at = 0
		var t := Wire.seal(_keys, Laps.pack())
		for l in _links:
			l.mq.keep(t)
	_send_state(now)
	var up := online()
	if up != _was_up:
		_was_up = up
		changed.emit()


func _hurry() -> void:
	var at := Time.get_ticks_msec() + randi_range(60, 250)
	for l in _links:
		l.hello_at = mini(l.hello_at, at)


func _hello(l: Link, now: int, full := 0) -> void:
	if full == 0:
		l.hello_at = now + randi_range(4000, 5500)
	for s in l.sessions.keys():
		if now - l.sessions[s][2] > SILENT:
			_forget(l, s)
	l.ctr += 1
	var heard := l.sessions.keys()
	if full:
		heard.erase(full)
	heard.sort_custom(func(a, b): return l.sessions[a][2] > l.sessions[b][2])       # the freshest when there are too many
	l.mq.publish(Wire.seal(_keys, Wire.hello(l.sid, l.ctr, {"pid": _pid, "nick": nick, "look": look, "heard": heard, "full": full})))


func _moved() -> bool:
	return mine.pos.distance_squared_to(_sent.pos) > 0.0004 or absf(angle_difference(mine.rot.y, _sent.rot.y)) > 0.02 \
		or absf(angle_difference(mine.rot.x, _sent.rot.x)) > 0.02 or absf(angle_difference(mine.rot.z, _sent.rot.z)) > 0.02 \
		or mine.map != _sent.map or mine.greet != _sent.greet or mine.blink != _sent.blink or mine.siren != _sent.siren or mine.horn != _sent.horn \
		or mine.top != _sent.top or mine.floor_ != _sent.floor_ or absf(mine.speed - _sent.speed) > 0.2 or not mine.same_vehicle(_sent)


func _send_state(now: int) -> void:
	if peers.is_empty() or now < _check_at or now - _sent_at < SLOW and not _moved():
		return
	var close := false                    # quickly only for somebody who can see it
	for q in peers:
		close = close or q.has and q.now.map == mine.map and q.now.mode != Wire.HIDDEN and q.now.pos.distance_squared_to(mine.pos) < 160000.0
	if not close and now - _sent_at < SLOW:
		return
	_check_at = maxi(_check_at + FAST, now + FAST / 2)      # ten a second on average, whatever the frame rate
	_sent_at = now
	mine.ms = now & 0xFFFF
	_cast(func(l: Link) -> PackedByteArray: return Wire.state(l.sid, l.ctr, mine), true)
	for k in ["map", "mode", "pos", "rot", "speed", "floor_", "siren", "blink", "horn", "repainted", "bohemia", "top", "greet", "style", "model", "paint", "wheels"]:
		_sent.set(k, mine.get(k))


func send_cars(center: Vector3, cars: Array) -> void:
	var ms := Time.get_ticks_msec()
	_cast(func(l: Link) -> PackedByteArray: return Wire.traffic(l.sid, l.ctr, ms, mine.map, center, cars), true)


func send_chat(d: PackedByteArray) -> void:
	_cast(func(l: Link) -> PackedByteArray: return Wire.chat(l.sid, l.ctr, d))


func send_take(i: int, pid: int) -> void:
	if i >= 0:
		_cast(func(l: Link) -> PackedByteArray: return Wire.take(l.sid, l.ctr, i, pid))


## Through every connection: when one broker is slow or drops something, the other one has it
func _cast(make: Callable, fresh := false) -> void:
	for l in _links:
		if fresh and l.mq.busy():         # a slow line: the next position is worth more than this one
			continue
		if l.mq.up() and not l.sessions.is_empty():
			l.ctr += 1
			l.mq.publish(Wire.seal(_keys, make.call(l)))


func _hears(l: Link, q: Peer) -> bool:
	for s in l.sessions:
		if l.sessions[s][1] == q:
			return true
	return false


# ------------------------------------------------------------------------------------- what comes in
func _on_data(d: PackedByteArray, l: Link) -> void:
	var b := Wire.open(_keys, d)
	if b.size() < 13:
		return
	var sid := b.decode_s64(1)
	var ctr := b.decode_u32(9)
	if sid == l.sid:
		return
	var now := Time.get_ticks_msec()
	var s: Array = l.sessions.get(sid, [])
	if ctr <= (int(s[0]) if not s.is_empty() else int(l.old.get(sid, 0))):          # heard already
		return
	match b[0]:
		Wire.HELLO:
			var h := Wire.read_hello(b)
			if h.is_empty() or h["pid"] == _pid:
				return
			if h["full"] == l.sid and peers.is_empty():
				_room += 1
				start.call_deferred(OPEN % (_room % 10000))
				return
			if s.is_empty():
				if l.sessions.size() >= 40:
					return
				s = [0, null, now]
				l.sessions[sid] = s
				_soon(l, now)
			s[0] = ctr
			s[2] = now
			if not l.sid in h["heard"]:
				_soon(l, now)
				return
			_accept(l, sid, s, h, now)
		Wire.STATE:
			if s.is_empty() or s[1] == null:
				_soon(l, now)
				return
			if not Wire.read_state(b, _in):
				return
			s[0] = ctr
			s[2] = now
			_state(s[1], now)
		Wire.CARS:
			var c := Wire.read_traffic(b) if not s.is_empty() and s[1] != null and s[1].has else {}
			if not c.is_empty() and c["map"] == s[1].now.map:
				s[0] = ctr
				s[2] = now
				var q: Peer = s[1]
				var t := q._ms + wrapi(c["ms"] - q.now.ms, -32768, 32768)
				if q.cars.is_empty() or t > q.cars[-1][0]:
					q.cars.append([t, c["cars"]])
					q.cars_late = maxf(clampf(now - q.off - t, 0.0, 1100.0), q.cars_late - 12.0)
					if q.cars.size() > 12:
						q.cars.pop_front()
					q.cars_at = now
				elif now - q.cars_at > 4000:          # his clock jumped back. Not a packet that came late through the slower broker!
					q.cars = [[t, c["cars"]]]
					q.cars_at = now
		Wire.CHAT:
			if not s.is_empty() and s[1] != null:
				s[0] = ctr
				s[2] = now
				chat.emit(s[1], b.slice(13))
		Wire.KIT:
			if not s.is_empty() and s[1] != null and b.size() == 13 + Wire.KIT_SIZE:
				s[0] = ctr
				s[2] = now
				var kb := b.slice(13)
				if kb != s[1].kit_b:
					s[1].kit_b = kb
					s[1].kit = Wire.read_kit(kb)
					s[1].kit_n += 1
		Wire.TAKE:
			if not s.is_empty() and s[1] != null and b.size() == 22:
				s[0] = ctr
				if b.decode_s64(14) == _pid:
					car_taken.emit(b[13])
		Wire.BYE:
			if not s.is_empty():
				s[0] = ctr
				_forget(l, sid)


func _soon(l: Link, now: int) -> void:
	l.hello_at = mini(l.hello_at, now + randi_range(80, 400))


func _accept(l: Link, sid: int, s: Array, h: Dictionary, now: int) -> void:
	var q: Peer = s[1]
	if q == null:
		for o in peers:
			if o.pid == h["pid"]:
				q = o
		if q == null:
			if peers.size() >= MAX - 1:
				_hello(l, now, sid)
				_forget(l, sid)
				return
			q = Peer.new()
			q.pid = h["pid"]
			q.color_i = _free_color(posmod(q.pid, COLORS.size()))
			q.color = COLORS[q.color_i]
			q.nick = h["nick"]
			q.look = h["look"]
			q.heard = now
			peers.append(q)
			s[1] = q
			_sent_at = 0
			_check_at = 0
			_soon(l, now)
			joined.emit(q)
			changed.emit()
		s[1] = q
	q.gone = 0
	q.heard = now
	if q.nick != h["nick"]:
		q.nick = h["nick"]
		changed.emit()
	if q.look != h["look"]:
		q.look = h["look"]
		q.look_n += 1


func _free_color(i: int) -> int:
	for k in COLORS.size():
		var c := (i + k) % COLORS.size()
		var free := true
		for o in peers:
			free = free and o.color_i != c
		if free:
			return c
	return i


func _state(q: Peer, now: int) -> void:
	q.heard = now
	if not q.push(_in, float(now)):
		return
	var other := q.now.map != _in.map or (q.now.mode == Wire.HIDDEN) != (_in.mode == Wire.HIDDEN)
	var spare := q.now
	q.now = _in
	_in = spare
	if q.greet >= 0 and q.greet != q.now.greet and (q.now.greet & 7) < Wire.GREETS.size():
		greeted.emit(q, q.now.greet & 7)
	q.greet = q.now.greet
	if other:
		changed.emit()


func _forget(l: Link, sid: int) -> void:
	var s: Array = l.sessions.get(sid, [])
	if s.is_empty():
		return
	l.sessions.erase(sid)
	if l.old.size() > 200:
		l.old.erase(l.old.keys()[0])
	l.old[sid] = s[0]
	var q: Peer = s[1]
	if q == null:
		return
	for o in _links:
		if _hears(o, q):
			return
	q.gone = maxi(1, Time.get_ticks_msec())
