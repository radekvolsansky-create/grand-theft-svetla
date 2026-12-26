extends Node
## Friends who are close to each other see the same cars in the streets: the one with the lowest number drives them,
## the others only move their own cars (made in the same order everywhere) after his. Whoever is alone drives his own.

const Wire := preload("res://scripts/net/wire.gd")
const Driver := preload("res://scripts/ai_driver.gd")
const NEAR := 220.0
const FAR := 300.0                     # once together, stay together a little longer
const DELAY := 380.0                   # ms in the past, packets come five times a second
const SLOW := 1300.0                   # on a bad line we look farther back instead of jumping

var main
var party
var lead = null                        # Peer whose cars we show
var _t := 0.0
var _delay := DELAY
var _n := 0
var on := true                         # settings


func _physics_process(delta: float) -> void:
	if main == null or not main.toon or main.traffic.is_empty():
		return
	_t -= delta
	if _t <= 0.0:
		_t = 0.2
		_choose()
	if lead:
		_show(delta)


func _dist(q) -> float:
	return q.now.pos.distance_to(party.mine.pos) if q.has and q.now.map == party.mine.map and q.now.mode != Wire.HIDDEN else INF


func _choose() -> void:
	var now := Time.get_ticks_msec()
	var best = null
	var follower := false
	if on and party.active() and not main.quiet and party.mine.mode != Wire.HIDDEN:
		for q in party.peers:
			var d := _dist(q)
			if q.pid < party._pid:
				if d < (FAR if q == lead else NEAR) and now - q.cars_at < (7000 if q == lead else 2500) and q.cars.size() > 1 and (best == null or q.pid < best.pid):
					best = q
			elif d < FAR + 30.0:
				follower = true
	if best != lead:
		if best == null:
			_release()
		lead = best
	if lead == null and follower:
		var out := []
		for i in mini(main.traffic.size(), 30):
			var c = main.traffic[i]
			if is_instance_valid(c) and c.ai and c.is_inside_tree() and not c.is_in_group("mission"):
				out.append([i, c.global_position, c.global_basis.orthonormalized().get_euler(), c.forward_speed(), c.blink])
		party.send_cars(party.mine.pos, out)


func _mine(c) -> bool:
	return not is_instance_valid(c) or c.ai == null or c.is_in_group("mission") or c.ai.mode == "chase"


func _show(delta: float) -> void:
	var s: Array = lead.cars               # [time, {index: [position, rotation, speed, blinker]}]
	if s.size() < 2:                       # the released game crashes on what is not there
		return
	_delay = move_toward(_delay, clampf(lead.cars_late + 240.0, DELAY, SLOW), delta * 160.0)
	_n += 1
	var eye: Vector3 = main.rig.global_position
	var at: float = Time.get_ticks_msec() - lead.off - _delay
	var a: Array = s[0]
	var b: Array = s[1]
	for k in range(s.size() - 1, 0, -1):
		if at >= s[k - 1][0] or k == 1:
			a = s[k - 1]
			b = s[k]
			break
	var f := clampf((at - a[0]) / maxf(1.0, b[0] - a[0]), 0.0, 2.0)          # a late packet: go on for a moment
	for i in main.traffic.size():
		var c = main.traffic[i]
		if _mine(c):
			if is_instance_valid(c) and c.has_meta("remote"):
				_free(c)
			continue
		if not c.has_meta("remote"):
			c.set_meta("remote", true)
			c.ai._on_rails = false
			c.ai.set_physics_process(false)
			c.set_physics_process(false)
			c.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC       # only put from place to place: it can stop us, never throw us
			c.freeze = true
		if not b[1].has(i):
			if c.visible:
				c.visible = false
				c.global_position.y -= 300.0
				c._engine.volume_db = -80.0
				c._skid.volume_db = -80.0
			continue
		var y: Array = b[1][i]
		var x: Array = a[1].get(i, y)
		if x[0].distance_squared_to(y[0]) > 900.0:
			x = y
		var g := minf(f, 1.0)
		var r := Vector3(lerp_angle(x[1].x, y[1].x, g), lerp_angle(x[1].y, y[1].y, g), lerp_angle(x[1].z, y[1].z, g))
		var jump: bool = not c.visible or c.global_position.distance_squared_to(y[0]) > 900.0
		var to: Vector3 = x[0].lerp(y[0], f)
		if (_n + i) % 8 == 0 and eye.distance_squared_to(to) < 10000.0:      # he may see it only from afar, where it does not keep to the ground
			var gy: float = Driver.road_y(c, to)
			c.set_meta("lift", gy - to.y if gy != INF and absf(gy - to.y) > 0.2 else 0.0)
		var lift := lerpf(float(c.get_meta("lifted", 0.0)), float(c.get_meta("lift", 0.0)), 1.0 if jump else 1.0 - exp(-9.0 * delta))
		c.set_meta("lifted", lift)
		c.global_transform = Transform3D(Basis.from_euler(r), to + Vector3.UP * lift)
		if jump:
			c.visible = true
			c.reset_physics_interpolation()
		c.set_meta("net_v", c.global_basis.z * y[2])
		c.blink = y[3]
		c._signals(delta)
		c._engine.volume_db = -9.0
		c._engine.pitch_scale = 0.6 + minf(1.2, absf(y[2]) * 0.05)
		c._skid.volume_db = -80.0
		for w in c._wheels:
			if w.get_child_count() > 0:
				w.get_child(w.get_child_count() - 1).rotate_object_local(Vector3.RIGHT, wrapf(y[2] * delta / maxf(0.2, w.wheel_radius), -PI, PI))


## Our own driver takes the car over again
func _free(c) -> void:
	c.remove_meta("remote")
	c.remove_meta("net_v")
	c.freeze = false
	c.set_physics_process(true)
	if c.ai:
		c.ai.set_physics_process(true)
		if not c.visible:
			c.visible = true
			c.global_position.y += 300.0
			c.ai.relocate_near(party.mine.pos, 90.0, 280.0, main.cars)
		else:
			c.ai.resnap()


func _release() -> void:
	for c in main.traffic:
		if is_instance_valid(c) and c.has_meta("remote"):
			_free(c)


## Somebody gets into one of them: here it becomes a real car, the leader sends his to another street
func took(c) -> void:
	if c.has_meta("remote"):
		party.send_take(main.traffic.find(c), lead.pid if lead else 0)
		c.remove_meta("remote")
		c.remove_meta("net_v")
		c.freeze = false
		c.set_physics_process(true)


func taken(i: int) -> void:
	if i < main.traffic.size():
		var c = main.traffic[i]
		if is_instance_valid(c) and c.ai and not c.has_meta("remote"):
			c.ai.relocate_near(c.global_position, 110.0, 280.0, main.cars)
