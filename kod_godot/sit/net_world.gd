extends Node3D
## Friends from the network in this world: a puppet for everybody who is on the same map (walking, in a car, in the air),
## his name above him and a mark on the map. Also tells the others where we are. Puppets touch nobody.

const Wire := preload("res://scripts/net/wire.gd")
const Party := preload("res://scripts/net/net.gd")
const Humanoid := preload("res://scripts/humanoid.gd")
const Kit := preload("res://scripts/games/kit.gd")
const Clothes := preload("res://scripts/games/clothes_game.gd")
const Railway := preload("res://scripts/railway.gd")
const Sfx := preload("res://scripts/sfx.gd")
const Tuning := preload("res://scripts/tuning.gd")
const Settings := preload("res://scripts/settings.gd")

var main
var writer
var party
var _dolls := {}                 # Peer -> {root, label, man, h, car, kind, look_n, mark, seen}
var _t := 0.0
var _last_car = null
var traffic                      # traffic.gd
var riding = null                # the friend (Peer) in whose car we sit


func build(m) -> void:
	main = m
	party = Party.get_me()
	main.hud.map.party = party
	party.joined.connect(_on_joined)
	party.left.connect(_on_left)
	process_priority = -5            # friends move before the camera looks at them
	traffic = (load("res://scripts/net/traffic.gd") as Script).new()
	traffic.main = main
	traffic.party = party
	traffic.on = bool(Settings.v("net_cars"))
	add_child(traffic)
	party.car_taken.connect(traffic.taken)
	writer = (load("res://scripts/net/chat.gd") as Script).new()
	writer.name = "Chat"
	writer.main = main
	writer.party = party
	add_child(writer)
	refresh()
	_ask_clock()


## The clocks of the devices differ; the time from a web server makes the trains run the same everywhere
func _ask_clock() -> void:
	if DisplayServer.get_name() == "headless" and not OS.has_environment("GTS_BROKERS"):
		return
	var h := HTTPRequest.new()
	h.timeout = 8.0
	add_child(h)
	if h.request("https://example.com/moje-hra/update.json?t=%d" % randi()) != OK:
		h.queue_free()
		return
	var r: Array = await h.request_completed
	var here := Time.get_unix_time_from_system()
	for l: String in r[2] if r[0] == HTTPRequest.RESULT_SUCCESS else PackedStringArray():
		if l.to_lower().begins_with("date:"):
			var w := l.substr(5).strip_edges().split(" ", false)          # Thu, 24 Dec 2026 08:55:12 GMT
			var mon := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"].find(w[2]) + 1 if w.size() >= 5 else 0
			if mon > 0:
				var off := Time.get_unix_time_from_datetime_string("%s-%02d-%02dT%s" % [w[3], mon, int(w[1]), w[4]]) + 0.5 - here
				Railway.clock_off = off if absf(off) > 1.0 else 0.0
	h.queue_free()


func refresh() -> void:
	if party.set_person(int(Settings.v("person"))) and main.toon and main.player:
		Clothes.wear(main.player)
	if traffic:
		traffic.on = bool(Settings.v("net_cars"))
	Wire.own_names = bool(Settings.v("chat"))
	party.open_party(bool(Settings.v("net")), int(Settings.v("net_name")), str(Settings.v("name")))


func _exit_tree() -> void:
	if party and is_instance_valid(party):
		party.mine.map = Wire.MENU
		party.mine.mode = Wire.HIDDEN


func _on_joined(q) -> void:
	main.hud.notify("%s se připojil do hry!     (na mapě ho uvidíš barevně%s)" % [q.nick, "" if OS.has_feature("mobile") else ", Enter = napsat mu"], 4.0)


func _on_left(nick: String) -> void:
	main.hud.notify("%s odešel ze hry" % nick, 2.5)


# ------------------------------------------------------------------------------------- we for the others
func _tell() -> void:
	var s = party.mine
	s.map = maxi(0, Wire.MAPS.find(main.town_id)) if main.town_id in Wire.MAPS else Wire.MENU
	s.siren = false
	s.horn = false
	s.blink = 0
	s.floor_ = true
	var body: Node3D = main.player
	s.mode = Wire.FOOT
	if traffic:
		traffic.on = bool(Settings.v("net_cars"))
	if main.gps and main.gps.on:                       # where the real car is is nobody else's business
		s.mode = Wire.HIDDEN
		s.pos = Vector3.ZERO
		s.speed = 0.0
		if traffic:
			traffic.on = false
		return
	if main.current_air:
		body = main.current_air
		s.mode = {"heli": Wire.HELI, "zlin": Wire.ZLIN}.get(main.current_air.kind, Wire.DC3)
		s.speed = main.current_air.velocity.length()
	elif riding:
		s.mode = Wire.RIDE
		s.speed = 0.0
		s.paint = Color.hex(_id(riding.pid) << 8 | 0xFF)
	elif main.current_car:
		var c = main.current_car
		body = c
		s.mode = Wire.CAR
		s.speed = c.linear_velocity.dot(c.global_basis.z)
		if c is VehicleBody3D and c != _last_car:
			_last_car = c
			s.style = maxi(0, Wire.STYLES.find(c.style))
			s.model = maxi(0, Wire.MODELS.find(c.model))
		if c is VehicleBody3D:
			s.siren = c.siren_on
			if c._horn_time > 0.0:
				_honk = Time.get_ticks_msec() + 260          # a short beep must not fall between two packets
			s.horn = Time.get_ticks_msec() < _honk
			s.blink = c.blink
	elif not main.player.visible:                     # riding something in a mini-game
		var r = main.rig.target
		if r is Node3D and is_instance_valid(r):
			body = r
			s.mode = Wire.SCOOTER
			s.speed = 0.0
	else:
		s.speed = Vector2(main.player.velocity.x, main.player.velocity.z).length()
		s.floor_ = main.player.is_on_floor()
	if s.mode != Wire.CAR:
		_last_car = null
	if not body.is_inside_tree():
		return
	s.pos = body.global_position
	s.rot = body.global_basis.orthonormalized().get_euler()
	if s.mode == Wire.FOOT:
		s.rot = Vector3(0, main.player.model.global_rotation.y, 0)
	if s.pos.y < -90.0 or (main.travel and main.travel.riding):
		s.mode = Wire.HIDDEN


# ------------------------------------------------------------------------------------- the others for us
func _process(delta: float) -> void:
	if main == null or main.player == null or not party.active():
		if not _dolls.is_empty():
			_clear()
		return
	_tell()
	_ride()
	_t -= delta
	var tick := float(Time.get_ticks_msec())
	for q in party.peers:
		var here: bool = q.has and q.now.map == party.mine.map and q.now.mode != Wire.HIDDEN
		if not here:
			if _dolls.has(q):
				_drop(q)
			continue
		if not _dolls.has(q):
			_dolls[q] = _new(q)
		_move(q, _dolls[q], tick, delta)
	if _t <= 0.0:
		_t = 0.5
		if main.toon:
			party.set_look(Clothes.look())
			var mc = main.current_car
			party.set_kit(Tuning.kit_of(mc) if mc is VehicleBody3D else {}, mc != null)
			for q in _dolls:                       # somebody changed his clothes
				var e: Dictionary = _dolls[q]
				if e["look_n"] != q.look_n:
					e["look_n"] = q.look_n
					for n in e["clothes"]:
						if is_instance_valid(n):
							n.queue_free()
					e["clothes"] = Clothes.wear_other(e["h"], q.look, (q.pid & 0xFF) % 61)
		var rail: Node = main.prague.get_node_or_null("Railway")
		if rail:
			var mates := false
			for q in party.peers:
				mates = mates or q.has and q.now.map == party.mine.map
			if mates != rail.together and not (main.travel and main.travel.riding):
				rail.together = mates
		_names()
		for q in _dolls.keys():
			if not q in party.peers:
				_drop(q)


## What a friend's vehicle looks like here: only pictures, no engine, no wheels in the physics, nothing to load
class Shell extends Node3D:
	var nose := 1.0                  # aircraft fly towards -Z
	var wheels: Array[Node3D] = []
	var style := ""                  # as car.gd, for tuning.gd
	var model := ""
	var paint := Color.WHITE

	func follow_dir() -> Vector3:    # for the camera
		return global_basis.z * nose


func _new(q) -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	var d := {"root": root, "label": Kit.text(root, q.nick, Vector3(0, 2.35, 0), 0.34, q.color.lightened(0.25), true, 260.0), "kind": -1, "key": "", "car": null, "h": null,
		"made": {}, "clothes": [], "look_n": 0, "mark": [Vector3.ZERO, q.nick, q.color]}
	if main.hud.map:
		main.hud.map.marks.append(d["mark"])
	var n := Node3D.new()                              # the walking figure, made once
	root.add_child(n)
	var h = Humanoid.new()
	h.build(n, {"mx": "josh", "hero": true, "seed": 999, "hat": "fedora", "hair": "parted"})
	if main.toon:
		d["clothes"] = Clothes.wear_other(h, q.look, (q.pid & 0xFF) % 61)
		d["look_n"] = q.look_n
	d["man"] = n
	d["h"] = h
	var b := CharacterBody3D.new()                     # only drivers of the traffic see it, nobody bumps into it
	b.collision_layer = 64
	b.collision_mask = 0
	root.add_child(b)
	d["body"] = b
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	cs.shape = box
	cs.position.y = 0.9
	b.add_child(cs)
	d["box"] = box
	var e := AudioStreamPlayer3D.new()                 # one engine for everything he drives
	e.stream = Sfx.stream("engine_e46", true)
	e.unit_size = 7.0
	e.max_distance = 120.0
	e.bus = "Zvuky"
	e.volume_db = -80.0
	root.add_child(e)
	e.play()
	d["engine"] = e
	for k in ["horn", "siren"]:
		var h_ := AudioStreamPlayer3D.new()
		h_.unit_size = 14.0
		h_.max_distance = 260.0
		h_.bus = "Zvuky"
		root.add_child(h_)
		d[k] = h_
	d["horn_on"] = false
	return d


func _drop(q) -> void:
	var d: Dictionary = _dolls[q]
	_dolls.erase(q)
	main.hud.map.marks.erase(d["mark"])
	d["root"].queue_free()


func _clear() -> void:
	if riding:
		_out()
	for q in _dolls.keys():
		_drop(q)


func _key(s) -> String:
	return "%s|%s" % [Wire.STYLES[s.style], Wire.MODELS[s.model]] if s.mode == Wire.CAR else str(s.mode)


## Shows what fits what he is doing now. Each vehicle is copied once and then only hidden.
func _dress(q, d: Dictionary) -> void:
	var s = q.now
	var k := _key(s)
	d["kind"] = s.mode
	d["key"] = k
	for o in d["made"].values():
		o.visible = false
	var air: bool = s.mode in [Wire.HELI, Wire.ZLIN, Wire.DC3]
	d["car"] = null
	if s.mode == Wire.CAR or air:
		if not d["made"].has(k):
			var c: Shell = _copy_car(Wire.STYLES[s.style], Wire.MODELS[s.model]) if s.mode == Wire.CAR else _copy_air({Wire.HELI: "heli", Wire.ZLIN: "zlin"}.get(s.mode, "dc3"))
			d["root"].add_child(c)
			d["made"][k] = c
		d["car"] = d["made"][k]
		d["car"].visible = true
	d["man"].visible = d["car"] == null and s.mode != Wire.RIDE
	d["box"].size = Vector3(1.8, 1.6, 4.2) if s.mode == Wire.CAR else Vector3(0.6, 1.6, 0.6)
	d["label"].position.y = 4.4 if air else (2.6 if s.mode == Wire.CAR else 2.35)


func _copy_car(style: String, model: String) -> Shell:
	var src = null
	for c in main.cars:
		if is_instance_valid(c) and c is VehicleBody3D and c.model == model and (c.style == style or src == null):
			src = c
			if c.style == style:
				break
	if src == null:                                    # another kind of car, but one that is loaded already
		for c in main.cars:
			if is_instance_valid(c) and c is VehicleBody3D and c.style != "truck":
				src = c
				break
	var out := Shell.new()
	if src:
		out.style = src.style
		out.model = src.model
		out.paint = src.get_meta("first_paint", src.paint)
		_pictures(src, out)
		load("res://scripts/max_cars.gd").friend(out)
	return out


func _copy_air(kind: String) -> Shell:
	var out := Shell.new()
	out.nose = -1.0
	for a in main.aircraft:
		if a.kind == kind:
			_pictures(a, out)
			break
	return out


func _pictures(src: Node3D, out: Shell) -> void:
	var inv := src.global_transform.affine_inverse()
	var turning := {}
	if src is VehicleBody3D:
		for w in src._wheels:
			var n: Node3D = null
			for h in w.get_children():               # the original wheel, not the one from the workshop
				if h is Node3D and not h.name.begins_with("NewWheel") and not h.name.begins_with("gone"):
					n = h
			if n:
				var p := Node3D.new()
				var was: Transform3D = inv * w.global_transform * (n.get_meta("tr", n.transform) as Transform3D)
				p.transform = Transform3D((inv * w.global_transform).basis.orthonormalized(), was.origin)      # models come scaled a hundred times
				p.set_meta("fix", p.transform.affine_inverse() * was)
				p.set_meta("hub", true)
				p.set_meta("r", w.wheel_radius / [1.0, 1.0, 1.10, 1.45][clampi(int(src.get_meta("ride", 0)), 0, 3)])
				p.set_meta("x", w.position.x)
				out.add_child(p)
				out.wheels.append(p)
				turning[n] = p
	for m: Node in src.find_children("*", "MeshInstance3D", true, false):
		var on := true
		var hub: Node3D = null
		var up: Node = m
		while up != src:
			on = on and (not up is Node3D or bool(up.get_meta("vis", up.visible))) and up.name != "Tuning" and not up.name.begins_with("NewWheel") and not up.name.begins_with("gone")
			if turning.has(up):
				hub = up
			up = up.get_parent()
		if not on or m.mesh == null or m.skin:
			continue
		var c: MeshInstance3D = m.duplicate(0)
		for k in c.get_children():
			c.remove_child(k)
			k.free()
		if c.material_override and c.material_override.has_meta("orig"):       # not the colour our own car has now
			c.material_override = c.material_override.get_meta("orig")
		for i in c.get_surface_override_material_count():
			var sm: Material = c.get_surface_override_material(i)
			if sm and sm.has_meta("orig"):
				c.set_surface_override_material(i, sm.get_meta("orig"))
		c.visible = true
		c.visibility_parent = NodePath()
		if hub:
			turning[hub].add_child(c)
			c.transform = (turning[hub].get_meta("fix") as Transform3D) * hub.global_transform.affine_inverse() * m.global_transform
		else:
			out.add_child(c)
			c.transform = inv * m.global_transform


var _honk := 0


## His horn (the one he bought too) and the police siren
func _noise(q, d: Dictionary, s, there: bool) -> void:
	var on: bool = there and s.mode == Wire.CAR and s.horn
	if on != d["horn_on"]:
		d["horn_on"] = on
		var own := int(q.kit.get("horn", 0)) if q.kit is Dictionary else 0
		var e46: bool = Wire.STYLES[s.style] == "e46"
		var p: AudioStreamPlayer3D = d["horn"]
		if on:
			p.stream = Sfx.stream(Tuning.HORNS[own]) if own > 0 and own < Tuning.HORNS.size() else Sfx.stream("horn_e46" if e46 else "horn_old", e46)
			p.play()
		elif own == 0 and e46:
			p.stop()
	var w: AudioStreamPlayer3D = d["siren"]
	var cry: bool = there and s.mode == Wire.CAR and s.siren
	if cry and not w.playing:
		w.stream = Sfx.stream("siren", true)
		w.play()
	elif not cry and w.playing:
		w.stop()


func _move(q, d: Dictionary, tick: float, delta: float) -> void:
	var s = q.now
	if d["kind"] != s.mode or d["key"] != _key(s):
		_dress(q, d)
	q.sample(tick)
	var root: Node3D = d["root"]
	root.global_position = q.pos
	d["mark"][0] = q.pos
	var far: float = root.global_position.distance_to(main.rig.global_position)
	root.visible = far < 1200.0 and s.mode != Wire.RIDE
	var c = d["car"]
	d["engine"].volume_db = -10.0 if c and root.visible else -80.0
	_noise(q, d, s, c != null and root.visible)
	if not root.visible:
		return
	if c == null:
		d["man"].rotation.y = q.rot.y - d["h"].model.rotation.y
		d["h"].set_lod(0 if far < 40.0 else (1 if far < 90.0 else 2))
		d["h"].animate(delta, Vector2(q.vel.x, q.vel.z).length() if s.mode == Wire.FOOT else 0.0, s.floor_)
		if main.swim and far < 90.0:
			main.swim.peer(d, q.pos, Vector2(q.vel.x, q.vel.z).length(), delta)
		return
	c.basis = Basis.from_euler(q.rot)
	if s.mode == Wire.CAR and c.get_meta("kit_n", 0) != q.kit_n:          # he has been to the workshop, or changed the car
		c.set_meta("kit_n", q.kit_n)
		Tuning.apply(c, q.kit)
	d["body"].basis = c.basis
	d["engine"].pitch_scale = 0.6 + minf(1.2, absf(s.speed) * 0.03)
	for w in c.wheels:
		w.rotate_object_local(Vector3.RIGHT, wrapf(s.speed * delta / 0.33, -PI, PI))


# ------------------------------------------------------------------------------------- riding with a friend
static func _id(pid: int) -> int:
	return (pid >> 8) & 0xFFFFFF


## Who sits in the car of the player with this number
func riders(pid: int) -> Array:
	var r := []
	for q in party.peers:
		if q.has and q.now.map == party.mine.map and q.now.mode == Wire.RIDE and q.now.paint.to_rgba32() >> 8 == _id(pid):
			r.append(q)
	return r


## A friend's car, helicopter or plane that we can get into
func offer():
	if riding or main.current_car or main.current_air or not main.player.visible:
		return null
	var best = null
	var bd := INF
	for q in _dolls:
		var d: Dictionary = _dolls[q]
		if d["kind"] in [Wire.CAR, Wire.HELI, Wire.ZLIN, Wire.DC3] and d["car"] and absf(q.now.speed) < 4.0:
			var l: float = d["root"].global_position.distance_to(main.player.global_position)
			if l < {Wire.CAR: 4.5, Wire.HELI: 5.5, Wire.ZLIN: 5.5}.get(d["kind"], 10.0) and l < bd and riders(q.pid).size() < 4:
				bd = l
				best = q
	return best


func interact() -> bool:
	if riding:
		var d: Dictionary = _dolls.get(riding, {})
		if d.is_empty() or absf(riding.now.speed) < 4.0 and _low(d["root"].global_position):
			_out()
		else:
			main.hud.notify("Počkej, až %s zastaví." % riding.nick, 2.0)
		return true
	var q = offer()
	if q == null:
		return false
	riding = q
	main.player.set_active(false)
	_sit()
	main.hud.notify("Jedeš s kamarádem: %s" % q.nick, 3.0)
	return true


func _low(p: Vector3) -> bool:
	var r := PhysicsRayQueryParameters3D.create(p + Vector3.UP, p + Vector3.DOWN * 3.5, 1)
	return not main.get_world_3d().direct_space_state.intersect_ray(r).is_empty()


func _sit() -> void:
	var d: Dictionary = _dolls[riding]
	main.rig.set_target(d["car"], {Wire.CAR: 7.5, Wire.HELI: 14.0, Wire.ZLIN: 12.0}.get(d["kind"], 26.0), 1.7 if d["kind"] == Wire.CAR else 3.0)
	Sfx.play_at(main, d["root"].global_position, "door", -4.0)


func _ride() -> void:
	if riding == null:
		return
	var d: Dictionary = _dolls.get(riding, {})
	if d.is_empty() or not d["kind"] in [Wire.CAR, Wire.HELI, Wire.ZLIN, Wire.DC3] or d["car"] == null:
		_out()
		return
	if main.rig.target != d["car"]:
		_sit()
	main.player.global_position = d["root"].global_position + Vector3.UP * 0.3


func _out() -> void:
	var d: Dictionary = _dolls.get(riding, {})
	riding = null
	main.player.global_position = _free_place(d["car"].global_transform if not d.is_empty() and d["car"] else Transform3D(Basis.IDENTITY, main.player.global_position))
	main.player.set_active(true)
	main.rig.set_target(main.player, 4.0, 1.5)


## Beside the car, where a person fits
func _free_place(at: Transform3D) -> Vector3:
	var sp = main.get_world_3d().direct_space_state
	var s := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = 1.7
	s.shape = cap
	for o: Vector3 in [Vector3(-1.9, 0, 0.3), Vector3(1.9, 0, 0.3), Vector3(-2.6, 0, 0), Vector3(2.6, 0, 0), Vector3(0, 0, -3.6), Vector3(0, 0, 3.6)]:
		var p := at * o
		var h: Dictionary = sp.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.9, p + Vector3.DOWN * 3.0, 1))
		if h.is_empty() or h.collider is RigidBody3D:
			continue
		s.transform.origin = h.position + Vector3.UP
		if sp.intersect_shape(s, 1).is_empty():
			return h.position + Vector3.UP * 0.12
	return at.origin + Vector3(0, 2.0, 0)


var _with := {}


## Over the car stand the names of everybody in it; the driver is told who came
func _names() -> void:
	for q in _dolls:
		var t: String = q.nick
		for r in riders(q.pid):
			t += " + " + r.nick
		if _dolls[q]["label"].text != t:
			_dolls[q]["label"].text = t
	var now := {}
	for r in riders(party._pid):
		now[r.nick] = true
		if not _with.has(r.nick):
			main.hud.notify("%s si sedá k tobě – můžete vyrazit!" % r.nick, 3.5)
	for n in _with:
		if not now.has(n):
			main.hud.notify("%s vystoupil" % n, 2.0)
	_with = now
