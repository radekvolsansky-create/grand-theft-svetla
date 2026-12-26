extends "res://scripts/games/game.gd"
## Drift for money: slide until the tyres are gone. Long slides and circling the tyre stacks multiply the
## points, a crash loses the running score, and for the money you buy the next set.

const TYRES := 100
const CARS := [["e46", "BMW 330Ci na drift", 0, 1.9], ["shelby", "Mustang Shelby GT500", 6000, 1.9], ["torino", "Ford Torino GT", 15000, 1.9]]
const WORDS := ["KVÍÍÍK!", "ŠÍÍÍÍ!", "BOKEM!", "PARÁDA!", "GUMÁÁÁ!", "BOMBA!"]
var car = null
var _pick := 0
var _box: Array
var _stacks: Array = []
var _wear := 0.0
var _total := 0
var _run := 0.0
var _mult := 1.0
var _hold := 0.0
var _gap := 0.0
var _angle := 0.0
var _word := 0.0
var _smoke: Array = []
var _over := false
var _orbit := 0.0
var _orb_a := 0.0
var _hit := 0.0


func setup(d: Dictionary) -> void:
	hud_busy = false
	g.spots[id] = v3(d["drift"]["desk"])
	_box = d["drift"]["box"]
	for s: Array in d["drift"]["stacks"]:
		_stacks.append(v3(s))


func invite() -> String:
	var free: bool = not g.best.has("drift")
	return "E – driftovat s %s   (nové gumy %s)%s" % [CARS[_pick][1], "první sada zdarma" if free else "%d Kč" % TYRES, "     T – jiné auto" if _open() > 1 else ""]


func best_text() -> String:
	return "     rekord %d bodů" % int(g.best["drift"]) if g.best.has("drift") else ""


func _open() -> int:
	var n := 0
	for c: Array in CARS:
		if float(g.best.get("drift", 0)) >= c[2]:
			n += 1
	return n


func _unhandled_input(e: InputEvent) -> void:
	if g and g.active == null and e.is_action_pressed("roof") and g._near() == id and _open() > 1:
		_pick = (_pick + 1) % _open()


func start() -> void:
	if g.best.has("drift") and not g.spend(TYRES):
		main.hud.notify("Na nové gumy nemáš, kamarád ti půjčil ojeté.", 4.0)
		_wear = 0.45
	else:
		_wear = 0.0
	_total = 0
	_run = 0.0
	_mult = 1.0
	_over = false
	_slid = false
	var c: Array = CARS[_pick]
	car = main._make_car(c[1], "e46" if c[0] == "e46" else "sedan", Color(0.95, 0.45, 0.10), "" if c[0] == "e46" else c[0])
	car.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(_box[2] - 12.0, g.spots[id].y + 0.7, _box[3] - 14.0))
	main.add_child(car)
	main.Cartoon.toonify(car)
	car.slide_help = false
	car.rear_grip = c[3]
	car.front_grip = 2.55
	car.max_engine = 6200.0
	car.steer_low = 0.68
	car.steer_high = 0.42
	car.steer_fade_kmh = 90.0
	car.crashed.connect(_on_crash)
	car.contact_monitor = true
	car.max_contacts_reported = 6
	_make_walls()
	main._enter_car(car)
	main.rig.distance = 9.0
	for s: float in [-1.0, 1.0]:
		var p := CPUParticles3D.new()
		p.amount = 34
		p.lifetime = 1.5
		p.local_coords = false
		p.direction = Vector3(0, 1, -0.6)
		p.spread = 28.0
		p.initial_velocity_min = 0.8
		p.initial_velocity_max = 2.4
		p.gravity = Vector3(0, 0.9, 0)
		p.scale_amount_min = 0.7
		p.scale_amount_max = 1.5
		var cv := Curve.new()
		cv.add_point(Vector2(0, 0.25))
		cv.add_point(Vector2(0.35, 1.0))
		cv.add_point(Vector2(0.8, 0.8))
		cv.add_point(Vector2(1, 0.0))
		p.scale_amount_curve = cv
		var sm := SphereMesh.new()
		sm.radius = 0.55
		sm.height = 0.95
		sm.radial_segments = 9
		sm.rings = 5
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0.97, 0.97, 0.96)
		sm.material = m
		p.mesh = sm
		p.emitting = false
		p.position = Vector3(s * 0.7, 0.25, -1.5)
		car.add_child(p)
		_smoke.append(p)
	g.big("BOKEM!", 1.4)
	main.hud.notify("Rozjeď se, zatoč a zatáhni mezerník. Čím delší smyk, tím větší násobič. Kolem gum dvojnásob!", 6.0)


var _slid := false
var _slow := 0.0
var _push := 0.0
var _stuck := 0.0
var _walls: Array = []


## Arcade sliding: the handbrake, or full throttle with the wheel turned, breaks the back loose. The nose then
## follows the steering (up to about 45 degrees) and the car swings round on a wide or a tight arc.
func _physics_process(delta: float) -> void:
	if g == null or g.active != self or car == null or not is_instance_valid(car) or main.current_car != car:
		return
	var vel: Vector3 = car.linear_velocity
	var hv := Vector2(vel.x, vel.z)
	var v := hv.length()
	var st := Input.get_axis("move_right", "move_left")
	var th := Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
	var hand := Input.is_action_pressed("handbrake")
	var touch := 0
	for w: VehicleWheel3D in car._wheels:
		if w.is_in_contact():
			touch += 1
	var fwd: float = vel.dot(car.global_basis.z)
	_push = _push + delta if th > 0.8 and absf(st) > 0.55 and v > 7.0 and fwd > 0.0 else 0.0
	if not _slid:
		if touch >= 3 and v > 5.5 and fwd > 2.0 and _hit <= 0.0 and (hand and absf(st) > 0.1 or _push > 0.35):
			_slid = true
			_slow = 0.0
	_rescue(delta, th, v, touch)
	if not _slid:
		return
	if v < 2.5 or touch < 2 or fwd < -1.0 or _hit > 0.0 or _touching():
		_grip()
		return
	car.rear_grip = 0.02
	for w: VehicleWheel3D in car._wheels:
		w.wheel_friction_slip = 0.02
	var h := atan2(car.global_basis.z.x, car.global_basis.z.z)
	var d := atan2(hv.x, hv.y)
	var b := angle_difference(d, h)
	var turn := 15.5 * sin(b) / maxf(v, 5.0)
	var want := st * (0.86 if hand else 0.76)
	# forces, not velocities: overwriting those would cancel the suspension
	var dw: float = (turn + 3.6 * (want - b) - car.angular_velocity.y) * (1.0 - exp(-9.0 * delta))
	car.apply_torque_impulse(Vector3.UP * dw / maxf(car.get_inverse_inertia_tensor().y.y, 0.00001))
	d += turn * delta
	v += (th * 5.4 - 1.0 - 0.028 * v * v - (2.5 if hand else 0.0)) * delta
	car.apply_central_impulse((Vector3(sin(d) * v, 0, cos(d) * v) - Vector3(vel.x, 0, vel.z)) * car.mass)
	_slow = _slow + delta if absf(b) < 0.12 and absf(st) < 0.2 else 0.0
	if _slow > 0.25:
		_grip()


## Back to normal tyres on all four wheels. Every way out of a slide has to go through here.
func _grip() -> void:
	_slid = false
	_slow = 0.0
	_push = 0.0
	car.rear_grip = CARS[_pick][3]
	car.front_grip = 2.55
	for w: VehicleWheel3D in car._wheels:
		w.wheel_friction_slip = car.front_grip if w.use_as_steering else car.rear_grip


## Leaning on a barrier or a stack of tyres?
func _touching() -> bool:
	for b: Node3D in car.get_colliding_bodies():
		if b.get_parent() == self:
			return true
	return false


## The car must never stay stuck: throttle on and not moving, on its side, or under the ground.
func _rescue(delta: float, th: float, v: float, touch: int) -> void:
	var y: float = g.spots[id].y
	var p: Vector3 = car.global_position
	var bad: bool = p.y < y - 0.6 or p.y > y + 4.0 or car.global_basis.y.y < 0.5
	_stuck = _stuck + delta if bad or (absf(th) > 0.3 and v < 1.2) or (touch < 2 and v < 1.2) else maxf(0.0, _stuck - delta * 3.0)
	if _stuck < (0.5 if bad else 1.6):
		return
	_stuck = 0.0
	_grip()
	var mid := Vector3((_box[0] + _box[2]) * 0.5, 0, (_box[1] + _box[3]) * 0.5)
	var q := p + (mid - p).normalized() * 5.0
	q.x = clampf(q.x, _box[0] + 5.0, _box[2] - 5.0)
	q.z = clampf(q.z, _box[1] + 5.0, _box[3] - 5.0)
	for s: Vector3 in _stacks:
		var o := Vector3(q.x - s.x, 0, q.z - s.z)
		if o.length() < 5.5:
			q = s + (o.normalized() if o.length() > 0.1 else Vector3.RIGHT) * 5.5
	_place(q, atan2(mid.x - q.x, mid.z - q.z))
	Kit.pop(main, "HOP!", q + Vector3.UP * 2.0, 0.8, Color(0.6, 0.85, 1.0))


func _place(p: Vector3, yaw: float) -> void:
	p.y = g.spots[id].y + 0.7
	car.global_transform = Transform3D(Basis(Vector3.UP, yaw), p)
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.reset_physics_interpolation()


## Solid blocks just in front of the drawn barriers and around the tyre stacks (those in the map are hollow shells
## that a fast car can get into). They exist only during the game.
func _make_walls() -> void:
	var y: float = g.spots[id].y
	var o := 1.2
	var x0: float = _box[0] - o
	var x1: float = _box[2] + o
	var z0: float = _box[1] - o
	var z1: float = _box[3] + o
	var mx := (x0 + x1) * 0.5
	var mz := (z0 + z1) * 0.5
	for b: Array in [[Vector3(x0 - 2, y, mz), Vector3(4, 5, z1 - z0 + 8)], [Vector3(x1 + 2, y, mz), Vector3(4, 5, z1 - z0 + 8)], [Vector3(mx, y, z0 - 2), Vector3(x1 - x0 + 8, 5, 4)], [Vector3(mx, y, z1 + 2), Vector3(x1 - x0 + 8, 5, 4)]]:
		var sh := BoxShape3D.new()
		sh.size = b[1]
		_solid(b[0], sh)
	for s: Vector3 in _stacks:
		var c := CylinderShape3D.new()
		c.radius = 1.4
		c.height = 3.4
		_solid(s, c)


func _solid(p: Vector3, sh: Shape3D) -> void:
	var b := StaticBody3D.new()
	var m := PhysicsMaterial.new()
	m.friction = 0.05
	m.bounce = 0.35
	b.physics_material_override = m
	var c := CollisionShape3D.new()
	c.shape = sh
	b.add_child(c)
	add_child(b)
	b.global_position = p
	_walls.append(b)


func _on_crash(_c, kmh: float) -> void:
	if g.active != self or kmh < 14.0 or _hit > 0.0:
		return
	_hit = 0.5
	_grip()
	if _run > 50.0:
		_total += int(_run * 0.5)
		Kit.pop(main, "AU! jen +%d" % int(_run * 0.5), car.global_position + Vector3.UP * 2.0, 0.9, Color(1.0, 0.35, 0.3))
	_run = 0.0
	_mult = 1.0
	_hold = 0.0


func _bank() -> void:
	var p := int(_run * _mult)
	if p > 30:
		_total += p
		Kit.pop(main, "+%d" % p, car.global_position + Vector3.UP * 2.4, 1.0, Color(0.5, 0.95, 0.5))
		Sfx.play_ui(self, "crossing_bell", -12.0)
	_run = 0.0
	_mult = 1.0
	_hold = 0.0
	_orbit = 0.0


func tick(delta: float) -> void:
	if car == null or not is_instance_valid(car):
		return
	if main.current_car != car:             # got out
		if not _over:
			_end()
		return
	_hit -= delta
	var vel: Vector3 = car.linear_velocity
	vel.y = 0.0
	var kmh := vel.length() * 3.6
	var side: float = vel.dot(car.global_basis.x)
	var fwd: float = vel.dot(car.global_basis.z)
	_angle = rad_to_deg(atan2(absf(side), maxf(0.01, absf(fwd)))) if kmh > 12.0 else 0.0
	var on := _angle > 11.0 and fwd > -1.0 and kmh > 14.0
	if on:
		_gap = 0.0
		_hold += delta
		var near := 1.0
		for s: Vector3 in _stacks:
			var r: Vector3 = car.global_position - s
			if Vector2(r.x, r.z).length() < 11.5:
				near = 2.0
				var a := atan2(r.x, r.z)
				_orbit += angle_difference(_orb_a, a) if _orbit != 0.0 else 0.001
				_orb_a = a
		if near < 2.0:
			_orbit = 0.0
		elif absf(_orbit) > TAU:
			_orbit = 0.0
			_run += 400.0
			g.big("KOLEČKO KOLEM GUM! +400", 1.4)
		_run += clampf(_angle, 0.0, 70.0) * kmh * 0.045 * near * delta
		var m := minf(5.0, 1.0 + floorf(_hold / 1.8) * 0.5)
		if m > _mult:
			_mult = m
			if fmod(m, 1.0) == 0.0:
				g.big("x%d" % int(m), 0.8, Color(1.0, 0.55, 0.2))
		_wear += delta * (0.012 + 0.016 * clampf(_angle / 45.0, 0.0, 1.0) * clampf(kmh / 50.0, 0.3, 1.4))
		_word -= delta
		if _word < 0.0:
			_word = randf_range(0.9, 1.7)
			Kit.pop(main, WORDS[randi() % WORDS.size()], car.global_position + car.global_basis.z * -2.5 + Vector3(randf_range(-1, 1), 1.6, 0), randf_range(0.55, 0.95), [Color(1, 0.85, 0.2), Color(1, 0.5, 0.2), Color(0.6, 0.85, 1.0)][randi() % 3])
	else:
		_gap += delta
		if _gap > 0.9 and _run > 0.0:
			_bank()
	for p in _smoke:
		p.emitting = on
		(p.mesh.material as StandardMaterial3D).albedo_color = Color(0.97, 0.97, 0.96).lerp(Color(1.0, 0.62, 0.80), clampf((_mult - 1.5) / 3.0, 0.0, 1.0))
	g.score("%d bodů%s" % [_total, "     +%d  x%.1f" % [int(_run), _mult] if _run > 1.0 else ""])
	g.bar(1.0 - _wear, Color(0.45, 0.85, 0.45) if _wear < 0.55 else (Color(1.0, 0.75, 0.2) if _wear < 0.85 else Color(1.0, 0.3, 0.25)))
	g.list("GUMY %d %%\núhel %d°" % [int(maxf(0.0, 1.0 - _wear) * 100.0), int(_angle)])
	# the pad ends here
	var c: Vector3 = car.global_position
	if c.x < _box[0] - 6.0 or c.x > _box[2] + 6.0 or c.z < _box[1] - 6.0 or c.z > _box[3] + 14.0:
		_grip()
		_place(Vector3(_box[2] - 12.0, 0, _box[3] - 14.0), PI)
	if _wear >= 1.0:
		_bank()
		Kit.pop(main, "PRÁÁÁSK!", c + Vector3.UP * 2.0, 1.6, Color(1.0, 0.4, 0.2), 1.6)
		Sfx.play_at(main, c, "crash", 6.0, 1.6)
		_end()


func _end() -> void:
	_over = true
	if _run > 0.0:
		_total += int(_run * _mult)
	var was := _open()
	var rec: bool = g.record("drift", _total)
	var note := "%d bodů%s" % [_total, "  –  nový rekord!" if rec and _total > 0 else ""]
	if _open() > was:
		note += "   Odemčeno auto: " + CARS[_open() - 1][1]
	g.finish("GUMY JSOU V HÁJI!" if _wear >= 1.0 else "KONEC DRIFTU", mini(600, 30 + _total / 25), note)


func stop() -> void:
	for p in _smoke:
		p.queue_free()
	_smoke.clear()
	for w: Node in _walls:
		w.queue_free()
	_walls.clear()
	if car and is_instance_valid(car):
		if main.current_car == car:
			main.force_exit()
		main.cars.erase(car)
		car.queue_free()
	car = null
	pl().global_position = g.spots[id] + Vector3(1.6, 0.4, -1.5)
	pl().velocity = Vector3.ZERO
