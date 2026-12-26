extends CanvasLayer
## Day and night. Normally it is day; whoever sleeps in the bed at home turns it round, and after an asteroid has pushed the Earth
## (space_game.gd) they change like mad until somebody slows it down. Lamps, windows and cars shine at night (night.gd).

const Night := preload("res://scripts/night.gd")
const DAY := 15.0                         # seconds for one mad day and night
const STEP := 32.0                        # the map of light is made again after so many metres

var main
var on := false                           # mad
var dark := false                         # slept into the night
var _hidden := false
var _t := 0.0
var _k := 0.0                             # 0 day … 1 night
var _moon := Control.new()
var _sky: ShaderMaterial
var _sun: DirectionalLight3D
var _sun_rot := Vector3.ZERO
var _fog := Color.WHITE
var _seen := false
var _look := 0.0
var _lamps: Array = []                    # [head, height, colour]
var _at := Vector3.INF
var _tex: ImageTexture
var _halo: MultiMeshInstance3D
var _roof := false
var _tick := 0.0
var _stamp: PackedFloat32Array = []
var _kits: Array = []


func build(m) -> void:
	main = m
	Night.install(main.Cartoon._codes)
	layer = -10
	_moon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_moon.set_anchors_preset(Control.PRESET_FULL_RECT)
	_moon.draw.connect(_draw_moon)
	add_child(_moon)
	if main.environment and main.environment.sky and main.environment.sky.sky_material is ShaderMaterial:
		_sky = main.environment.sky.sky_material
	_fog = main.environment.fog_light_color
	for c in main.get_children():
		if c is DirectionalLight3D:
			_sun = c
			_sun_rot = c.rotation
	for l: Array in main.prague.data.get("night_lamps", []):
		_lamps.append([Vector3(l[0], l[1], l[2]), float(l[3])])
	for l: Array in main.prague.data.get("lamps", []):
		_lamps.append([Vector3(l[0], l[1], l[2]), 4.55])
	dark = main.games != null and main.games.best.has("_dark")
	_k = 1.0 if dark else 0.0
	_apply()
	set_process(dark)


func _exit_tree() -> void:
	if Engine.has_meta("gts_night"):
		RenderingServer.global_shader_parameter_set("gts_night", 0.0)


func wild(yes: bool) -> void:
	on = yes
	if yes:
		_t = 0.0
		set_process(true)


## After a sleep in the bed: from day to night and back. Returns true when it is night now.
func sleep() -> bool:
	dark = not dark
	if main.games:
		if dark:
			main.games.best["_dark"] = 1
		else:
			main.games.best.erase("_dark")
		main.games._save()
	if not on:
		_k = 1.0 if dark else 0.0
	_at = Vector3.INF
	set_process(true)
	return dark


## In the other worlds there is no day and night
func hide_here(yes: bool) -> void:
	_hidden = yes
	_apply()


func _process(delta: float) -> void:
	_t += delta
	var base := 1.0 if dark else 0.0
	_k = lerpf(base, 1.0 - base, 0.5 - 0.5 * cos(_t / DAY * TAU)) if on else move_toward(_k, base, delta * 0.5)
	_apply()
	if not on and not dark and _k <= 0.0:
		set_process(false)
		_shine(0.0)
		if _sun:
			_sun.rotation = _sun_rot


func _night() -> float:
	return 0.0 if _hidden else smoothstep(0.25, 0.75, _k)


func _apply() -> void:
	var k := _night()
	visible = k > 0.003
	var rs := RenderingServer
	rs.global_shader_parameter_set("gts_night", k)
	main.environment.fog_light_color = _fog.lerp(Color(0.07, 0.09, 0.24), k)
	if _sky:
		_sky.set_shader_parameter("night", k)
	if _sun and not _hidden and _sun.visible and on:            # shadows run round with the light
		_sun.rotation = _sun_rot + Vector3(0.0, sin(_t / DAY * TAU) * 0.9, 0.0)
	_moon.queue_redraw()
	if k <= 0.003:
		return
	var who: Node3D = main.current_air if main.current_air else (main.current_car if main.current_car else main.player)
	var p: Vector3 = who.global_position
	if who == main.player and not main.player.visible and main.rig.target is Node3D:        # riding something in a mini-game
		p = main.rig.target.global_position
	_tick -= get_process_delta_time()
	if _tick <= 0.0:
		_tick = 0.4
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.9, p + Vector3.UP * 6.0, 1)
		q.exclude = [main.player.get_rid()]
		_roof = main.current_car == null and main.current_air == null and not main.get_world_3d().direct_space_state.intersect_ray(q).is_empty()
		_shine(k)
	rs.global_shader_parameter_set("gts_me", Vector4(p.x, p.y + 1.2, p.z, 17.0 if _roof else 6.5))
	var c = main.current_car
	if c and is_instance_valid(c):
		var f: Vector3 = c.global_basis.z.normalized()
		var o: Vector3 = c.global_position + Vector3.UP * 0.75 + f * 1.4
		f = (f + Vector3.DOWN * 0.03).normalized()
		rs.global_shader_parameter_set("gts_car", Vector4(o.x, o.y, o.z, 0.0))
		rs.global_shader_parameter_set("gts_dir", Vector4(f.x, f.y, f.z, 1.0))
	else:
		rs.global_shader_parameter_set("gts_dir", Vector4(0, 0, 1, 0))
	if Vector2(p.x - _at.x, p.z - _at.z).length() > STEP or _at == Vector3.INF:
		_draw_map(p)


## Lamps of the neighbourhood drawn from above: colour = light, alpha = height of the ground under the lamp
func _draw_map(p: Vector3) -> void:
	_at = p
	var n: int = Night.SIZE
	var x0 := snappedf(p.x, 8.0) - n * 0.5
	var z0 := snappedf(p.z, 8.0) - n * 0.5
	var near: Array = []
	var low := INF
	for l: Array in _lamps:
		var q: Vector3 = l[0]
		if q.x > x0 + 13.0 and q.z > z0 + 13.0 and q.x < x0 + n - 13.0 and q.z < z0 + n - 13.0:
			near.append(l)
			low = minf(low, q.y)
	if low == INF:
		low = p.y
	low -= 1.0
	var by := PackedByteArray()
	by.resize(n * n * 4)
	for l: Array in near:
		var q: Vector3 = l[0]
		var cx := int(q.x - x0)
		var cz := int(q.z - z0)
		var h := clampi(int((q.y - low) * 2.0), 0, 255)
		var r := 12
		for j in range(-r, r + 1):
			for i in range(-r, r + 1):
				var d := sqrt(float(i * i + j * j))
				if d > r:
					continue
				var v := int(255.0 * smoothstep(11.0, 2.0, d))
				var o := ((cz + j) * n + cx + i) * 4
				if by[o] <= v:
					by[o] = v
					by[o + 1] = int(v * 0.93)
					by[o + 2] = int(v * 0.74)
					by[o + 3] = h
	var im := Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, by)
	if _tex == null:
		_tex = ImageTexture.create_from_image(im)
		RenderingServer.global_shader_parameter_set("gts_map", _tex)
	else:
		_tex.update(im)
	RenderingServer.global_shader_parameter_set("gts_org", Vector4(x0, z0, low, 0.0))
	if _halo == null:
		_halo = MultiMeshInstance3D.new()
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		var qm := QuadMesh.new()
		qm.size = Vector2(3.4, 3.4)
		qm.material = _glow(Color(1.0, 0.86, 0.5, 0.75), true)
		mm.mesh = qm
		_halo.multimesh = mm
		_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_halo.custom_aabb = AABB(Vector3(-5000, -500, -5000), Vector3(10000, 1500, 10000))
		main.add_child(_halo)
	_halo.multimesh.instance_count = near.size()
	for i in near.size():
		_halo.multimesh.set_instance_transform(i, Transform3D(Basis(), near[i][0] + Vector3.UP * (near[i][1] - 0.05)))


static var _round: GradientTexture2D


static func _glow(c: Color, face: bool) -> StandardMaterial3D:
	if _round == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.18, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
		_round = GradientTexture2D.new()
		_round.gradient = g
		_round.fill = GradientTexture2D.FILL_RADIAL
		_round.fill_from = Vector2(0.5, 0.5)
		_round.fill_to = Vector2(1.0, 0.5)
		_round.width = 64
		_round.height = 64
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = c
	m.albedo_texture = _round
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	m.render_priority = 101
	if face:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	return m


static var _car_mats := {}


## Two white lights in front, two red behind and a patch of light on the road; made when a car is needed at night for the first time
func _lights(c: Node3D) -> Node3D:
	var n := Node3D.new()
	n.name = "NightLights"
	var b := AABB(Vector3(-0.85, 0.2, -2.1), Vector3(1.7, 1.2, 4.2))
	if c is VehicleBody3D:
		if c._body_box.size.z > 1.0:
			b = c._body_box
		else:
			var g: Dictionary = (load("res://scripts/tuning.gd") as Script).geo(c)
			b = AABB(Vector3(-g["w"], g["lo"].y, g["lo"].z), Vector3(g["w"] * 2.0, g["hi"].y - g["lo"].y, g["hi"].z - g["lo"].z))
	if _car_mats.is_empty():
		_car_mats = {"front": _glow(Color(1.0, 0.95, 0.75, 1.0), true), "back": _glow(Color(1.0, 0.10, 0.06, 0.9), true), "road": _glow(Color(1.0, 0.92, 0.65, 0.34), false)}
	var y := clampf(b.position.y + b.size.y * 0.42, 0.5, 1.1)
	for s: float in [-1.0, 1.0]:
		for f: Array in [["front", b.end.z + 0.06, 0.95], ["back", b.position.z - 0.06, 0.70]]:
			var q := QuadMesh.new()
			q.size = Vector2(f[2], f[2])
			q.material = _car_mats[f[0]]
			var mi := MeshInstance3D.new()
			mi.mesh = q
			mi.position = Vector3(s * (b.size.x * 0.5 - 0.28), y, f[1])
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = 160.0
			n.add_child(mi)
	var pl := QuadMesh.new()
	pl.size = Vector2(5.2, 13.0)
	pl.orientation = PlaneMesh.FACE_Y
	pl.material = _car_mats["road"]
	var r := MeshInstance3D.new()
	r.name = "Road"
	r.mesh = pl
	r.position = Vector3(0, 0.16, b.end.z + 5.6)
	r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	r.visibility_range_end = 120.0
	n.add_child(r)
	c.add_child(n)
	return n


func _shine(k: float) -> void:
	if _halo:
		_halo.visible = k > 0.25
	var eye: Vector3 = main.rig.global_position
	var want: Array = []
	if k > 0.25:
		for c in main.cars:
			if is_instance_valid(c) and c.is_inside_tree() and c.visible and (c.ai != null or c == main.current_car) and c.global_position.distance_to(eye) < 170.0:
				want.append(c)
		if main.net_world:
			for q in main.net_world._dolls:
				var d: Dictionary = main.net_world._dolls[q]
				if d.get("kind", -1) == 1 and d.get("car") and is_instance_valid(d["car"]) and d["car"].visible:
					want.append(d["car"])
	for c in _kits:
		if is_instance_valid(c) and not c in want and c.has_node("NightLights"):
			c.get_node("NightLights").visible = false
	_kits = want
	for c in want:
		var n: Node3D = c.get_node_or_null("NightLights")
		if n == null:
			n = _lights(c)
		n.visible = true
		n.get_node("Road").visible = c != main.current_car      # ours lights up what is really in front of it


func _draw_moon() -> void:
	if _k < 0.2 or _hidden or main.hud.map.visible:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var u := 0.42                                              # it stands still in a quiet night
	if on:
		u = fposmod(_t / DAY - 0.25 + (0.5 if dark else 0.0), 1.0) * 2.0      # and runs over the sky in a mad one
		if u > 1.0:
			return
	var a := u * PI
	var d := Vector3(cos(a), 0.14 + sin(a) * 0.30, -0.55).normalized()
	if cam.global_basis.z.dot(d) > -0.1:
		return
	_look -= get_process_delta_time()
	if _look <= 0.0:                                           # behind a house?
		_look = 0.08
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position + d * 900.0, 1)
		q.exclude = [main.player.get_rid()]
		_seen = cam.get_world_3d().direct_space_state.intersect_ray(q).is_empty()
	if not _seen:
		return
	var p := cam.unproject_position(cam.global_position + d * 500.0)
	var r := _moon.size.y * 0.055
	var c := Color(0.99, 0.97, 0.84, smoothstep(0.2, 0.45, _k))
	_moon.draw_circle(p, r * 1.5, Color(c, 0.12 * c.a))
	_moon.draw_circle(p, r + 3.0, Color(0.08, 0.07, 0.14, c.a))
	_moon.draw_circle(p, r, c)
	for q: Array in [[0.4, -0.3, 0.22], [-0.4, 0.1, 0.17], [0.1, 0.5, 0.2], [-0.2, -0.55, 0.13]]:
		_moon.draw_circle(p + Vector2(q[0], q[1]) * r, q[2] * r, Color(0.84, 0.81, 0.68, c.a))
