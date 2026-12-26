extends Node
## The owner's Superb and BMW as real cars (vehicles/moje/*_real.glb, made by zdroje: blend/car.py, car_e46.py). Only in the highest look: the cartoon
## body stays under it, just not drawn, so tuning, saves and friends go on working with it.

const KINDS := {
	"superb": {"file": "res://vehicles/moje/superb_real.glb", "wb": 2.841, "track": 0.795, "r": 0.335, "dy": 0.05, "z": 0.065, "paint": Color(0.80, 0.81, 0.82)},
	"e46": {"file": "res://vehicles/moje/e46_real.glb", "wb": 2.725, "track": 0.762, "r": 0.318, "dy": -0.092, "z": 0.0, "paint": Color(0.0080, 0.0135, 0.050)},
}
## linear colour, metallic, roughness, glow
const M := {
	"gloss": [Color(0.006, 0.006, 0.007), 0.0, 0.06], "rubber": [Color(0.010, 0.010, 0.010), 0.0, 0.7], "black": [Color(0.010, 0.010, 0.011), 0.0, 0.7], "dark": [Color(0.018, 0.018, 0.020), 0.3, 0.45],
	"dark2": [Color(0.62, 0.63, 0.64), 0.0, 0.35], "chrome": [Color(0.80, 0.81, 0.82), 1.0, 0.10], "polished": [Color(0.72, 0.73, 0.75), 1.0, 0.22], "satin": [Color(0.45, 0.46, 0.47), 1.0, 0.36],
	"rimdark": [Color(0.045, 0.046, 0.050), 0.6, 0.42], "rim": [Color(0.30, 0.31, 0.33), 1.0, 0.32], "steel": [Color(0.42, 0.42, 0.43), 1.0, 0.35], "tyre": [Color(0.013, 0.013, 0.014), 0.0, 0.85],
	"led": [Color(0.95, 0.97, 1.0), 0.0, 0.3, 0.8], "redled": [Color(0.75, 0.02, 0.012), 0.0, 0.3], "led_off": [Color(0.75, 0.76, 0.78), 0.2, 0.25], "projector": [Color(0.05, 0.06, 0.08), 0.0, 0.03],
	"reddark": [Color(0.30, 0.006, 0.005), 0.0, 0.3], "red": [Color(0.42, 0.010, 0.010), 0.0, 0.12], "amber": [Color(0.80, 0.35, 0.05), 0.0, 0.3], "indic": [Color(0.75, 0.75, 0.75), 0.0, 0.5], "lens2": [Color(0.85, 0.85, 0.85), 0.0, 0.12],
	"lampgrey": [Color(0.42, 0.43, 0.44), 0.6, 0.35], "halo": [Color(0.62, 0.63, 0.65), 0.6, 0.25], "interior": [Color(0.022, 0.022, 0.024), 0.0, 0.7], "interior2": [Color(0.10, 0.095, 0.09), 0.0, 0.6],
	"seat": [Color(0.022, 0.021, 0.021), 0.0, 0.5], "lining": [Color(0.42, 0.41, 0.39), 0.0, 0.9], "leather": [Color(0.015, 0.015, 0.015), 0.0, 0.45], "fabric": [Color(0.014, 0.014, 0.016), 0.0, 0.95],
	"screen": [Color(0.004, 0.006, 0.010), 0.0, 0.05], "mirror": [Color(0.75, 0.80, 0.85), 1.0, 0.02], "plate": [Color(0.78, 0.78, 0.76), 0.0, 0.4], "plate_t": [Color(0.01, 0.01, 0.012), 0.0, 0.5], "decal": [Color(0.02, 0.022, 0.03), 0.0, 0.35],
}
const GLASS := {"glass": [Color(0.010, 0.014, 0.014), 0.30], "glassd": [Color(0.004, 0.005, 0.006), 0.80], "lens": [Color(0.5, 0.5, 0.5), 0.05], "redlens": [Color(0.30, 0.004, 0.004), 0.62]}
const NEAR := 75.0
const PANE := """shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 tint;
uniform float dense;
void fragment() {
	float f = 0.04 + 0.96 * pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 5.0);
	float a = 1.0 - (1.0 - f) * (1.0 - dense);
	ALBEDO = mix(tint, vec3(1.0), f / a);
	METALLIC = f / a;
	SPECULAR = 0.0;
	ROUGHNESS = 0.03;
	ALPHA = a;
}"""

static var _mats := {}
var main
var _t := 0.0


static func kind(c) -> String:
	return "e46" if c.style == "e46" else ("superb" if c.model == "superb" else "")


static func mat(n: String) -> Material:
	if _mats.has(n):
		return _mats[n]
	var out: Material
	if GLASS.has(n):
		var s := ShaderMaterial.new()
		if not _mats.has("#pane"):
			var sh := Shader.new()
			sh.code = PANE
			_mats["#pane"] = sh
		s.shader = _mats["#pane"]
		s.set_shader_parameter("tint", Vector3(GLASS[n][0].r, GLASS[n][0].g, GLASS[n][0].b))
		s.set_shader_parameter("dense", GLASS[n][1])
		s.render_priority = 1 if n.begins_with("glass") else 2
		out = s
	else:
		var q: Array = M.get(n, [Color(0.05, 0.05, 0.05), 0.0, 0.6])
		var m := StandardMaterial3D.new()
		m.albedo_color = (q[0] as Color).linear_to_srgb()
		m.metallic = q[1]
		m.roughness = q[2]
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		if q.size() > 3:
			m.emission_enabled = true
			m.emission = m.albedo_color
			m.emission_energy_multiplier = q[3]
		out = m
	_mats[n] = out
	return out


static func _paint(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.07
	m.metallic_specular = 0.55
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.resource_name = "paint"
	return m


## The colour from the workshop; none = how the car really is
static func paint(c: Node, col = null) -> void:
	if not c.has_meta("max_paint"):
		return
	var m: StandardMaterial3D = c.get_meta("max_paint")
	m.albedo_color = col if col is Color else (KINDS[kind(c)]["paint"] as Color).linear_to_srgb()


func _process(d: float) -> void:
	_t -= d
	if _t > 0.0 or main == null or main.rig == null:
		return
	_t = 0.4
	var eye: Vector3 = main.rig.global_position
	for c in main.cars:
		if not is_instance_valid(c) or not c is VehicleBody3D or kind(c) == "" or not c.is_inside_tree():
			continue
		var near: bool = c.global_position.distance_to(eye) < NEAR + (8.0 if c.has_meta("max_on") and c.get_meta("max_on") else 0.0)
		if not c.has_meta("max_on"):
			if near and load("res://scripts/tuning.gd").is_own(c):
				var f: String = KINDS[kind(c)]["file"]
				if not _keep.has(kind(c)):
					match ResourceLoader.load_threaded_get_status(f):
						ResourceLoader.THREAD_LOAD_INVALID_RESOURCE: ResourceLoader.load_threaded_request(f)
						ResourceLoader.THREAD_LOAD_LOADED: _keep[kind(c)] = ResourceLoader.load_threaded_get(f)
					continue
				wear(c)
				return
		elif c.get_meta("max_on") != near:
			_show(c, near)


static func _show(c: Node, on: bool) -> void:
	c.set_meta("max_on", on)
	for m in c.get_meta("max_old"):
		if is_instance_valid(m):
			m.layers = 0 if on else m.get_meta("ly")
	for m in c.get_meta("max_new"):
		if is_instance_valid(m):
			m.visible = on
	_top(c)


static func _top(c: Node) -> void:
	var a := c.get_node_or_null("MaxCar/soft")
	var b := c.get_node_or_null("SoftTop")
	if a and b:
		a.visible = b.visible and c.get_meta("max_on")


## A friend's picture of such a car gets a paint of its own
static func friend(c) -> void:
	if kind(c) == "":
		return
	var own: StandardMaterial3D = null
	for m: MeshInstance3D in c.find_children("*", "MeshInstance3D", true, false):
		for i in m.get_surface_override_material_count():
			var t := m.get_surface_override_material(i)
			if t is StandardMaterial3D and t.resource_name == "paint":
				if own == null:
					own = _paint(Color.WHITE)
				m.set_surface_override_material(i, own)
	if own:
		c.set_meta("max_paint", own)
		paint(c)


static var _keep := {}

static func wear(c) -> void:
	var k: String = kind(c)
	var q: Dictionary = KINDS[k]
	if not _keep.has(k):
		_keep[k] = load(q["file"])
	var src: Node3D = (_keep[k] as PackedScene).instantiate()
	var old: Array = []
	for m: Node in c.find_children("*", "VisualInstance3D", true, false):
		var up: Node = m
		var skip := false
		while up != c:
			skip = skip or up.name in ["Tuning", "NightLights"] or up.name.begins_with("NewWheel") or up.name.begins_with("lamps") or up.name.begins_with("gone")
			up = up.get_parent()
		if skip or m is Light3D or m is GPUParticles3D or m is CPUParticles3D or not (m is MeshInstance3D or m is Label3D):
			continue
		m.set_meta("ly", m.layers)
		old.append(m)
	var own := _paint(Color.WHITE)
	c.set_meta("max_paint", own)
	c.set_meta("max_old", old)
	var root := Node3D.new()
	root.name = "MaxCar"
	root.set_meta("hub", true)                       # tuning.gd does not measure it
	root.position.z = q["z"]
	c.add_child(root)
	var new: Array = []
	for n: String in ["body", "txt", "soft", "wheel_l", "wheel_r"]:
		var mi: MeshInstance3D = src.get_node_or_null(n)
		if mi == null:
			continue
		for i in mi.mesh.get_surface_count():
			var name_: String = mi.mesh.surface_get_material(i).resource_name
			mi.set_surface_override_material(i, own if name_ == "paint" else mat(name_))
		mi.set_meta("hub", true)
		mi.lod_bias = 60.0 if n == "txt" else 3.0 if RenderingServer.get_current_rendering_method() == "forward_plus" else 1.6
		mi.visibility_range_end = NEAR + 25.0
		mi.owner = null
		src.remove_child(mi)
		if not n.begins_with("wheel"):
			root.add_child(mi)
			new.append(mi)
			continue
		var side := 1.0 if n == "wheel_l" else -1.0
		for i in c._wheels.size():
			var w: VehicleWheel3D = c._wheels[i]
			if signf(w.position.x) != side:
				continue
			var p: MeshInstance3D = mi.duplicate()
			p.name = "MaxWheel"
			w.add_child(p)
			new.append(p)
			var wide := 1.0
			var base: Array = c.get_meta("base")[9][i] if c.has_meta("base") else [w.wheel_rest_length, w.wheel_radius]
			var hub: Vector3 = c._hubs[i]
			var to := Vector3(q["track"] * side, hub.y + q["r"] - base[1] + q["dy"], (q["wb"] * 0.5 if w.use_as_steering else -q["wb"] * 0.5) + q["z"])
			wide = [1.0, 1.02, 1.03, 1.14][clampi(int(c.get_meta("ride", 0)), 0, 3)]
			if c.has_meta("base"):
				c.get_meta("base")[9][i] = [base[0], q["r"], to]
			w.wheel_radius *= q["r"] / base[1]
			c.remove_child(w)                    # the springs take the place of a wheel only when it comes into the tree
			w.position = Vector3(to.x * wide, to.y, to.z)
			c.add_child(w)
			c._hubs[i] = w.position
		mi.queue_free()
	src.queue_free()
	c.set_meta("max_new", new)
	var pk = c.get_meta("kit", {}).get("paint", 0)
	paint(c, c.paint if pk is Array or int(pk) > 0 else null)
	_show(c, true)
	if c.get_node_or_null("SoftTop"):
		c.get_node("SoftTop").visibility_changed.connect(func(): _top(c))
	if c.has_meta("kit"):
		load("res://scripts/tuning.gd").apply(c, c.get_meta("kit"))
	c.sleeping = false
	c._anchor = Vector3.INF
