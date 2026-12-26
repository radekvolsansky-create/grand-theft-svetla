extends VehicleBody3D
## Drivable car. The front points along +Z (Godot's vehicle convention).
## Styles: "sedan" (1940s saloon), "police" (SNB saloon), "truck" (delivery van)
## and "e46" (BMW 330Ci Cabrio).
## Controlled by the player (driven), by an AI driver (traffic / police), or parked.

signal crashed(car, impact_kmh)

const Cartoon := preload("res://scripts/cartoon.gd")
const FAR_FROM := 42.0          # farther than this a car of the streets is one simple piece
const MeshBuilder = preload("res://scripts/mesh_builder.gd")
const VintageModel = preload("res://scripts/vintage_model.gd")
const E46Model = preload("res://scripts/e46_model.gd")
const Sfx = preload("res://scripts/sfx.gd")
const VehicleModels = preload("res://scripts/vehicle_models.gd")

const CHROME := Color(0.78, 0.78, 0.75)
const GLASS := Color(0.08, 0.10, 0.13)
const DARK := Color(0.09, 0.09, 0.09)
const LIGHT := Color(0.96, 0.92, 0.72)
const TAIL := Color(0.70, 0.08, 0.05)

var car_name := "Vltava 1100"
var style := "sedan"
var model := ""                  # key in VehicleModels.MODELS, "" = hand-built body
var _body_box := AABB()          # model body bounds in car space
var paint := Color(0.06, 0.06, 0.07)
var driven := false
var ai: Node = null              # AI driver (ai_driver.gd) when the car is traffic or police
var ai_throttle := 0.0
var ai_steer := 0.0
var siren_on := false

var max_engine := 3200.0      # per rear wheel, newtons
var top_speed_kmh := 105.0
var reverse_kmh := 22.0
var max_brake := 32.0
var rear_grip := 1.7
var front_grip := 1.9
var steer_low := 0.55
var steer_high := 0.1
var steer_fade_kmh := 70.0
var roll_stiffness := 30.0
var roll_damping := 7.0

# Automatic gearbox for the engine sound: top speed of each gear, rev limits
var gears: Array[float] = [32.0, 62.0, 105.0]
var idle_rpm := 650.0
var red_rpm := 4200.0
var sample_rpm := 1500.0
var gear := 1
var rpm := 650.0

var _rear_wheels: Array[VehicleWheel3D] = []
var _wheels: Array[VehicleWheel3D] = []
var _steer := 0.0
var _engine: AudioStreamPlayer3D
var _skid: AudioStreamPlayer3D
var _horn: AudioStreamPlayer3D
var _siren: AudioStreamPlayer3D
var _siren_lamp: MeshInstance3D
var _prev_vel := Vector3.ZERO
var _crash_cd := 0.0
var _slip_smooth := 0.0
var _horn_time := 0.0
static var limiter := false      # speed limiter: the car does not go faster than the law allows (stays on in every car)
static var free_run := false     # switched off for the moment by a mini-game
static var roads = null
var legal := 50.0
var dry := false                 # no petrol left (car_care.gd)
var _legal_t := 0.0
var bite := 9.0                  # how hard the arcade brakes bite (tuning.gd)
var nitro := 0                   # size of the bottle
var nitro_on := false
var off_road := false              # coarse tyres (tuning.gd)
var tank := 1.0
var slide_help := true            # a slide the driver can hold (_drift); the drift game has its own
var sliding := false
var _angle := 0.0                 # of the slide, for the sound
var _calm_t := 0.0
var _by_hand := false
var _keep := 1.0
var _smoke: Array = []
var horn_loop := false
var _nitro_wait := 0.0
var blink := 0                   # turn signals: -1 left, 1 right, 2 hazard
var blink_lit := false
var _blink_t := 0.0
var _blink_turned := false
var _lamps := {}                 # side -> Node3D with two lamps


func configure(p_name: String, p_style: String, p_paint: Color, p_model := "") -> void:
	car_name = p_name
	style = p_style
	paint = p_paint
	model = p_model if p_model in ["", "lorry", "mixer"] or VehicleModels.MODELS.has(p_model) else "sedan"      # a model of an older version


## The owner's cars. force in N, brake as max_brake, rpm = idle and red line.
const OWN := {
	"brouk_1300": {"mass": 860.0, "force": 2300.0, "top": 122.0, "brake": 30.0, "grip": [1.9, 1.85], "steer": 0.08, "gears": [32.0, 62.0, 95.0, 125.0], "rpm": [800.0, 4600.0], "sound": "engine_brouk"},
	"shelby": {"mass": 1780.0, "force": 9800.0, "top": 265.0, "brake": 72.0, "grip": [2.35, 2.1], "steer": 0.045, "gears": [72.0, 112.0, 158.0, 208.0, 270.0], "rpm": [750.0, 6300.0], "sound": "engine_v8"},
	"touran": {"mass": 1550.0, "force": 4700.0, "top": 185.0, "brake": 62.0, "grip": [2.25, 2.2], "steer": 0.05, "gears": [38.0, 68.0, 102.0, 140.0, 190.0], "rpm": [800.0, 5000.0], "sound": "engine_e46"},
	"superb": {"mass": 1650.0, "force": 6900.0, "top": 250.0, "brake": 70.0, "grip": [2.45, 2.4], "steer": 0.045, "gears": [45.0, 80.0, 115.0, 155.0, 200.0, 255.0], "rpm": [750.0, 6500.0], "sound": "engine_e46"},
	"torino": {"mass": 1650.0, "force": 6400.0, "top": 195.0, "brake": 42.0, "grip": [2.0, 1.85], "steer": 0.06, "gears": [80.0, 135.0, 200.0], "rpm": [650.0, 5400.0], "sound": "engine_v8"},
}


func _ready() -> void:
	add_to_group("cars")
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.03
	angular_damp = 0.5
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	var engine_sound := "engine_old"
	if style == "e46":
		mass = 1600.0
		max_engine = 4400.0
		top_speed_kmh = 240.0
		reverse_kmh = 30.0
		max_brake = 65.0
		front_grip = 2.3
		rear_grip = 2.15
		steer_low = 0.5
		steer_high = 0.045
		steer_fade_kmh = 150.0
		center_of_mass = Vector3(0, 0.12, 0.0)
		gears = [55.0, 95.0, 140.0, 190.0, 245.0]
		idle_rpm = 750.0
		red_rpm = 6500.0
		engine_sound = "engine_e46"
		_build_e46()
	elif style == "truck":
		mass = 2100.0
		max_engine = 5200.0
		top_speed_kmh = 72.0
		max_brake = 55.0
		center_of_mass = Vector3(0, 0.32, 0.3)
		gears = [22.0, 44.0, 75.0]
		idle_rpm = 500.0
		red_rpm = 3200.0
		sample_rpm = 1200.0
		engine_sound = "engine_truck"
		if model in ["lorry", "mixer"]:
			mass = 3400.0
			max_engine = 9000.0
			top_speed_kmh = 88.0
			max_brake = 95.0
			front_grip = 2.2
			rear_grip = 2.2
			steer_low = 0.62
			steer_high = 0.09
			roll_stiffness = 60.0
			roll_damping = 12.0
			center_of_mass = Vector3(0, 0.45, 0.2)
			gears = [18.0, 38.0, 62.0, 90.0]
			if model == "mixer":
				_build_mixer()
			else:
				_build_lorry()
		elif model != "":
			max_engine = 4200.0
			top_speed_kmh = 110.0
			gears = [35.0, 70.0, 110.0]
			_build_model()
		else:
			_build_truck()
	else:
		mass = 1150.0
		center_of_mass = Vector3(0, 0.25, 0.15)
		if style == "police":
			max_engine = 3800.0
			top_speed_kmh = 118.0
			gears = [35.0, 70.0, 120.0]
		if model != "" and style == "police":
			mass = 1300.0
			_build_model()
		elif model != "":
			mass = 1300.0
			max_engine = 4000.0 if model != "doge" else 5200.0
			top_speed_kmh = 150.0 if model != "doge" else 215.0
			max_brake = 48.0
			front_grip = 2.1
			rear_grip = 1.95
			steer_high = 0.07
			steer_fade_kmh = 110.0
			gears.assign([40.0, 75.0, 110.0, 150.0] if model != "doge" else [55.0, 95.0, 140.0, 180.0, 215.0])
			red_rpm = 5600.0
			if OWN.has(model):
				var o: Dictionary = OWN[model]
				mass = o["mass"]
				max_engine = o["force"]
				top_speed_kmh = o["top"]
				max_brake = o["brake"]
				front_grip = o["grip"][0]
				rear_grip = o["grip"][1]
				steer_high = o["steer"]
				steer_fade_kmh = 140.0
				gears.assign(o["gears"])
				idle_rpm = o["rpm"][0]
				red_rpm = o["rpm"][1]
				engine_sound = o["sound"]
			_build_model()
		else:
			_build_sedan()
		if style == "police":
			_build_police_extras()
	brake = max_brake * 0.5

	_engine = Sfx.player3d(self, engine_sound, true, -6.0, 7.0)
	_skid = Sfx.player3d(self, "skid", true, -80.0, 8.0)
	horn_loop = style == "e46"
	_horn = Sfx.player3d(self, "horn_e46" if style == "e46" else "horn_old", style == "e46", 0.0, 12.0)
	if style == "police":
		_siren = Sfx.player3d(self, "siren", true, 2.0, 18.0)


func speed_kmh() -> float:
	return linear_velocity.length() * 3.6


func forward_speed() -> float:
	return linear_velocity.dot(global_transform.basis.z)


func engine_running() -> bool:
	return driven or (ai != null)


func set_driven(on: bool) -> void:
	driven = on
	nitro_on = false
	_straight()
	_legal_t = 0.0
	_anchor = Vector3.INF
	_calm = 0
	if absi(blink) == 1:
		blink = 0
	if on:
		sleeping = false
		Sfx.play_at(get_parent(), global_position, "door", -4.0)


func honk(seconds := 0.6) -> void:
	_horn_time = seconds
	if not _horn.playing:
		_horn.play()


func set_siren(on: bool) -> void:
	if style != "police" or on == siren_on:
		return
	siren_on = on
	if on:
		_siren.play()
	else:
		_siren.stop()


var _stood := Transform3D()
var _stood_t := -1.0


## The same net as for the player: a car that falls through the ground comes back to where it last stood on its wheels.
func _net(delta: float) -> void:
	var on := 0
	for w in _wheels:
		if w.is_in_contact():
			on += 1
	if on >= 3 and global_basis.y.y > 0.8:
		if _stood_t < 0.0 or _stood_t > 0.4:
			_stood = global_transform
			_stood_t = 0.0
		_stood_t += delta
		return
	if on > 0 or _stood_t < 0.0 or linear_velocity.y > -6.0:
		return
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.5, global_position + Vector3.DOWN * 120.0, 1)
	q.exclude = [get_rid()]
	if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
		global_transform = _stood.translated(Vector3.UP * 0.6)
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO


## A wheel whose turning went to "not a number" stays invisible for good: it gets a new hub, the picture moves over.
func _heal() -> void:
	for i in _wheels.size():
		var w := _wheels[i]
		if w.transform.is_finite() or not global_transform.is_finite():
			continue
		var n := VehicleWheel3D.new()
		for k in ["use_as_steering", "use_as_traction", "wheel_radius", "wheel_rest_length", "suspension_travel", "suspension_stiffness", "suspension_max_force", "damping_compression", "damping_relaxation", "wheel_friction_slip", "wheel_roll_influence"]:
			n.set(k, w.get(k))
		n.position = _hubs[i]
		for c in w.get_children():
			w.remove_child(c)
			n.add_child(c)
		add_child(n)
		_wheels[i] = n
		if w in _rear_wheels:
			_rear_wheels[_rear_wheels.find(w)] = n
		w.queue_free()


var _hubs: Array = []
var _heal_t := 0


func _physics_process(delta: float) -> void:
	_heal_t += 1
	if _heal_t % 30 == 0:
		_heal()
	if driven:
		_net(delta)
	_stabilise()
	_detect_crash(delta)
	_signals(delta)

	var throttle := 0.0
	var steer_input := 0.0
	var hand := false
	if driven:
		if style == "e46" and Input.is_action_just_pressed("roof"):
			var top := get_node_or_null("SoftTop")
			if top:
				top.visible = not top.visible
		throttle = Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
		steer_input = Input.get_axis("move_right", "move_left")
		hand = Input.is_action_pressed("handbrake")
		throttle = _limit(throttle, delta)
		if Input.is_action_pressed("horn"):
			_horn_time = 0.1
			if not _horn.playing:
				_horn.play()
	elif ai != null:
		throttle = ai_throttle
		steer_input = ai_steer
	else:
		engine_force = 0.0
		steering = move_toward(steering, 0.0, delta)
		_stay()
		brake = max_brake * 0.5
		_update_audio(delta, 0.0)
		return

	var fwd := forward_speed()
	var kmh := absf(fwd) * 3.6

	# Steering: quick at low speed, gentler at high speed
	var fade := steer_fade_kmh if (driven or ai == null) else steer_fade_kmh * 1.6
	var steer_max := lerpf(steer_low, steer_high, clampf(kmh / fade, 0.0, 1.0))
	var steer_rate := 2.4 if steer_input != 0.0 else 3.5
	if ai != null and not driven:
		steer_rate = 3.0
	_steer = move_toward(_steer, steer_input * steer_max, delta * steer_rate)
	steering = _steer

	if nitro > 0 and driven:
		if Input.is_action_pressed("sprint") and throttle >= 0.0 and tank > 0.0 and _nitro_wait <= 0.0:
			throttle = 1.0                                  # one finger is enough on a phone
	var e := 0.0
	var b := 0.0
	if throttle > 0.0:
		if fwd < -0.8:
			b = max_brake * throttle
			_bite(throttle, fwd)
		else:
			var r := clampf(fwd * 3.6 / top_speed_kmh, 0.0, 1.0)
			e = max_engine * throttle * (1.0 - r * r)
	elif throttle < 0.0:
		if fwd > 0.8:
			b = max_brake * sqrt(-throttle)              # half a trigger brakes well too
			_bite(-throttle, fwd)
		else:
			e = max_engine * throttle * 0.7 * clampf(1.0 - (-fwd * 3.6) / reverse_kmh, 0.0, 1.0)
	else:
		b = 1.2  # engine braking
	if nitro > 0 and driven:
		var go: bool = Input.is_action_pressed("sprint") and throttle > 0.0 and tank > 0.0 and _nitro_wait <= 0.0 and fwd > -1.0 and not dry
		if go and not nitro_on:
			Sfx.play_at(self, global_position, "nitro", -2.0, 1.0)
		nitro_on = go
		if go:
			tank -= delta / (2.6 if nitro == 1 else 4.5)
			if tank <= 0.0:
				_nitro_wait = 2.0
			if fwd * 3.6 < top_speed_kmh * 1.25:
				apply_central_force(global_basis.z * mass * (7.0 if nitro == 1 else 10.0))
		else:
			_nitro_wait -= delta
			tank = minf(1.0, tank + delta / 9.0)
	elif nitro_on:
		nitro_on = false
	engine_force = 0.0 if hand and slide_help else e       # the handbrake is stronger than the gas
	brake = b

	if driven and slide_help and style != "truck" and _drift(delta, steer_input, throttle, hand):
		_update_audio(delta, absf(throttle))
		return
	# Handbrake locks the rear wheels and lets the back slide out
	for w in _rear_wheels:
		if hand:
			w.brake = max_brake * 1.6
			w.wheel_friction_slip = rear_grip * 0.45
		else:
			w.wheel_friction_slip = rear_grip
	_update_audio(delta, absf(throttle))


## Too fast into a bend: instead of a spin nobody can stop the car goes over into a slide that obeys the wheel. Steering holds its
## angle (at most 30 degrees), letting go or steering against it straightens the car at once, gas and brakes keep working.
func _drift(delta: float, st: float, th: float, hand: bool) -> bool:
	var hv := Vector2(linear_velocity.x, linear_velocity.z)
	var v := hv.length()
	if hand and not sliding and absf(st) < 0.25 and v > 0.5:   # pulled on a straight road it simply stops the car
		var on2 := 0
		for w in _wheels:
			on2 += int(w.is_in_contact())
		if on2 >= 2:
			apply_central_force(Vector3(-hv.x, 0, -hv.y) / v * mass * 8.0 * clampf(v / 2.0, 0.0, 1.0))
	var on := 0
	for w in _wheels:
		on += int(w.is_in_contact())
	var fwd := forward_speed()
	if v < (4.0 if sliding else 6.5) or on < (1 if sliding else 2) or fwd < v * 0.3 or global_basis.y.y < 0.8 or _crash_cd > 0.35:
		_straight()
		return false
	var h := atan2(global_basis.z.x, global_basis.z.z)
	var d := atan2(hv.x, hv.y)
	var b := angle_difference(d, h)                     # the nose to the left of the way = +
	if not sliding:
		if not (absf(b) > 0.10 and b * angular_velocity.y > 0.0 and v > 11.5 or hand and absf(st) > 0.25):
			return false
		sliding = true
		_calm_t = 0.0
		_by_hand = hand
		_keep = 1.0
	for w in _wheels:
		w.wheel_friction_slip = 0.02
	# In town speeds, and a moment after the handbrake was let go, the tyres bite again by themselves
	_keep = 1.0 if hand or not _by_hand else maxf(0.0, _keep - delta / 0.7)
	var want := st * (0.62 if hand else 0.50 * _keep * smoothstep(9.5, 15.5, v))
	var turn := (20.0 if front_grip > 2.0 else 16.0) * clampf(b / 0.38, -1.15, 1.15) / maxf(v, 7.0)
	var dw := (turn + 4.2 * (want - b) - angular_velocity.y) * (1.0 - exp(-10.0 * delta))
	apply_torque_impulse(Vector3.UP * dw / maxf(get_inverse_inertia_tensor().y.y, 0.00001))
	var r := clampf(v * 3.6 / top_speed_kmh, 0.0, 1.0)
	d += turn * delta
	v += (maxf(th, 0.0) * (0.0 if hand else minf(max_engine * 2.0 / mass, 8.5)) * (1.0 - r * r) - 0.5 - 2.5 * absf(sin(b)) - (5.5 if hand else 0.0)) * delta
	apply_central_impulse((Vector3(sin(d) * v, 0, cos(d) * v) - Vector3(hv.x, 0, hv.y)) * mass)
	_angle = absf(b)
	_calm_t = _calm_t + delta if absf(b) < 0.10 and absf(want) < 0.30 else 0.0
	if _calm_t > 0.06 and not hand:
		_straight()
	_puff(_angle > 0.16)
	return true


func _straight() -> void:
	if not sliding:
		return
	sliding = false
	_angle = 0.0
	_puff(false)
	for w in _wheels:
		w.wheel_friction_slip = front_grip if w.use_as_steering else rear_grip


func _puff(on: bool) -> void:
	if on and _smoke.is_empty():
		var m := SphereMesh.new()
		m.radius = 0.42
		m.height = 0.75
		m.radial_segments = 8
		m.rings = 4
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(0.97, 0.97, 0.96)
		m.material = mat
		var cv := Curve.new()
		cv.add_point(Vector2(0, 0.25))
		cv.add_point(Vector2(0.35, 1.0))
		cv.add_point(Vector2(1, 0.0))
		for w in _rear_wheels:
			var p := CPUParticles3D.new()
			p.amount = 14
			p.lifetime = 0.9
			p.local_coords = false
			p.direction = Vector3(0, 1, -0.5)
			p.spread = 25.0
			p.initial_velocity_min = 0.6
			p.initial_velocity_max = 1.8
			p.gravity = Vector3(0, 0.8, 0)
			p.scale_amount_curve = cv
			p.mesh = m
			p.emitting = false
			p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(p)
			p.position = Vector3(w.position.x, 0.25, w.position.z)
			_smoke.append(p)
	for p in _smoke:
		if p.emitting != on:
			p.emitting = on


## Arcade brakes: tyres alone need the whole street to stop. Does not depend on how often the physics runs.
func _bite(how: float, fwd: float) -> void:
	if not driven:
		return
	var on := 0
	for w in _wheels:
		on += int(w.is_in_contact())
	if on >= 2:
		apply_central_force(-global_basis.z * signf(fwd) * mass * bite * sqrt(how) * clampf(absf(fwd) / 2.0, 0.0, 1.0))


## Parked cars must not creep down the slope of the street: they are held where they were left until something hits them.
var _anchor := Vector3.INF
var _calm := 0


func _stay() -> void:
	var v := linear_velocity.length()
	if v > 0.6 or global_basis.y.y < 0.7:
		_anchor = Vector3.INF
		_calm = 0
		return
	_calm += 1
	if _anchor == Vector3.INF:
		if _calm > 40:
			_anchor = global_position
		return
	if Vector2(global_position.x - _anchor.x, global_position.z - _anchor.z).length() > 0.02:
		global_position = Vector3(_anchor.x, global_position.y, _anchor.z)
		linear_velocity = Vector3(0, linear_velocity.y, 0)
		angular_velocity = Vector3.ZERO


## Speed limiter: gas works as usual, only the car will not go over the legal speed; coming from a faster road it slows down gently.
func _limit(throttle: float, delta: float) -> float:
	if Input.is_action_just_pressed("cruise"):
		limiter = not limiter
		Sfx.play_ui(self, "step1", -8.0)
	if dry and not free_run and forward_speed() * 3.6 > 30.0:      # an empty tank: it limps to the petrol station
		return minf(throttle, 0.0)
	if not limiter or free_run or nitro_on or nitro > 0 and Input.is_action_pressed("sprint") and tank > 0.0 and _nitro_wait <= 0.0:
		return throttle
	_legal_t -= delta
	if _legal_t <= 0.0 and roads:
		_legal_t = 0.3
		legal = roads.limit(global_position)
	var over := forward_speed() * 3.6 - legal
	if throttle < 0.0 or over < -12.0:
		return throttle
	if over > 1.5:
		return maxf(-over * 0.05, -0.4)
	return minf(throttle, clampf(0.12 - over * 0.09, 0.0, 1.0))


func _signals(delta: float) -> void:
	if driven:
		var was := blink
		if Input.is_action_just_pressed("blink_left"):
			blink = 0 if blink == -1 else -1
		if Input.is_action_just_pressed("blink_right"):
			blink = 0 if blink == 1 else 1
		if Input.is_action_just_pressed("hazard"):
			blink = 0 if blink == 2 else 2
		if blink != was:
			_blink_t = 0.0
			_blink_turned = false
		if absi(blink) == 1:             # goes off by itself after the turn (left = positive steering)
			if _steer * -blink > 0.16:
				_blink_turned = true
			elif _blink_turned and absf(_steer) < 0.04:
				blink = 0
	var lit := blink != 0 and fmod(_blink_t, 0.72) < 0.40
	_blink_t += delta
	if lit != blink_lit:
		blink_lit = lit
		if driven:
			Sfx.play_ui(self, "step0", -14.0)
	if blink == 0 and _lamps.is_empty():
		return
	if _lamps.is_empty():
		_make_lamps()
	_lamps[-1].visible = lit and blink != 1
	_lamps[1].visible = lit and blink != -1


## Orange lamps on the four corners of whatever body the car has (+X is the left side)
func _make_lamps() -> void:
	var b := _body_box
	if b.size.z < 1.0:
		for m in find_children("*", "MeshInstance3D", true, false):
			if m.mesh and m.is_visible_in_tree():
				var bb: AABB = global_transform.affine_inverse() * m.global_transform * m.get_aabb()
				b = bb if b.size.z < 0.01 else b.merge(bb)
	var orange := StandardMaterial3D.new()
	orange.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	orange.albedo_color = Color(1.0, 0.55, 0.05)
	var box := BoxMesh.new()
	box.size = Vector3(0.26, 0.13, 0.34)
	box.material = orange
	var y := clampf(b.position.y + b.size.y * 0.40, 0.55, 1.15)
	for s: int in [-1, 1]:
		var n := Node3D.new()
		add_child(n)
		_lamps[s] = n
		for z: float in [b.end.z - 0.22, b.position.z + 0.22]:
			var m := MeshInstance3D.new()
			m.mesh = box
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.add_child(m)
			m.position = Vector3(b.get_center().x - s * (b.size.x * 0.5 - 0.17), y, z)


func _update_audio(delta: float, throttle: float) -> void:
	# Horn
	if _horn_time > 0.0:
		_horn_time -= delta
		if _horn_time <= 0.0 and horn_loop:
			_horn.stop()
	# Siren lamp blink
	if _siren_lamp:
		_siren_lamp.visible = siren_on and fmod(Time.get_ticks_msec() / 1000.0, 0.5) < 0.25

	if not engine_running():
		if _engine.playing:
			_engine.stop()
		_skid.volume_db = -80.0
		return
	if not _engine.playing:
		_engine.play()

	# Automatic gearbox -> engine speed
	var kmh := absf(forward_speed()) * 3.6
	var top: float = gears[gear - 1]
	var low: float = 0.0 if gear == 1 else gears[gear - 2]
	var target_rpm := idle_rpm + (red_rpm - idle_rpm) * clampf(kmh / top, 0.0, 1.0)
	if gear == 1:
		target_rpm = maxf(target_rpm, idle_rpm + throttle * (red_rpm - idle_rpm) * 0.35)
	if kmh > top * 0.92 and gear < gears.size() and throttle > 0.0:
		gear += 1
	elif gear > 1 and kmh < low * 0.75:
		gear -= 1
	rpm = lerpf(rpm, target_rpm, 1.0 - exp(-10.0 * delta))
	_engine.pitch_scale = clampf(rpm / sample_rpm, 0.35, 4.0)
	_engine.volume_db = lerpf(-12.0, -2.0, throttle) + (0.0 if driven else -4.0)

	# Tyre squeal: only real sliding (sideways drift, locked or spinning wheels), faded smoothly
	var slip := 0.0
	var touching := 0
	if driven and slide_help and style != "truck":       # a car on the edge of its grip is quiet, only a real slide sings
		slip = clampf((_angle - 0.12) / 0.30, 0.0, 1.0) * 0.8 if sliding else (0.5 if kmh > 10.0 and Input.is_action_pressed("handbrake") else 0.0)
	elif kmh > 10.0:
		for w in _wheels:
			if w.is_in_contact():
				touching += 1
				slip = maxf(slip, clampf((0.75 - w.get_skidinfo()) / 0.5, 0.0, 1.0))
		var lateral := absf(linear_velocity.dot(global_transform.basis.x))
		slip = maxf(slip, clampf((lateral - 2.5) / 5.0, 0.0, 1.0))
		if touching < 2:
			slip = 0.0
	var rate := 10.0 if slip > _slip_smooth else 5.0
	_slip_smooth = lerpf(_slip_smooth, slip, 1.0 - exp(-rate * delta))
	if _slip_smooth > 0.04:
		if not _skid.playing:
			_skid.play(randf() * 2.5)
		_skid.volume_db = linear_to_db(_slip_smooth) - (9.0 if driven and slide_help else 5.0)
		_skid.pitch_scale = 0.9 + 0.15 * _slip_smooth + clampf(kmh / 600.0, 0.0, 0.15)
	elif _skid.playing:
		_skid.stop()


func _detect_crash(delta: float) -> void:
	_crash_cd -= delta
	var dv := (linear_velocity - _prev_vel).length()
	_prev_vel = linear_velocity
	if dv > 4.0 and _crash_cd <= 0.0:
		_crash_cd = 0.6
		var kmh := dv * 3.6
		Sfx.play_at(get_parent(), global_position, "crash", clampf(-14.0 + kmh * 0.25, -14.0, 4.0), randf_range(0.85, 1.15))
		crashed.emit(self, kmh)


## Arcade anti-roll: a torque that pulls the car back level, so hard cornering
## makes it slide instead of rolling over (the real car's anti-roll bars, exaggerated).
func _stabilise() -> void:
	var b := global_transform.basis
	if b.y.y < 0.2:
		return   # already on its side or roof: leave it to R
	var fwd := b.z
	var roll := asin(clampf(b.x.y, -1.0, 1.0))
	var roll_rate := angular_velocity.dot(fwd)
	apply_torque(-fwd * (roll * roll_stiffness + roll_rate * roll_damping) * mass)


func reset_upright() -> void:
	var yaw := atan2(global_transform.basis.z.x, global_transform.basis.z.z)
	global_transform = Transform3D(Basis(Vector3.UP, yaw), global_position + Vector3.UP * 1.5)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO


# --- construction ----------------------------------------------------------

func _build_sedan() -> void:
	var mb = VintageModel.build_sedan(paint)
	_add_mesh(mb)
	_add_shape(Vector3(0, 0.95, 0), Vector3(1.6, 0.75, 4.7))
	_add_shape(Vector3(0, 1.45, -0.55), Vector3(1.12, 0.55, 1.6))
	for sx: float in [-1.0, 1.0]:
		_wheel(Vector3(0.78 * sx, 0.55, 1.35), true, 0.37)
		_wheel(Vector3(0.78 * sx, 0.55, -1.35), false, 0.37)


func _build_truck() -> void:
	var mb = VintageModel.build_van(paint, Color(0.84, 0.80, 0.66))
	if "Bohemia" in car_name:
		for sx: float in [-1.0, 1.0]:
			var l := Label3D.new()
			l.text = "BOHEMIA\nPRAHA – DOPRAVA"
			l.font_size = 96
			l.pixel_size = 0.0032
			l.modulate = Color(0.45, 0.08, 0.06)
			l.outline_size = 0
			l.double_sided = false
			l.position = Vector3(1.035 * sx, 2.1, -1.0)
			l.rotation.y = PI / 2 * sx
			add_child(l)
	_add_mesh(mb)
	_add_shape(Vector3(0, 1.15, 0.15), Vector3(2.0, 0.85, 5.8))
	_add_shape(Vector3(0, 1.95, -1.0), Vector3(2.0, 2.0, 3.3))
	_add_shape(Vector3(0, 1.45, 1.2), Vector3(1.7, 1.3, 1.1))
	for sx: float in [-1.0, 1.0]:
		_wheel(Vector3(0.86 * sx, 0.64, 1.75), true, 0.42)
		_wheel(Vector3(0.86 * sx, 0.64, -1.45), false, 0.42)


func _build_lorry() -> void:
	(load("res://scripts/lorry_model.gd") as Script).body(self)
	_body_box = AABB(Vector3(-1.2, 0.6, -3.75), Vector3(2.4, 2.6, 7.2))
	_add_shape(Vector3(0, 1.05, -0.15), Vector3(2.2, 0.9, 7.0))
	_add_shape(Vector3(0, 2.2, -1.25), Vector3(2.3, 1.8, 4.8))
	_add_shape(Vector3(0, 2.0, 2.4), Vector3(2.1, 1.1, 1.7))
	for sx: float in [-1.0, 1.0]:
		_wheel(Vector3(0.98 * sx, 0.72, 2.30), true, 0.46, 0.26)
		_wheel(Vector3(0.98 * sx, 0.72, -2.15), false, 0.46, 0.26)
	for w in _wheels:
		w.suspension_stiffness = 42.0
		w.suspension_max_force = 60000.0


func _build_mixer() -> void:
	(load("res://scripts/mixer_model.gd") as Script).body(self)
	_body_box = AABB(Vector3(-1.2, 0.6, -4.1), Vector3(2.4, 2.8, 7.7))
	_add_shape(Vector3(0, 1.10, -0.25), Vector3(2.2, 0.7, 7.5))
	_add_shape(Vector3(0, 2.35, -1.0), Vector3(1.9, 1.8, 4.4))
	_add_shape(Vector3(0, 2.05, 2.55), Vector3(2.2, 1.2, 1.7))
	for sx: float in [-1.0, 1.0]:
		_wheel(Vector3(0.98 * sx, 0.76, 2.55), true, 0.50, 0.26)
		_wheel(Vector3(0.98 * sx, 0.76, -1.35), false, 0.50, 0.26)
		_wheel(Vector3(0.98 * sx, 0.76, -2.60), false, 0.50, 0.26)
	for w in _wheels:
		w.suspension_stiffness = 42.0
		w.suspension_max_force = 60000.0


func _build_police_extras() -> void:
	if model != "":
		_add_siren_lamp(Vector3(0, _body_box.end.y + 0.1, _body_box.get_center().z - 0.1))
		return
	# White doors, roof sign and a blue lamp (Sbor národní bezpečnosti, 1945+)
	var mb := MeshBuilder.new()
	for sx: float in [-1.0, 1.0]:
		mb.box(Vector3(0.625 * sx, 0.9, -0.5), Vector3(0.02, 0.26, 1.0), Color(0.9, 0.9, 0.88))
	mb.box(Vector3(0, 1.74, -0.5), Vector3(0.7, 0.2, 0.25), Color(0.92, 0.92, 0.9))
	mb.box(Vector3(0, 1.66, -0.5), Vector3(0.12, 0.1, 0.12), DARK)
	_add_mesh(mb)
	for sx: float in [-1.0, 1.0]:
		var l := Label3D.new()
		l.text = "SNB"
		l.font_size = 64
		l.pixel_size = 0.004
		l.modulate = Color(0.1, 0.12, 0.35)
		l.outline_size = 0
		l.double_sided = false
		l.position = Vector3(0.64 * sx, 0.9, -0.5)
		l.rotation.y = PI / 2 * sx
		add_child(l)
	for sz: float in [-1.0, 1.0]:
		var l := Label3D.new()
		l.text = "POLICIE"
		l.font_size = 48
		l.pixel_size = 0.0035
		l.modulate = Color(0.1, 0.12, 0.35)
		l.outline_size = 0
		l.double_sided = false
		l.position = Vector3(0, 1.74, -0.5 + 0.13 * sz)
		l.rotation.y = 0.0 if sz > 0 else PI
		add_child(l)
	_add_siren_lamp(Vector3(0, 1.9, -0.5))


func _add_siren_lamp(pos: Vector3) -> void:
	_siren_lamp = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.11
	sm.height = 0.2
	_siren_lamp.mesh = sm
	_siren_lamp.position = pos
	var lm := StandardMaterial3D.new()
	lm.albedo_color = Color(0.2, 0.4, 1.0)
	lm.emission_enabled = true
	lm.emission = Color(0.3, 0.5, 1.0)
	lm.emission_energy_multiplier = 4.0
	_siren_lamp.material_override = lm
	_siren_lamp.visible = false
	add_child(_siren_lamp)


func _add_mesh(mb: MeshBuilder) -> void:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 0.32
	m.metallic = 0.25
	var mi := MeshInstance3D.new()
	mi.mesh = mb.commit(m)
	add_child(mi)


func _add_shape(c: Vector3, s: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = s
	cs.shape = b
	cs.position = c
	add_child(cs)


func _build_e46() -> void:
	E46Model.build(self, paint)
	_add_shape(Vector3(0, 0.62, -0.08), Vector3(1.72, 0.56, 4.45))
	_add_shape(Vector3(0, 1.12, 0.12), Vector3(1.3, 0.4, 0.3))
	for sx: float in [-1.0, 1.0]:
		_wheel(Vector3(E46Model.TRACK_HALF * sx, 0.5, E46Model.FRONT_AXLE), true, E46Model.WHEEL_R, 0.17)
		_wheel(Vector3(E46Model.TRACK_HALF * sx, 0.5, E46Model.REAR_AXLE), false, E46Model.WHEEL_R, 0.17)


## Ready-made model: body meshes stay put, tyre meshes move into the VehicleWheel3D
## nodes so they spin and steer. The model is centred and its tyres put on the ground.
func _build_model() -> void:
	var info: Array = VehicleModels.MODELS[model]
	var holder := Node3D.new()
	holder.name = "Model"
	holder.scale = Vector3.ONE * float(info[1])
	add_child(holder)
	var scene: Node3D = (load(info[0]) as PackedScene).instantiate()
	holder.add_child(scene)
	var inv := global_transform.affine_inverse()
	var tyres: Array = []
	var body := AABB()
	var first := true
	for n in scene.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		var xf: Transform3D = inv * mi.global_transform
		var box: AABB = xf * mi.get_aabb()
		var lname := String(mi.name).to_lower()
		if lname == "far":                                      # one piece for the distance (tools/make_my_cars.py)
			mi.visibility_range_begin = FAR_FROM
			mi.visibility_range_begin_margin = 3.0
			if info[3]:
				mi.material_override = Cartoon.city_paint(paint)
			continue
		if "mesto/" in info[0]:
			mi.visibility_range_end = FAR_FROM
			mi.visibility_range_end_margin = 3.0
			if info[3]:
				mi.material_override = Cartoon.city_paint(paint)
		if "tire" in lname or "wheel" in lname:
			tyres.append([mi, xf, box])
		else:
			body = box if first else body.merge(box)
			first = false
			if info[3] and mi.material_override == null and mi.mesh.get_surface_count() > 0:
				var m := mi.get_active_material(0)
				if m is BaseMaterial3D:
					var pm := (m as BaseMaterial3D).duplicate() as BaseMaterial3D
					pm.albedo_color = paint.lightened(0.08)
					pm.metallic = 0.35
					pm.roughness = 0.35
					mi.set_surface_override_material(0, pm)
	# Wheel list: [centre, radius, tyre mesh or null]
	var wl: Array = []
	if model == "doge":
		var wheel_scene := load("res://vehicles/doge/Wheel.glb") as PackedScene
		for p: Vector3 in [Vector3(0.827, 0.37, 1.484), Vector3(-0.827, 0.37, 1.484), Vector3(0.827, 0.37, -1.262), Vector3(-0.827, 0.37, -1.262)]:
			var wn: Node3D = wheel_scene.instantiate()
			add_child(wn)
			wl.append([p + Vector3(-0.015, 0, 0), 0.37, wn, Transform3D()])
		holder.position.x = 0.015
		holder.position.y = 0.134   # Car-Demo puts the body 0.134 m above the wheel bottoms' plane
	else:
		var sx := 0.0
		var ymin := INF
		for t: Array in tyres:
			var b: AABB = t[2]
			sx += b.get_center().x
			ymin = minf(ymin, b.position.y)
		var off := Vector3(-sx / maxf(1.0, tyres.size()), -ymin, -body.get_center().z)
		holder.position = off
		body.position += off
		for t: Array in tyres:
			var b: AABB = t[2]
			var c: Vector3 = b.get_center() + off
			var xf: Transform3D = t[1]
			xf.origin += off
			wl.append([c, maxf(b.size.y, b.size.z) * 0.5, t[0], xf])
	_body_box = body
	# Front axle = largest z; the others drive.
	var zmax := -INF
	for w: Array in wl:
		zmax = maxf(zmax, (w[0] as Vector3).z)
	# The springs settle about SAG under the car's weight: mount the wheels that much
	# lower so the body rides at the modelled height instead of sitting on the road.
	var rest := 0.26
	const SAG := 0.115
	for w: Array in wl:
		var c: Vector3 = w[0]
		var r: float = w[1]
		var front := c.z > zmax - 0.3
		_wheel(c + Vector3.UP * (rest - SAG), front, r, rest)
		var vw: VehicleWheel3D = _wheels[_wheels.size() - 1]
		var mesh: Node3D = w[2]
		if model == "doge":
			mesh.reparent(vw, false)
			mesh.transform = Transform3D.IDENTITY
			if c.x < 0.0:
				mesh.rotation.y = PI
		else:
			mesh.get_parent().remove_child(mesh)
			vw.add_child(mesh)
			var local: Transform3D = w[3]
			local.origin -= c
			mesh.transform = local
	# Collision: chassis box and a narrower cabin box
	if model == "doge":
		body = AABB(Vector3(-0.95, 0.3, -2.55), Vector3(1.9, 1.05, 5.1))
		_body_box = body
	var w_ := body.size.x * 0.8
	var low_top := body.position.y + body.size.y * 0.55
	var low_bot := maxf(body.position.y, 0.32)
	_add_shape(Vector3(0, (low_top + low_bot) * 0.5, body.get_center().z), Vector3(w_, low_top - low_bot, body.size.z * 0.95))
	_add_shape(Vector3(0, (low_top + body.end.y) * 0.5 - 0.05, body.get_center().z - body.size.z * 0.04), Vector3(w_ * 0.85, body.end.y - low_top - 0.1, body.size.z * 0.5))
	var r0: float = wl[0][1]
	center_of_mass = Vector3(0, r0 + 0.12, 0.05)
	if "Bohemia" in car_name:
		var side := 0.0
		for w: Array in wl:
			side = maxf(side, absf((w[0] as Vector3).x))
		for sx: float in [-1.0, 1.0]:
			var l := Label3D.new()
			l.text = "BOHEMIA\nPRAHA – DOPRAVA"
			l.font_size = 96
			l.pixel_size = 0.0032
			l.modulate = Color(0.85, 0.80, 0.62)
			l.outline_size = 0
			l.double_sided = false
			l.position = Vector3((side + 0.12) * sx, body.get_center().y + 0.15, body.get_center().z - 0.5)
			l.rotation.y = PI / 2 * sx
			add_child(l)


func _wheel(pos: Vector3, front: bool, radius: float, rest := 0.2) -> void:
	var w := VehicleWheel3D.new()
	w.position = pos
	w.use_as_steering = front
	w.use_as_traction = not front
	w.wheel_radius = radius
	w.wheel_rest_length = rest
	w.suspension_travel = 0.22
	w.suspension_stiffness = 36.0
	w.suspension_max_force = 30000.0
	w.damping_compression = 0.7
	w.damping_relaxation = 1.0
	w.wheel_friction_slip = front_grip if front else rear_grip
	w.wheel_roll_influence = 0.04
	add_child(w)
	_wheels.append(w)
	_hubs.append(pos)
	if not front:
		_rear_wheels.append(w)
	if style == "e46":
		E46Model.add_rim(w, signf(pos.x))
		return
	if model != "" and not model in ["lorry", "mixer"]:
		return

	var tyre := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = 0.34 if model in ["lorry", "mixer"] else 0.22
	cyl.radial_segments = 14
	cyl.rings = 1
	tyre.mesh = cyl
	tyre.rotation.z = PI / 2
	var tm := StandardMaterial3D.new()
	tm.albedo_color = Color(0.06, 0.06, 0.06)
	tm.roughness = 0.95
	tyre.material_override = tm
	w.add_child(tyre)

	var hub := MeshInstance3D.new()
	var hc := CylinderMesh.new()
	hc.top_radius = radius * 0.5
	hc.bottom_radius = radius * 0.55
	hc.height = 0.36 if model in ["lorry", "mixer"] else 0.24
	hc.radial_segments = 8
	hc.rings = 1
	hub.mesh = hc
	hub.rotation.z = PI / 2
	var hm := StandardMaterial3D.new()
	hm.albedo_color = Color(0.85, 0.82, 0.7)
	hm.metallic = 0.6
	hm.roughness = 0.3
	hub.material_override = hm
	w.add_child(hub)
