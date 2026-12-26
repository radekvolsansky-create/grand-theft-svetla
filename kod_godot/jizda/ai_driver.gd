extends Node
## Drives a car (its parent) around the street grid: keeps to the right-hand lane,
## slows for turns, brakes for cars and people in front, honks when blocked.
## mode "patrol" = ordinary traffic / police patrol, "chase" = police pursuit of `target`.


var car   # car.gd
var roads
var rng := RandomNumberGenerator.new()
var mode := "patrol"
var target: Node3D
var cruise_kmh := 38.0

var _from := 0
var _to := 0
var _next := 0
var _wps: Array = []          # [position, slow]
var _route: Array = []
var _blocked := 0.0
var _stuck := 0.0
var _reverse := 0.0
var _replan := 0.0
var _honk_cd := 0.0
var _direct := false
var _rail: Node = null


func start(a: int, b: int) -> void:
	car = get_parent()
	_from = a
	_to = b
	_route.clear()
	_plan_edge()
	# Skip waypoints that are already behind us (e.g. when spawned mid-street)
	var pos: Vector3 = car.global_position
	var fwd: Vector3 = car.global_transform.basis.z
	while _wps.size() > 1 and (_wps[0][0] - pos).dot(fwd) < 2.0:
		_wps.pop_front()


## Drive along the shortest street route to the given graph node (used by missions).
func drive_to(node: int) -> void:
	_route = roads.route(_to, node)
	_plan_edge()


## Moves the car to a random street point between rmin and rmax metres from `center`,
## out of the camera's view. Used to keep traffic around the player.
func relocate_near(center: Vector3, rmin: float, rmax: float, avoid: Array) -> bool:
	var cam: Camera3D = car.get_viewport().get_camera_3d()
	var cands: Array = roads.edges_near(center, rmin, rmax)
	for i in 12:
		if cands.is_empty():
			return false
		var e: Vector2i = cands[rng.randi() % cands.size()]
		var L: float = roads.nodes[e.x].distance_to(roads.nodes[e.y])
		if L < 20.0:
			continue
		var xf: Transform3D = roads.point_on(e.x, e.y, rng.randf_range(8.0, L - 8.0), roads.lane(e.x, e.y))
		xf.origin.y += 0.6
		if cam:
			var to: Vector3 = xf.origin - cam.global_position
			if to.length() < 120.0 and to.normalized().dot(-cam.global_basis.z) > 0.3:
				continue
		var clash := false
		for o in avoid:
			if o != car and is_instance_valid(o) and o.global_position.distance_to(xf.origin) < 18.0:
				clash = true
				break
		if clash:
			continue
		car.global_transform = xf
		car.linear_velocity = xf.basis.z * cruise_kmh / 3.6 * 0.6
		car.angular_velocity = Vector3.ZERO
		start(e.x, e.y)
		return true
	return false


## End of the street at the map edge: drive out and come back in by another street.
func _leave_map() -> bool:
	var opts: Array = roads.portals.duplicate()
	opts.erase(_to)
	opts.shuffle()
	for n: int in opts:
		var m: int = roads.neighbors(n)[0]
		var xf: Transform3D = roads.point_on(n, m, 2.0, roads.lane(n, m))
		xf.origin.y += 0.6
		var clear := true
		for o in car.get_tree().get_nodes_in_group("cars"):
			if o != car and o.global_position.distance_to(xf.origin) < 11.0:
				clear = false
		if not clear:
			continue
		car.global_transform = xf
		car.linear_velocity = xf.basis.z * cruise_kmh / 3.6 * 0.7
		car.angular_velocity = Vector3.ZERO
		start(n, m)
		return true
	return false


## Re-attach to the street network from wherever the car is now.
func resnap() -> void:
	var p: Vector3 = car.global_position
	var n: int = roads.nearest(p)
	var fwd: Vector3 = car.global_transform.basis.z
	var best: int = roads.neighbors(n)[0]
	var bd := -2.0
	for m: int in roads.neighbors(n):
		var d: float = (roads.nodes[m] - roads.nodes[n]).normalized().dot(fwd)
		if d > bd:
			bd = d
			best = m
	start(n, best)


var _bad := 0.0

## Traffic that ends up in the river or on its roof quietly reappears somewhere out of sight.
func _check_respawn(delta: float) -> void:
	var up: float = car.global_transform.basis.y.y
	if car.global_position.y < -1.5 or up < 0.4:
		_bad += delta
	else:
		_bad = 0.0
	if _bad < 4.0 or mode == "chase":
		return
	var cam: Camera3D = car.get_viewport().get_camera_3d()
	for i in 30:
		var e: Vector2i = roads.random_edge(rng, 25.0)
		var xf: Transform3D = roads.point_on(e.x, e.y, 12.0, roads.lane(e.x, e.y))
		xf.origin.y += 0.6
		if cam and cam.global_position.distance_to(xf.origin) < 80.0:
			continue
		car.global_transform = xf
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO
		start(e.x, e.y)
		_bad = 0.0
		return


var _lost := 0.0
var _lost_t := 0.0

## Traffic belongs on the street: a car that got into a field, a garden, an enclosure or the sea is put back into its lane.
func _astray(delta: float) -> void:
	_lost_t += delta
	if _lost_t < 0.5:
		return
	if mode == "chase" or car.is_in_group("mission") or car.has_meta("remote"):
		_lost_t = 0.0
		return
	var p := Vector2(car.global_position.x, car.global_position.z)
	var off := INF
	for e: Array in [[_from, _to], [_to, _next]]:
		var a: Vector3 = roads.nodes[e[0]]
		var b: Vector3 = roads.nodes[e[1]]
		off = minf(off, Geometry2D.get_closest_point_to_segment(p, Vector2(a.x, a.z), Vector2(b.x, b.z)).distance_to(p))
	_lost = _lost + _lost_t if off > 9.0 else 0.0
	_lost_t = 0.0
	if _lost < 1.5:
		return
	var cam: Camera3D = car.get_viewport().get_camera_3d()
	var seen: bool = cam != null and cam.global_position.distance_to(car.global_position) < 60.0 and cam.is_position_in_frustum(car.global_position)
	if seen and _lost < 5.0:                       # it may still find the way back by itself
		return
	var l: float = roads.nodes[_from].distance_to(roads.nodes[_to])
	for k in 8:
		var at := l * (0.5 if k == 0 else rng.randf())
		var xf: Transform3D = roads.point_on(_from, _to, at, roads.lane(_from, _to))
		var clear := true
		for o in all:
			if is_instance_valid(o) and o != car and o.global_position.distance_to(xf.origin) < 9.0:
				clear = false
		if not clear:
			continue
		xf.origin.y += 0.6
		car.global_transform = xf
		car.linear_velocity = Vector3.ZERO
		car.angular_velocity = Vector3.ZERO
		_lost = 0.0
		start(_from, _to)
		return


func _right(d: Vector3) -> Vector3:
	return Vector3(-d.z, 0, d.x)


func _plan_edge() -> void:
	var chase := mode == "chase"
	var lane1: float = 0.0 if chase else roads.lane(_from, _to)
	var a: Vector3 = roads.nodes[_from]
	var b: Vector3 = roads.nodes[_to]
	var d1 := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	var l := a.distance_to(b)
	_wps = []
	if l > 24.0:
		_wps.append([a + d1 * 9.0 + _right(d1) * lane1, false])
		_wps.append([a + d1 * (l - 10.0) + _right(d1) * lane1, false])
	elif l > 9.0:
		_wps.append([a + d1 * (l * 0.5) + _right(d1) * lane1, false])
	_next = _choose_next()
	var c: Vector3 = roads.nodes[_next]
	var d2 := Vector3(c.x - b.x, 0, c.z - b.z).normalized()
	var lane2: float = 0.0 if chase else roads.lane(_to, _next)
	var l2 := b.distance_to(c)
	var turning := d1.dot(d2) < 0.7
	if turning:
		_wps.append([b - d1 * minf(5.0, l * 0.3) + _right(d1) * lane1, true])
		_wps.append([b + (d2 - d1) * 1.5 + (_right(d1) * lane1 + _right(d2) * lane2) * 0.5, true])
		_wps.append([b + d2 * minf(5.0, l2 * 0.3) + _right(d2) * lane2, true])
	else:
		_wps.append([b + (_right(d1) * lane1 + _right(d2) * lane2) * 0.5, false])


func _choose_next() -> int:
	var ns: Array = roads.neighbors(_to)
	while not _route.is_empty():
		var r: int = _route.pop_front()
		if r in ns:
			return r
		_route.clear()
	var options := []
	for n: int in ns:
		if n != _from:
			options.append(n)
	if options.is_empty():
		return _from
	return options[rng.randi() % options.size()]


func _follow(pos: Vector3) -> Array:
	while not _wps.is_empty() and Vector2(pos.x - _wps[0][0].x, pos.z - _wps[0][0].z).length() < 4.5:
		_wps.pop_front()
	if _wps.is_empty():
		if mode == "patrol" and _to in roads.portals and _leave_map():
			return [_wps[0][0], false]
		_from = _to
		_to = _next
		_plan_edge()
	var wp: Vector3 = _wps[0][0]
	var slow: bool = _wps[0][1]
	# Blend towards the following waypoint when close, so the car flows round corners
	if _wps.size() > 1:
		var dwp := Vector2(pos.x - wp.x, pos.z - wp.z).length()
		if dwp < 9.0:
			wp = wp.lerp(_wps[1][0], (1.0 - dwp / 9.0) * 0.6)
	# Look ahead: slow down before a turn
	for w: Array in _wps:
		if w[1] and pos.distance_to(w[0]) < 22.0:
			slow = true
	return [wp, slow]


func _can_see(p: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(car.global_position + Vector3.UP, p + Vector3.UP)
	q.exclude = [car.get_rid()]
	var hit: Dictionary = car.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or hit.collider == target


## A parked car standing next to the lane is no obstacle, even when the nose points at it in a bend.
func _beside_lane(col, at: Vector3, pos: Vector3, aim: Vector3) -> bool:
	if not col is VehicleBody3D or col.get("driven") or col.get("ai") != null:
		return false
	var d := Vector2(aim.x - pos.x, aim.z - pos.z)
	if d.length() < 1.0:
		return false
	d = d.normalized()
	return absf((at.x - pos.x) * d.y - (at.z - pos.z) * d.x) > 1.35


const RAILS := 80.0                      # farther from the camera than this nobody sees springs and wheels
static var all: Array = []               # the traffic, to keep distances
var _on_rails := false
var _look_t := 0
var _blocked_now := false
var _hit: Dictionary = {}


func _far() -> bool:
	var cam: Camera3D = car.get_viewport().get_camera_3d()
	if cam == null or mode == "chase" or car.is_in_group("mission"):
		return false
	var d := cam.global_position.distance_squared_to(car.global_position)
	return d > (RAILS - 12.0) * (RAILS - 12.0) if _on_rails else d > RAILS * RAILS


func off_rails() -> void:
	if not _on_rails:
		return
	_on_rails = false
	if car.has_meta("remote"):
		return
	car.freeze = false
	car.set_physics_process(true)
	car.global_position.y += 0.12
	car.linear_velocity = car.global_basis.z * _speed
	car.angular_velocity = Vector3.ZERO


var _speed := 0.0
var _gy := INF                           # the road under a car on rails


## Height of the road under a place, INF = nothing there
static func road_y(c, p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 3.0, p + Vector3.DOWN * 9.0, 1)
	for i in 3:
		var h: Dictionary = c.get_world_3d().direct_space_state.intersect_ray(q)
		if h.is_empty():
			return INF
		if h.collider is StaticBody3D and h.normal.y > 0.6:
			return h.position.y
		q.exclude = q.exclude + [h.rid]
	return INF


## Far from the camera the car only slides along its lane: no wheels, no rays, no collisions
func _slide(delta: float) -> void:
	if not _on_rails:
		_on_rails = true
		_gy = INF
		_speed = clampf(car.forward_speed(), 0.0, 14.0)
		car.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
		car.freeze = true
		car.set_physics_process(false)
	var pos: Vector3 = car.global_position
	var f := _follow(pos)
	var to: Vector3 = f[0] - pos
	var flat := Vector3(to.x, 0, to.z)
	var want := 4.0 if f[1] else cruise_kmh / 3.6
	var fwd: Vector3 = car.global_basis.z
	_look_t -= 1
	if _look_t % 6 == 0:                    # friends may stand right next to it: it must not fly or sink between two points of the map
		_gy = road_y(car, pos)
	if _look_t <= 0:
		_look_t = 12
		_blocked_now = false
		for o in all:
			if is_instance_valid(o) and o != car and o.ai != null:
				var r: Vector3 = o.global_position - pos
				if r.length_squared() < 150.0 and r.normalized().dot(fwd) > 0.75 and o.global_basis.z.dot(fwd) > -0.2:
					_blocked_now = true
		if _rail == null:
			_rail = car.get_tree().get_first_node_in_group("railway")
		if _rail and _rail.must_stop(pos, fwd):
			_blocked_now = true
	_speed = move_toward(_speed, 0.0 if _blocked_now else want, delta * 6.0)
	var l := flat.length()
	if l > 0.1:
		var dir := (fwd * Vector3(1, 0, 1)).normalized().slerp(flat / l, 1.0 - exp(-3.5 * delta)).normalized() if fwd.dot(flat) > -0.98 * l else flat / l
		var y := pos.y + to.y * minf(1.0, _speed * delta / maxf(l, 0.5))
		if _gy != INF:
			y = lerpf(pos.y, _gy, 1.0 - exp(-7.0 * delta))
		var up := Vector3(0, to.y / maxf(l, 1.0), 0)
		car.global_transform = Transform3D(Basis.looking_at(-(dir + up * 0.8).normalized(), Vector3.UP), Vector3(pos.x, 0, pos.z) + dir * _speed * delta + Vector3.UP * y)


func _physics_process(delta: float) -> void:
	if car == null or car.driven or car.ai != self:
		return
	_astray(delta)
	if _far():
		_slide(delta)
		return
	off_rails()
	_check_respawn(delta)
	var pos: Vector3 = car.global_position
	var basis: Basis = car.global_transform.basis
	var fwd := basis.z
	var fwd_kmh: float = car.forward_speed() * 3.6
	var aim: Vector3
	var want := cruise_kmh
	_honk_cd -= delta

	if mode == "chase" and is_instance_valid(target):
		var tp := target.global_position
		var dist := pos.distance_to(tp)
		_replan -= delta
		if dist < 45.0 and _can_see(tp):
			var tv := Vector3.ZERO
			if target is RigidBody3D:
				tv = (target as RigidBody3D).linear_velocity
			aim = tp + tv * 0.5
			want = 140.0 if dist > 12.0 else maxf(10.0, tv.length() * 3.6 + 10.0)
			_direct = true
		else:
			if _direct:
				_direct = false
				resnap()
			if _replan <= 0.0:
				_replan = 2.0
				_route = roads.route(_to, roads.nearest(tp))
			var f := _follow(pos)
			aim = f[0]
			want = 32.0 if f[1] else 95.0
	else:
		var f := _follow(pos)
		aim = f[0]
		if f[1]:
			want = 13.0
		elif roads.slow_r > 0.0 and Vector2(pos.x - roads.slow_c.x, pos.z - roads.slow_c.y).length() < roads.slow_r:
			want = minf(want, 24.0)

	# Obstacles ahead (cars, people) - the chase target is fair game for ramming
	var look := 3.0 + absf(fwd_kmh) / 3.6 * 0.9
	var from := pos + fwd * 2.5 + Vector3.UP * 0.8
	var q := PhysicsRayQueryParameters3D.create(from, from + fwd * look, 1 | 4 | 64)
	q.exclude = [car.get_rid()]
	_look_t += 1
	if _look_t % 3 == 0 or _hit.has("collider") and not is_instance_valid(_hit.collider):          # twenty times a second is enough
		_hit = car.get_world_3d().direct_space_state.intersect_ray(q)
	var hit := _hit
	var blocked := false
	if not hit.is_empty():
		var col: Object = hit.collider
		if (col is VehicleBody3D or col is CharacterBody3D) and not (mode == "chase" and col == target) and not _beside_lane(col, hit.position, pos, aim):
			blocked = true
			if _blocked > 2.5 and _honk_cd <= 0.0 and col.is_in_group("player_owned"):
				car.honk(0.7)
				_honk_cd = 5.0
	_blocked = _blocked + delta if blocked else 0.0
	# Two cars nose to nose would wait for each other for ever: one backs off and swings out
	if _blocked > 7.0 and hit.collider is VehicleBody3D and not hit.collider.is_in_group("player_owned") and hit.collider.global_basis.z.dot(fwd) < 0.35:
		_blocked = 0.0
		_reverse = 1.4 + rng.randf() * 1.6
	# Closed level crossing: wait at the white line
	if mode != "chase":
		if _rail == null:
			_rail = car.get_tree().get_first_node_in_group("railway")
		if _rail and _rail.must_stop(pos, fwd):
			blocked = true

	# Steering towards the aim point
	var local := basis.inverse() * (aim - pos)
	var angle := atan2(local.x, local.z)
	var steer := clampf(angle * 2.2, -1.0, 1.0)

	var throttle := clampf((want - fwd_kmh) / 8.0, -1.0, 1.0)
	if blocked:
		throttle = -1.0 if fwd_kmh > 1.0 else 0.0

	# Unstick: reverse a little if we haven't moved for a while
	if not blocked and absf(fwd_kmh) < 2.0 and throttle > 0.3:
		_stuck += delta
	else:
		_stuck = 0.0
	if _stuck > 3.0:
		_reverse = 1.6
		_stuck = 0.0
	if _reverse > 0.0:
		_reverse -= delta
		throttle = -1.0
		steer = -steer

	car.ai_throttle = throttle
	car.ai_steer = steer
