extends "res://scripts/games/game.gd"
## The big circuit (race_track.gd). The gate stands by the river behind the workshop; whoever goes through is on the circuit with
## the car he sits in. Time trial with the ghost of the best lap, races against five cars in three levels, free driving.
## The fastest laps of all players travel among them through the network (net/laps.gd).

const Calm := preload("res://scripts/calm.gd")
const Track := preload("res://scripts/games/race_track.gd")
const Pics := preload("res://scripts/games/pic_menu.gd")
const Tuning := preload("res://scripts/tuning.gd")
const Laps := preload("res://scripts/net/laps.gd")
const SAVE := "user://zavody.json"
const TRACKS := [["race_long", "Velký okruh", ""], ["race_short", "Malý okruh", ""], ["race_back", "Zpět", ""]]
## [picture, name, style, model, paint] of the cars that can be borrowed; the family's own come with everything bought for them
const CARS := [["race_c_e46", "BMW 330Ci Cabrio (E46)", "e46", "", Color(0.05, 0.08, 0.22)], ["race_c_shelby", "Mustang Shelby GT500", "sedan", "shelby", Color(1, 1, 1)], ["race_c_superb", "Superb 4x4", "sedan", "superb", Color(1, 1, 1)],
	["race_c_touran", "Tuřín", "sedan", "touran", Color(1, 1, 1)], ["race_c_torino", "Ford Torino GT", "sedan", "torino", Color(1, 1, 1)], ["race_c_brouk", "Brouk 1300", "sedan", "brouk_1300", Color(1, 1, 1)], ["race_c_sports", "Sporťák", "sedan", "sports", Color(0.95, 0.75, 0.12)],
	["race_c_muscle", "Muscle", "sedan", "muscle", Color(0.85, 0.20, 0.16)], ["race_c_roadster", "Roadster", "sedan", "roadster", Color(0.20, 0.60, 0.85)]]
const YEL := Color(1.0, 0.82, 0.18)
const MAIN := [["race_time", "Jízda na čas", "s_ra_time"], ["race_cars", "Závod", "s_ra_cars"], ["race_free", "Volná jízda", "s_ra_free"], ["race_table", "Nejrychlejší kola", "s_ra_table"], ["race_home", "Zpátky do Světlé", "s_ra_home"]]
const HARD := [["race_easy", "Pomalí soupeři", "s_ra_easy"], ["race_mid", "Rychlí soupeři", "s_ra_mid"], ["race_hard", "Raketoví soupeři", "s_ra_hard"], ["race_back", "Zpět", ""]]
## top speed km/h, grip in corners, braking, speeding up, laps, reward for the winner
const LEVEL := [[105.0, 6.5, 6.0, 2.6, 1, 60], [165.0, 10.0, 8.5, 4.2, 2, 120], [225.0, 14.5, 12.0, 6.0, 3, 250]]
const RIVALS := [["Ježek", "sedan", "hatchback", 3], ["Liška", "sedan", "sports", 6], ["Medvěd", "sedan", "muscle", 1], ["Sova", "sedan", "taxi", 14], ["Zajíc", "sedan", "roadster", 13]]

var track                                 # the circuit, made on the first visit
var car = null
var _n: Node3D
var _state := ""                          # go, menu, level, table, wait, drive, end
var _mode := ""                           # time, cars, free
var _lev := 0
var _menu
var _from: Transform3D
var _on_foot := false
var _t := 0.0
var _hud: Control
var _i := 0                               # nearest point of the centre line
var _s := 0.0                             # metres from the start line, grows over the laps
var _seen := 0                            # how far round the lap was driven without a short cut
var _lap := 0
var _lap_t := 0.0
var _started := false                     # the clock runs after the first crossing of the line
var _last := 0.0
var _best := 0.0
var _wrong := 0.0
var _lost := 0.0
var _own = null                           # the car he came in (null = on foot), it waits at the gate meanwhile
var _want := ""                           # what was chosen in the menu, asked for the circuit and the car first
var _short := false
var _pick := -1
var _maps: Array = []                    # small pictures of both circuits for the table
var _rivals: Array = []
var _place := 1
var _over: Array = []                     # names in the order in which they finished
var _ghost: Node3D
var _g_path: Array = []
var _rec: Array = []
var _rec_t := 0.0
var _show: Array = []                     # lines on the screen after the end
var _data := {}
var _cam: Node3D
var _spin := 0.0
var _armed := true
var _wait := 0.0
var _far_was := 3500.0
var _gate := Vector3.ZERO
var _in := Vector3.FORWARD


func setup(d: Dictionary) -> void:
	hud_busy = false
	if not d.has("race"):
		return
	var c: Dictionary = d["race"]
	_gate = v3(c["c"])
	_in = Vector3(c["dir"][0], 0, c["dir"][1]).normalized()
	g.spots[id] = _gate - _in * 3.4 + Vector3(-_in.z, 0, _in.x) * 6.4
	_build_gate.call_deferred()
	if FileAccess.file_exists(SAVE):
		var r = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
		if r is Dictionary:
			_data = r


func invite() -> String:
	return "E – jet na závodní okruh"


func best_text() -> String:
	return "     " + clock(float(_data["t"])) if _data.has("t") else ""


## What is kept about the circuit he is on: best time, car, ghost
func _rd() -> Dictionary:
	if not _short:
		return _data
	if not _data.get("short") is Dictionary:
		_data["short"] = {}
	return _data["short"]


func _laps() -> int:
	return [2, 3, 5][_lev] if _short else int(LEVEL[_lev][4])


static func clock(t: float) -> String:
	return "%d:%05.2f" % [int(t) / 60, fmod(t, 60.0)]


# ------------------------------------------------------------------------------------- the gate in the town
func _build_gate() -> void:
	for i in 10:
		await get_tree().physics_frame
	_gate.y = ground(_gate, 12.0)
	g.spots[id].y = ground(g.spots[id], 12.0)
	if g._signs.has(id):
		g._signs[id][0].global_position = g.spots[id]
	_n = Node3D.new()
	add_child(_n)
	_n.global_transform = Transform3D(Basis.looking_at(-_in, Vector3.UP), _gate)      # +z leads through
	var k := Kit.new()
	var INK := Color(0.12, 0.12, 0.16)
	var W := Color(0.96, 0.96, 0.96)
	var body := StaticBody3D.new()
	_n.add_child(body)
	for s: float in [-1.0, 1.0]:
		k.box(Vector3(s * 4.6, 2.2, 0), Vector3(1.0, 6.4, 1.6), Color(0.12, 0.30, 0.68))
		for i in 8:
			k.box(Vector3(s * 4.6, -0.6 + i * 0.8, 0), Vector3(1.06, 0.4, 1.66), W if i % 2 else Color(0.90, 0.16, 0.14))
		var cs := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = Vector3(1.0, 7.0, 1.6)
		cs.shape = b
		cs.position = Vector3(s * 4.6, 2.2, 0)
		body.add_child(cs)
		for i in 3:                                      # stacks of tyres
			k.tube(Vector3(s * 6.0, -0.2 + i * 0.3, -1.0), Vector3(s * 6.0, 0.08 + i * 0.3, -1.0), 0.5, 0.5, INK if i % 2 else Color(0.90, 0.16, 0.14), 14)
	k.box(Vector3(0, 5.9, 0), Vector3(11.0, 1.9, 1.3), Color(0.12, 0.30, 0.68))
	for i in 22:
		for j in 2:
			k.box(Vector3(-5.25 + i * 0.5, 7.0 + j * 0.4, 0), Vector3(0.5, 0.4, 1.3), W if (i + j) % 2 else INK)
	k.box(Vector3(0, 0.06, 1.0), Vector3(8.2, 0.12, 1.2), W)
	k.commit(_n, 0.25, 420.0)
	var l := Kit.text(_n, "ZÁVODNÍ OKRUH", Vector3(0, 5.9, -0.68), 1.05, W, false, 260.0)
	l.rotation.y = PI
	l.outline_size = 8
	var glow := MeshInstance3D.new()                      # shimmering air in the gate
	var q := QuadMesh.new()
	q.size = Vector2(8.2, 5.2)
	glow.mesh = q
	var m := Kit.flat(Color(0.45, 0.80, 1.0, 0.45), true)
	glow.material_override = m
	glow.position = Vector3(0, 2.4, 0)
	glow.visibility_range_end = 260.0
	_n.add_child(glow)
	var tw := glow.create_tween().set_loops()
	tw.tween_property(m, "albedo_color", Color(0.75, 0.55, 1.0, 0.55), 1.4)
	tw.tween_property(m, "albedo_color", Color(0.45, 0.80, 1.0, 0.40), 1.4)


func _fits(c) -> bool:
	return c is VehicleBody3D and is_instance_valid(c) and c.ai == null and not c.model in ["lorry", "mixer"] and not c.is_in_group("mission")


# ------------------------------------------------------------------------------------- sitting beside a friend who races
var _guest := false
var _guest_t := 0.0
var _lines: Array = []                    # centre lines of both circuits, to know where he is


func _off_line(i: int, p: Vector3) -> float:
	var b := INF
	for q: Vector2 in _lines[i]:
		b = minf(b, q.distance_squared_to(Vector2(p.x, p.z)))
	return sqrt(b)


func _tick_guest(delta: float) -> void:
	_guest_t -= delta
	if _guest_t > 0.0:
		return
	_guest_t = 0.25
	var w = main.net_world
	var f = w.riding if w else null
	if f != null and f.pos.x > 3000.0 and g.active == null:
		if _lines.is_empty():
			for file: String in ["res://city/okruh.json", "res://city/okruh2.json"]:
				var l := PackedVector2Array()
				for q: Array in JSON.parse_string(FileAccess.get_file_as_string(file))["p"]:
					l.append(Vector2(Track.AT.x + q[0], Track.AT.z + q[2]))
				_lines.append(l)
		var small := _short if _guest else false
		if _off_line(1 if small else 0, f.pos) > 28.0 and _off_line(0 if small else 1, f.pos) < 12.0:
			small = not small
		if not _guest or small != _short:
			_guest = _lay(small)
			main.prague.visible = not _guest
			main.quiet = _guest
	elif _guest:
		_guest = false
		if track:
			track.visible = false
		main.prague.visible = true
		main.quiet = false
		if f == null and main.current_car == null:            # got out in the middle of the circuit: back to the gate
			pl().global_position = _gate - _in * 9.0 + Vector3.UP * 0.7


func _process(delta: float) -> void:                    # driving through the gate is enough
	if _n and main and main.get("net_world"):
		_tick_guest(delta)
	if _n == null or g == null or g.active != null or main == null or not _fits(main.current_car):
		return
	var q := _n.to_local(main.current_car.global_position)
	if absf(q.z) > 14.0:
		_armed = true
	elif _armed and absf(q.x) < 4.2 and absf(q.z) < 1.6 and absf(q.y) < 4.0:
		_armed = false
		g.begin(id)


# ------------------------------------------------------------------------------------- there and back
func start() -> void:
	_on_foot = main.current_car == null
	_own = main.current_car if _fits(main.current_car) else null
	if _own == null and not _on_foot:
		main.hud.notify("S tímhle tam nemůžeš. Přijeď autem, nebo přijď pěšky.", 4.0)
		g.quit_game.call_deferred()
		return
	car = _own
	_state = "go"
	_t = 0.0
	hud_busy = true
	main.hud.flash_black(2.2)
	Sfx.play_ui(self, "nitro", -8.0)


func _arrive() -> void:
	if not _lay(_short):
		g.quit_game()
		return
	_from = Transform3D(Basis.looking_at(_in, Vector3.UP), _gate - _in * 9.0 + Vector3.UP * 0.7)
	main.prague.visible = false
	main.quiet = true
	if car == null:                                      # came on foot: something is ready for him
		_borrow(maxi(0, _pick))
	_hud = Control.new()
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.draw.connect(_draw_hud)
	g._ui.add_child(_hud)
	_cam = Node3D.new()
	add_child(_cam)
	Laps.ask()
	_to_menu()


## One circuit stands there at a time
func _lay(small: bool) -> bool:
	_short = small
	if track and track.short != small:
		track.free()
		track = null
	if track == null:
		track = Track.new()
		add_child(track)
		if not track.load_shape(small):
			return false
		track.build(main.rig.camera.far)
	track.visible = true
	_best = float(_rd().get("t", 0.0))
	return true


# ------------------------------------------------------------------------------------- whose car
func _borrowed() -> bool:
	return is_instance_valid(car) and car != _own


func _is(c, q: Array) -> bool:
	return is_instance_valid(c) and c.model == q[3] and (c.style == "e46") == (q[2] == "e46")


## Gets out of the present car: his own goes to wait at the gate, a borrowed one is gone
func _leave() -> void:
	if not is_instance_valid(car):
		return
	car.driven = false
	car.remove_from_group("player_owned")
	main.current_car = null
	if car == _own:
		_teleport(car, _from)
	else:
		main.cars.erase(car)
		car.queue_free()
	car = null


func _borrow(i: int) -> void:
	var q: Array = CARS[i]
	_leave()
	if _is(_own, q):
		car = _own
	else:
		car = main._make_car(q[1], q[2], q[4], q[3])
		for c in main.cars:                              # the workshop remembers it under the name it has in the town
			if c != car and _is(c, q) and Tuning.is_own(c):
				car.car_name = c.car_name
		car.transform = track.frame(-12.0, 3.4, 0.75)
		main.add_child(car)
		main.Cartoon.toonify(car)
		Tuning.dress(car)
	main._enter_car(car)
	if car != _own:
		car.remove_meta("mine")                          # saved games do not keep it


func _car_list() -> Array:
	var out: Array = []
	if is_instance_valid(_own):                          # the one he came in is always the first
		out.append(["race_mine", "Moje auto – " + _own.car_name, ""])
	for q: Array in CARS:
		out.append([q[0], q[1], ""])
	out.append(["race_back", "Zpět", ""])
	return out


func _ask_track() -> void:
	_state = "track"
	_menu.show_list("KTERÝ OKRUH?", TRACKS, 1 if _short else 0)


func _ask_car() -> void:
	_state = "car"
	var l := _car_list()
	var at := l.size() - 1 - CARS.size()
	var first := 0
	for i in CARS.size():
		if _is(car, CARS[i]) and car != _own:
			first = at + i
	_menu.show_list("KTERÉ AUTO?", l, first)


## Puts the car on the road: s metres after the start line, o to the right
func _put(s: float, o: float) -> void:
	var x: Transform3D = track.frame(s, o, 0.75)
	_teleport(car, x)
	_i = posmod(roundi(s / track.ds), track.n)
	main.rig.yaw = atan2(-x.basis.z.x, -x.basis.z.z)
	main.rig.pitch = -0.18


## Puts a car somewhere else and looks after it for a moment: a physics step that was just running can write the old place back.
func _teleport(c, x: Transform3D) -> void:
	var mine: int = int(c.get_meta("tele", 0)) + 1
	c.set_meta("tele", mine)
	for k in 8:
		if not is_instance_valid(c) or c.get_meta("tele", 0) != mine:
			return
		if k == 0 or not c.global_position.is_finite() or c.global_position.distance_to(x.origin) > 25.0:
			Calm.wake(c)
			c.freeze = false
			c.sleeping = false
			c._anchor = Vector3.INF
			c._calm = 0
			c._stood_t = -1.0                                # do not come back to where it stood before
			PhysicsServer3D.body_set_state(c.get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, x)
			PhysicsServer3D.body_set_state(c.get_rid(), PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
			PhysicsServer3D.body_set_state(c.get_rid(), PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
			c.global_transform = x
			c.linear_velocity = Vector3.ZERO
			c.angular_velocity = Vector3.ZERO
			c.reset_physics_interpolation()
		await get_tree().physics_frame


func _to_menu(first := 0) -> void:
	_clear_race()
	_state = "menu"
	_mode = ""
	_put(-12.0, 3.4)
	_hold(true)
	_cam.global_position = car.global_position + Vector3.UP * 0.4
	main.rig.set_target(_cam, 7.0, 1.0)
	main.rig._last_mouse = Time.get_ticks_msec() / 1000.0 + 9999.0
	if _menu == null:
		_menu = Pics.new()
		_menu.open(g, "ZÁVODNÍ OKRUH", MAIN, first)
	else:
		_menu.show_list("ZÁVODNÍ OKRUH", MAIN, first)
	Speaker.say("b_race")


func _hold(on: bool) -> void:
	if is_instance_valid(car):
		Calm.wake(car)                                   # a waiting car is simply a parked one (freezing it here once cost it its wheels)
		car.driven = not on
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO
		car._anchor = Vector3.INF
		car._calm = 0
		car.sleeping = false


func _shut_menu() -> void:
	if _menu:
		_menu.close()
	_menu = null


func _go(mode: String) -> void:
	_shut_menu()
	_clear_race()
	_mode = mode
	main.rig._last_mouse = 0.0
	main.rig.set_target(car, 7.5, 1.7)
	_seen = 0
	_lap = 0
	_lap_t = 0.0
	_last = 0.0
	_started = false
	_show = []
	_over = []
	match mode:
		"cars":
			_grid()
			_place = RIVALS.size() + 1
			_put(-9.0 - 5 * 9.0, 3.4)
			_s = -54.0
			_hold(true)
			_state = "wait"
			_t = 0.0
			Speaker.say("s_ra_go")
		_:
			_put(-90.0 if mode == "time" else -30.0, 0.0)
			_s = -90.0 if mode == "time" else -30.0
			_hold(false)
			_state = "drive"
			if mode == "time":
				_make_ghost()
				g.big("JEDEŠ NA ČAS!", 2.0)
			else:
				g.big("VOLNÁ JÍZDA", 2.0)


func _clear_race() -> void:
	for q: Dictionary in _rivals:
		if is_instance_valid(q["n"]):
			q["n"].queue_free()
		if is_instance_valid(q["b"]):
			q["b"].queue_free()
	_rivals = []
	if is_instance_valid(_ghost):
		_ghost.queue_free()
	_ghost = null
	_rec = []
	g.list("")


func stop() -> void:
	_shut_menu()
	var was := _state not in ["", "go"]
	_state = ""
	_mode = ""
	_clear_race()
	if is_instance_valid(_hud):
		_hud.queue_free()
	_hud = null
	if is_instance_valid(_cam):
		_cam.queue_free()
	_cam = null
	hud_busy = false
	if not was:
		return
	if track:
		track.visible = false
	main.prague.visible = true
	main.quiet = false
	main.rig._last_mouse = 0.0
	_armed = false
	if car != _own or not is_instance_valid(car):
		_leave()
		car = _own if is_instance_valid(_own) else null
	if is_instance_valid(car):
		_teleport(car, _from)
		car.driven = main.current_car == car
		if main.current_car == null:
			main._enter_car(car)
		main.rig.set_target(car, 7.5, 1.7)
		main.rig.yaw = atan2(-_from.basis.z.x, -_from.basis.z.z)
	else:
		pl().global_position = _from.origin
		pl().set_active(true)
		main.rig.set_target(pl(), 4.0, 1.5)
	_own = null
	main.hud.flash_black(1.2)
	car = null


func _keep() -> void:
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_data))


# ------------------------------------------------------------------------------------- choosing
func voice_repeat() -> Array:
	return ["b_race"]


func pictures() -> bool:
	return _menu != null


func choices() -> int:
	return _menu.tiles.size() if _menu else 0


func nav(dx: int, dy: int) -> void:
	if _menu:
		_menu.nav(dx, dy)


func nav_ok() -> void:
	if _menu:
		number(_menu.sel + 1)


func touch(p: Vector2) -> bool:
	return _menu != null and _menu.touch(p)


func press_e() -> bool:
	if _menu:
		nav_ok()
	elif _state in ["table", "end"] and _t > 0.6:
		_to_menu(3 if _state == "table" else 0)
	elif _state == "drive" and _mode != "cars" and is_instance_valid(car) and car.speed_kmh() < 25.0:
		_to_menu(0 if _mode == "time" else 2)
	return true


func number(k: int) -> void:
	if _menu == null or k < 1 or k > _menu.tiles.size():
		return
	Sfx.play_ui(self, "step0", -8.0)
	if _state == "menu":
		match k:
			1, 3:
				_want = "time" if k == 1 else "free"
				_ask_track()
			2:
				_want = "cars"
				_state = "level"
				_menu.show_list("S KÝM POJEDEŠ?", HARD, _lev)
			4:
				_shut_menu()
				_state = "table"
				_t = 0.0
				Speaker.say("s_ra_table")
			5: g.finish("ZPÁTKY DOMA!", 0, "Vylepši si auto v dílně a přijeď zas")
	elif _state == "level":
		if k == 4:
			_state = "menu"
			_menu.show_list("ZÁVODNÍ OKRUH", MAIN, 1)
		else:
			_lev = k - 1
			_ask_track()
	elif _state == "track":
		if k == 3:
			_state = "menu"
			_menu.show_list("ZÁVODNÍ OKRUH", MAIN, ["time", "cars", "free"].find(_want))
		else:
			_short = k == 2
			_ask_car()
	elif _state == "car":
		var l := _car_list()
		var i := k - 1 - (l.size() - 1 - CARS.size())
		if k == l.size():
			_ask_track()
			return
		if _short != track.short:
			_lay(_short)
		_best = float(_rd().get("t", 0.0))
		if i >= 0:
			_pick = i
			if not _is(car, CARS[i]):
				_borrow(i)
		elif car != _own:
			_leave()
			car = _own
			main._enter_car(car)
		_go(_want)


# ------------------------------------------------------------------------------------- the ghost of the best lap
func _shell(style: String, model: String, kit: Dictionary) -> Node3D:
	var c: Node3D = main.net_world._copy_car(style, model)
	add_child(c)
	if not kit.is_empty():
		Tuning.apply(c, Tuning.clean(kit))
	return c


func _make_ghost() -> void:
	var g_: Array = _rd().get("ghost", [])
	if g_.size() < 20:
		return
	_g_path = g_
	_ghost = _shell(str(_rd().get("style", "sedan")), str(_rd().get("model", "")), {})
	var m := Kit.flat(Color(0.55, 0.85, 1.0, 0.33), true)
	for q in _ghost.find_children("*", "MeshInstance3D", true, false):
		q.material_override = m
	_ghost.visible = false


func _tick_ghost() -> void:
	if not is_instance_valid(_ghost):
		return
	var f := _lap_t / 0.2
	var i := int(f)
	_ghost.visible = _started and i + 1 < _g_path.size()
	if _ghost.visible:
		var a: Array = _g_path[i]
		var b: Array = _g_path[i + 1]
		_ghost.global_transform = Transform3D(Basis.from_euler(Vector3(lerp_angle(a[4], b[4], f - i), lerp_angle(a[3], b[3], f - i), 0)), Track.AT + Vector3(a[0], a[1], a[2]).lerp(Vector3(b[0], b[1], b[2]), f - i))


# ------------------------------------------------------------------------------------- the other cars: they run along the racing line
func _grid() -> void:
	var lv: Array = LEVEL[_lev]
	for q in RIVALS.size():
		var r: Array = RIVALS[q]
		var kit := {"paint": r[3], "deco": (q * 2 + 1) % 8, "wheels": q + 1}
		if _lev > 0:
			kit["wing"] = 1 + q % 3
			kit["front"] = 1 + q % 2
		if _lev > 1:
			kit["glow"] = 1 + q
			kit["rear"] = 5
		var n := _shell(r[1], r[2], kit)
		n.set_meta("kitted", true)
		var b := AnimatableBody3D.new()
		b.sync_to_physics = false
		add_child(b)
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.8, 1.3, 4.2)
		cs.shape = box
		cs.position.y = 0.8
		b.add_child(cs)
		var e := AudioStreamPlayer3D.new()
		e.stream = Sfx.stream("engine_race" if _lev == 2 else "engine_e46", true)
		e.unit_size = 8.0
		e.max_distance = 140.0
		e.bus = "Zvuky"
		e.volume_db = -8.0
		n.add_child(e)
		e.play()
		var f := 1.0 - q * 0.022                            # the first one is the best driver
		var v := PackedFloat32Array()                      # the speed he dares at every point
		v.resize(track.n)
		for i in track.n:
			v[i] = minf(lv[0] / 3.6 * f, sqrt(lv[1] * f * f / maxf(track.kr[i], 0.0004)))
		for turn in 2:
			for i in range(track.n - 1, -1, -1):
				v[i] = minf(v[i], sqrt(v[(i + 1) % track.n] ** 2 + 2.0 * lv[2] * f * track.ds))
		var o := 3.4 if q % 2 else -3.4
		_rivals.append({"n": n, "b": b, "e": e, "name": r[0], "s": -9.0 - q * 9.0, "v": 0.0, "o": o, "dodge": 0.0, "speeds": v, "acc": lv[3] * f, "done": false})
		_rival_place(_rivals[-1], 0.016)
		Kit.text(n, r[0], Vector3(0, 2.3, 0), 0.34, Tuning.PAINTS[r[3] - 1][1].lightened(0.4), true, 120.0)


func _rival_place(q: Dictionary, delta: float) -> void:
	var x: Transform3D = track.frame(q["s"], q["o"], 0.03)
	var was: Vector3 = q.get("p", x.origin - x.basis.z)
	var f := x.origin - was
	if f.length() > 0.02:                                   # the nose follows the way he really goes
		q["dir"] = (q.get("dir", x.basis.z) as Vector3).lerp(f.normalized(), clampf(delta * 14.0, 0.0, 1.0)).normalized()
	q["p"] = x.origin
	x.basis = Basis.looking_at(-(q.get("dir", x.basis.z) as Vector3), Vector3.UP)
	q["n"].global_transform = x
	q["b"].global_transform = x


func _tick_rivals(delta: float, go: bool) -> void:
	var N: int = track.n
	var L: float = track.length
	var mine := _side_of(car.global_position)
	for q: Dictionary in _rivals:
		if not is_instance_valid(q["n"]):
			continue
		if go:
			var i := posmod(int(q["s"] / track.ds), N)
			var want: float = q["speeds"][i]
			want *= 1.0 + clampf((_s - q["s"]) / 900.0, -0.07, 0.06)      # nobody is left quite alone
			# somebody in front? to the other side, or slowly behind him
			var aim: float = track.line[i]
			var block := INF
			var bv := 0.0
			var others: Array = [[_s, mine, car.forward_speed()]]
			for z: Dictionary in _rivals:
				if z != q:
					others.append([z["s"], z["o"], z["v"]])
			for z: Array in others:
				var gap: float = z[0] - q["s"]
				if gap > -4.5 and gap < 10.0 + q["v"] * 0.7 and absf(z[1] - q["o"]) < 2.7 and gap < block and (gap > 0.5 or z[0] == _s):
					block = gap
					bv = z[2]
					aim = z[1] + (3.1 if z[1] < 0.0 else -3.1)
			if block < 6.0 + q["v"] * 0.25 and block > 0.0:
				want = minf(want, maxf(bv - 0.5, 2.0 if bv < 2.0 else 0.0))
			q["o"] = move_toward(q["o"], clampf(aim, -6.2, 6.2), delta * clampf(q["v"] * 0.10, 0.3, 3.2))
			if q["done"]:
				want = minf(want, 16.0)
			q["v"] = move_toward(q["v"], want, delta * (q["acc"] if want > q["v"] else 14.0))
			q["s"] += q["v"] * delta
			if not q["done"] and q["s"] >= L * _laps():
				q["done"] = true
				_over.append(q["name"])
		_rival_place(q, delta)
		for w in q["n"].wheels:
			w.rotate_object_local(Vector3.RIGHT, wrapf(q["v"] * delta / 0.33, -PI, PI))
		q["e"].pitch_scale = 0.6 + minf(1.3, q["v"] * 0.026)


# ------------------------------------------------------------------------------------- where on the circuit we are
func _side_of(p: Vector3) -> float:
	return (p - track.p[_i]).dot(track.r[_i])


func _locate() -> void:
	var p: Vector3 = car.global_position
	var N: int = track.n
	var best := INF
	var at := _i
	for d in range(-9, 10):
		var i := posmod(_i + d, N)
		var l: float = Vector2(track.p[i].x - p.x, track.p[i].z - p.z).length_squared()
		if l < best:
			best = l
			at = i
	if best > 3600.0:                                       # somewhere else altogether
		for i in N:
			var l: float = track.p[i].distance_squared_to(p)
			if l < best:
				best = l
				at = i
	var step := wrapi(at - _i, -N / 2, N / 2)
	_i = at
	_s += step * track.ds
	if step > 0 and wrapi(at - _seen, -N / 2, N / 2) in range(1, 26):
		_seen = at


func _tick_lap(delta: float) -> void:
	var before := _i
	var x0: float = _along()
	_locate()
	if _started:
		_lap_t += delta
	var N: int = track.n
	if before > N - 40 and _i < 40:                          # over the line
		var v := maxf(car.linear_velocity.length(), 1.0)
		var late := clampf(_along() / v, 0.0, delta * 3.0)       # the line was crossed a little before this frame
		if _started and _seen > N - 45:
			_lap_done(_lap_t - late)
		elif _started:
			main.hud.notify("Zkratka se nepočítá!", 3.0)
		_started = true
		_seen = 0
		_lap_t = late
		_rec = []
		_rec_t = 0.0
	elif before < 40 and _i > N - 40:
		_seen = _i if not _started else _seen
	if _started and _mode != "cars":
		_rec_t -= delta
		if _rec_t <= 0.0 and _rec.size() < 3000:
			_rec_t += 0.2
			var p: Vector3 = car.global_position - Track.AT
			var e: Vector3 = car.global_basis.get_euler()
			_rec.append([snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01), snappedf(e.y, 0.001), snappedf(e.x, 0.001)])
	# the wrong way round
	var f: Vector3 = track.ahead(_i * track.ds)
	if car.linear_velocity.dot(f) < -4.0:
		_wrong += delta
		if _wrong > 2.0:
			_wrong = -6.0
			g.big("OBRÁCENĚ!", 2.0, Color(1.0, 0.4, 0.3))
			Speaker.say("s_ra_wrong")
	else:
		_wrong = maxf(minf(_wrong, 0.0), 0.0) if _wrong > 0.0 else minf(0.0, _wrong + delta)
	# gravel and grass hold the wheels
	if absf(_side_of(car.global_position)) > 9.6 and car.linear_velocity.length() > 9.0:
		car.apply_central_force(-car.linear_velocity * car.mass * (0.10 if car.off_road else 0.35))
	# on the roof or somewhere where he cannot get back
	var bad: bool = car.global_basis.y.y < 0.35 or car.global_position.y < track.p[_i].y - 6.0
	_lost = _lost + delta if bad else 0.0
	if _lost > 2.0 or Input.is_action_just_pressed("reset_car") and _state == "drive":
		_lost = 0.0
		_put(_i * track.ds, 0.0)


func _along() -> float:                                    # metres after the start line, near it
	return (car.global_position - track.p[0]).dot(track.ahead(0.0))


func _lap_done(t: float) -> void:
	_lap += 1
	_last = t
	if t < 50.0:
		return
	var rec := _best <= 0.0 or t < _best
	if rec:
		_best = t
		_rd()["t"] = snappedf(t, 0.001)
		_rd()["car"] = car.car_name
		_rd()["style"] = car.style
		_rd()["model"] = car.model
		if _mode != "cars" and _rec.size() > 20:
			_rd()["ghost"] = _rec.duplicate()
		_keep()
		Laps.add(t, car.car_name, 2 if _short else 1)
	if _mode != "cars":
		if rec:
			g.big("NOVÝ REKORD!  " + clock(t), 3.5)
			Speaker.say("s_ra_rec")
			Sfx.play_ui(self, "goal_cheer", -4.0)
			Kit.confetti(self, car.global_position + car.global_basis.z * 12.0 + Vector3.UP * 3.0, 90)
			g.earn(100)
			if _mode == "time":
				if is_instance_valid(_ghost):
					_ghost.queue_free()
				_ghost = null
				_make_ghost()
		else:
			g.big(clock(t), 3.0)
			Speaker.say("s_ra_lap")
			g.earn(20)


# ------------------------------------------------------------------------------------- every frame
func tick(delta: float) -> void:
	_t += delta
	if _state == "go":
		if _t > 0.5:
			_arrive()
		return
	if _state == "" or track == null:
		return
	if not is_instance_valid(car) or main.current_car != car:       # he got out: back into the car
		if is_instance_valid(car) and main.current_car == null:
			main._enter_car(car)
			if _menu:
				main.rig.set_target(_cam, 7.0, 1.0)
		else:
			g.quit_game()
			return
	if not car.driven and not car.freeze:
		car.linear_velocity = Vector3(0, minf(car.linear_velocity.y, 0.5), 0)
	if is_instance_valid(_hud):
		_hud.queue_redraw()
	main.hud.set_objective("", null)
	match _state:
		"menu", "level", "track", "car", "table":
			main.hud.set_speed(0, "")
			main.hud.set_hint("" if _menu else "E – zpět")
			main.rig.yaw += delta * 0.16
		"wait":
			main.hud.set_hint("")
			main.hud.set_speed(0, car.car_name)
			var was := int(_t - delta)
			if _t < 4.0 and int(_t) != was and int(_t) >= 1:
				g.big(str(4 - int(_t)), 0.9)
				Sfx.play_ui(self, "crossing_bell", -8.0)
			if _t >= 4.0:
				_hold(false)
				_state = "drive"
				_lap_t = 0.0
				g.big("JEĎ!", 1.2, Color(0.4, 1.0, 0.4))
				Sfx.play_ui(self, "horn_kamion", -10.0)
			_tick_rivals(delta, false)
		"drive":
			main.hud.set_speed(car.speed_kmh(), car.car_name, car.gear if car.get("gear") is int else 0)
			main.hud.set_hint("E – menu závodů" if _mode != "cars" and car.speed_kmh() < 25.0 else "")
			_tick_lap(delta)
			_tick_ghost()
			if _mode == "cars":
				_tick_rivals(delta, true)
				_race_place()
		"end":
			main.hud.set_speed(car.speed_kmh(), car.car_name)
			main.hud.set_hint("E – dál")
			_locate()
			_tick_rivals(delta, true)
			car.linear_velocity *= maxf(0.0, 1.0 - delta * 0.7)


func _race_place() -> void:
	_place = 1
	for q: Dictionary in _rivals:
		if q["done"] or q["s"] > _s:
			_place += 1
	var laps := _laps()
	if _started and _lap == laps - 1 and laps > 1 and not has_meta("said"):
		set_meta("said", true)
		g.big("POSLEDNÍ KOLO!", 2.0)
		Speaker.say("s_ra_final")
	if _lap >= laps:
		_state = "end"
		_t = 0.0
		remove_meta("said")
		_over.append("TY")
		_place = _over.size()
		var pay: int = int(LEVEL[_lev][5] * [1.0, 0.6, 0.4, 0.2, 0.15, 0.1][clampi(_place - 1, 0, 5)]) * 2
		g.earn(pay)
		_show = ["%d. MÍSTO" % _place, "+%d Kč" % pay]
		if _place == 1:
			Kit.confetti(self, car.global_position + car.global_basis.z * 10.0 + Vector3.UP * 3.0, 160)
			Sfx.play_ui(self, "goal_cheer", 0.0)
			Speaker.say("s_ra_win")
			g.done[id] = int(g.done.get(id, 0)) + 1
		else:
			Speaker.say("s_ra_end")
		g._save()


# ------------------------------------------------------------------------------------- the panel on the screen
func _put_text(f: Font, p: Vector2, s: String, size: int, col := Color(1, 1, 1)) -> void:
	_hud.draw_string_outline(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, maxi(6, size / 4), Color(0.07, 0.07, 0.11))
	_hud.draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _mid_text(f: Font, y: float, s: String, size: int, col := Color(1, 1, 1)) -> void:
	_put_text(f, Vector2((_hud.size.x - f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x) * 0.5, y), s, size, col)


func _draw_hud() -> void:
	if track == null or _state in ["", "go"]:
		return
	var vp := _hud.size
	var f := _hud.get_theme_default_font()
	if _state == "table":
		_draw_table(vp, f)
		return
	if _state in ["menu", "level", "track", "car"]:
		return
	# little map
	var R := Rect2(vp.x - 300.0, 158.0 if main.hud.touch else 120.0, 270.0, 170.0)
	var to := func(p: Vector3) -> Vector2:
		var q := p - Track.AT
		return R.get_center() + (Vector2(q.x, q.z) - (Vector2(0, -90) if _short else Vector2.ZERO)) * (0.23 if _short else 0.137)
	_hud.draw_rect(R.grow(12.0), Color(0.07, 0.08, 0.13, 0.55))
	var pts := PackedVector2Array()
	for i in range(0, track.n, 9):
		pts.append(to.call(track.p[i]))
	pts.append(pts[0])
	_hud.draw_polyline(pts, Color(0, 0, 0, 0.8), 9.0, true)
	_hud.draw_polyline(pts, Color(1, 1, 1), 4.0, true)
	_hud.draw_circle(to.call(track.p[0]), 5.0, Color(0.9, 0.2, 0.15))
	for q: Dictionary in _rivals:
		if q.has("p"):
			_hud.draw_circle(to.call(q["p"]), 6.0, Color(0, 0, 0))
			_hud.draw_circle(to.call(q["p"]), 4.5, Color(1.0, 0.45, 0.2))
	if is_instance_valid(car):
		_hud.draw_circle(to.call(car.global_position), 9.0, Color(0, 0, 0))
		_hud.draw_circle(to.call(car.global_position), 7.0, YEL)
	# clocks
	if _state == "end":
		_mid_text(f, vp.y * 0.36, _show[0], 90, YEL)
		_mid_text(f, vp.y * 0.36 + 60.0, _show[1], 44)
		for i in _over.size():
			_mid_text(f, vp.y * 0.36 + 120.0 + i * 38.0, "%d.   %s" % [i + 1, _over[i]], 30, YEL if _over[i] == "TY" else Color(1, 1, 1))
		return
	if _mode == "cars":
		_put_text(f, Vector2(40, 190), "%d." % _place, 96, YEL if _place == 1 else Color(1, 1, 1))
		_put_text(f, Vector2(150, 190), "z %d" % (_rivals.size() + 1), 34)
		_put_text(f, Vector2(40, 240), "KOLO  %d / %d" % [mini(_lap + 1, _laps()), _laps()], 32)
	else:
		_mid_text(f, 96.0, clock(_lap_t) if _started else "0:00.00", 60, Color(1, 1, 1) if _best <= 0.0 or _lap_t < _best else Color(1.0, 0.6, 0.5))
		if _last > 0.0:
			_put_text(f, Vector2(40, 170), "Poslední   " + clock(_last), 30)
		if _best > 0.0:
			_put_text(f, Vector2(40, 210), "Nejlepší   " + clock(_best), 30, YEL)


func _draw_table(vp: Vector2, f: Font) -> void:
	var w := 700.0
	for side in 2:
		var rows := Laps.table(side + 1)
		var x := vp.x * 0.5 + (-w - 14.0 if side == 0 else 14.0)
		_hud.draw_rect(Rect2(x, 90, w, vp.y - 220), Color(0.07, 0.08, 0.13, 0.86))
		_hud.draw_rect(Rect2(x, 90, w, 6), YEL)
		if _maps.is_empty():
			_maps = [load("res://ui/tune/race_long.png"), load("res://ui/tune/race_short.png")]
		_hud.draw_texture_rect(_maps[side], Rect2(x + 24, 112, 96, 72), false)
		_put_text(f, Vector2(x + 146, 162), ["VELKÝ OKRUH", "MALÝ OKRUH"][side], 42, YEL)
		if rows.is_empty():
			_put_text(f, Vector2(x + 90, 300), "Zatím nikdo nejel. Buď první!", 32)
		for i in mini(rows.size(), 12):
			var r: Dictionary = rows[i]
			var col := YEL if r["mine"] else Color(1, 1, 1)
			var y := 228.0 + i * 41.0
			_put_text(f, Vector2(x + 24, y), "%d." % (i + 1), 30, [Color(1.0, 0.80, 0.2), Color(0.82, 0.85, 0.92), Color(0.88, 0.58, 0.32)][i] if i < 3 else col)
			_put_text(f, Vector2(x + 82, y), r["n"], 30, col)
			_put_text(f, Vector2(x + 350, y), clock(r["t"]), 30, col)
			_put_text(f, Vector2(x + 500, y), str(r["c"]).left(13), 24, col)
