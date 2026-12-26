extends Node3D
## Orbiting third-person camera. Follows a target; when driving it swings
## back behind the car a moment after you stop moving the mouse.

var target: Node3D
var yaw := 0.0
var pitch := -0.2
var distance := 4.0
var pivot_height := 1.5
var mouse_sensitivity := 0.0025
var stick := 1.0             # settings: speed of the controller stick
var invert := 1.0            # -1 = up and down swapped

var follow := true            # settings: the camera turns by itself on foot too
var _turn := 0.0

var spring: SpringArm3D
var camera: Camera3D
var _last_mouse := -10.0
var first_person := false    # a wall right behind the player: look through his eyes instead
var _tight := 0.0
var _low := -1.2             # how far down the camera may look before it would be above the ceiling


func _ready() -> void:
	top_level = true
	spring = SpringArm3D.new()
	spring.spring_length = distance
	spring.margin = 0.3
	add_child(spring)
	camera = Camera3D.new()
	camera.fov = 70.0
	camera.near = 0.1
	camera.far = 900.0
	spring.add_child(camera)
	camera.current = true


func set_target(t: Node3D, dist: float, height: float) -> void:
	_eyes(false)
	target = t
	distance = dist
	pivot_height = height
	spring.clear_excluded_objects()
	if t is CollisionObject3D:
		spring.add_excluded_object((t as CollisionObject3D).get_rid())
	if t:
		global_position = t.global_position + Vector3.UP * pivot_height


func _unhandled_input(event: InputEvent) -> void:
	# On phones the touch controls turn the camera; touches also arrive as fake mouse moves.
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not OS.has_feature("mobile"):
		var mm := event as InputEventMouseMotion
		yaw -= mm.relative.x * mouse_sensitivity
		pitch = clampf(pitch - mm.relative.y * mouse_sensitivity * invert, -1.2, 0.45)
		_last_mouse = Time.get_ticks_msec() / 1000.0


## Turning with the right stick of a controller (gamepad.gd)
func look(v: Vector2) -> void:
	yaw -= v.x * stick
	pitch = clampf(pitch - v.y * stick * invert, -1.2, 0.45)
	_last_mouse = Time.get_ticks_msec() / 1000.0


func _process(delta: float) -> void:
	if target == null:
		return
	global_position = target.global_position + Vector3.UP * pivot_height
	var vel := Vector3.ZERO
	var f := Vector3.ZERO
	if target is VehicleBody3D:
		vel = (target as VehicleBody3D).linear_velocity
		f = target.global_transform.basis.z
	elif target.get("forward_minus_z"):        # Shift-simulated car faces -Z
		vel = (target as RigidBody3D).linear_velocity
		f = -target.global_transform.basis.z
	elif target.has_method("altitude"):           # aircraft fly towards -Z
		vel = (target as CharacterBody3D).velocity
		f = -target.global_transform.basis.z
	elif target.has_method("follow_dir"):         # go-karts
		vel = target.follow_dir() * 10.0
		f = target.follow_dir()
	if f != Vector3.ZERO:
		var idle := Time.get_ticks_msec() / 1000.0 - _last_mouse
		if idle > 1.2 and vel.length() > 1.5:
			var behind := atan2(-f.x, -f.z)
			yaw = lerp_angle(yaw, behind, 1.0 - exp(-3.0 * delta))
			pitch = lerpf(pitch, -0.18, 1.0 - exp(-2.0 * delta))
	elif follow and target is CharacterBody3D and target.get("model") != null:
		# on foot: turns gently after the direction of walking, so a child needs only one stick
		var v: Vector3 = (target as CharacterBody3D).velocity
		v.y = 0.0
		if Time.get_ticks_msec() / 1000.0 - _last_mouse > 1.0 and v.length() > 0.8:
			var d := wrapf(atan2(-v.x, -v.z) - yaw, -PI, PI)
			if absf(d) < 2.75:                         # straight towards the camera: leave it
				_turn = lerpf(_turn, clampf(d * 1.5, -1.5, 1.5), 1.0 - exp(-5.0 * delta))
			else:
				_turn = lerpf(_turn, 0.0, 1.0 - exp(-5.0 * delta))
			if not first_person:
				pitch = lerpf(pitch, -0.22, 1.0 - exp(-0.8 * delta))
		else:
			_turn = 0.0
		yaw += _turn * delta
	spring.spring_length = lerpf(spring.spring_length, distance, 1.0 - exp(-6.0 * delta))
	_ceiling(delta)
	rotation = Vector3(pitch, yaw, 0)
	_check_room(delta)


## Under a roof the camera stays below the ceiling: it cannot be turned higher than fits.
func _ceiling(delta: float) -> void:
	var want := -1.2
	if target is CharacterBody3D and target.get("model") != null and not target.has_method("altitude") and not first_person:
		var q := PhysicsRayQueryParameters3D.create(global_position, global_position + Vector3.UP * 5.0, 1)
		q.exclude = [(target as CollisionObject3D).get_rid()]
		var h := get_world_3d().direct_space_state.intersect_ray(q)
		if not h.is_empty():
			var room: float = h.position.y - global_position.y - 0.4
			want = -maxf(asin(clampf(room / maxf(distance, 0.5), 0.0, 0.93)), 0.26)
	_low = lerpf(_low, want, 1.0 - exp(-8.0 * delta))
	if _low > -1.19:
		pitch = maxf(pitch, _low)


## On foot with no room behind the player (houses, garages, narrow places) the view changes to the first person,
## and back when there is room again.
func _check_room(delta: float) -> void:
	if not target is CharacterBody3D or target.get("model") == null or target.has_method("altitude"):
		return
	var free := spring.get_hit_length()
	var want := free < (minf(2.3, distance * 0.6) if first_person else minf(1.5, distance * 0.42))
	_tight = _tight + delta if want != first_person else 0.0
	if _tight > (0.12 if want else 0.35):
		_eyes(want)
	if first_person:
		camera.position = Vector3(0, 0.08, -0.12)


func _eyes(on: bool) -> void:
	_tight = 0.0
	if on == first_person:
		return
	first_person = on
	if is_instance_valid(target) and target.get("model") != null:
		target.model.visible = not on
