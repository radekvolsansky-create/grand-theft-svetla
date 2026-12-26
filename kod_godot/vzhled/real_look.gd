extends RefCounted
## "Vzhled světa: realistický" for strong graphics: the same town, cars and people, but with real materials, light, reflections and sky.
## Everything can be turned back at once; the cartoon stays what it was.

const TOWN := "res://city/real.gdshader"
const OBJ := "res://city/toon_obj.gdshader"
const MAN := "res://characters/cartoon/person.gdshader"
const EDGE := "res://characters/cartoon/outline.gdshader"
static var town: Shader
static var on := false
static var flat_ := false                    # without any light passes, for weak phones
static var _was := {}
static var top := false                      # the highest look: photographs of surfaces and sky, also real plants and details (trial)


## Everywhere but in the old OpenGL. Reflections of the town and soft shadows in corners come only with the full way of drawing.
static func able() -> bool:
	return RenderingServer.get_current_rendering_method() != "gl_compatibility" and DisplayServer.get_name() != "headless"


static func full() -> bool:
	return RenderingServer.get_current_rendering_method() == "forward_plus"


static func wanted() -> bool:
	return int(load("res://scripts/settings.gd").v("g_real")) >= 1 and able()


## The player has chosen the other look: it comes with a new loading of the world, never into a running one (the pieces of the town are
## read by other threads and the engine falls when their paint changes meanwhile)
static func pending() -> bool:
	return wanted() != on or on and top != (int(load("res://scripts/settings.gd").v("g_real")) == 2) or on and flat_ != (not full() and int(load("res://scripts/settings.gd").v("g_light")) == 0)


## Before the town is loaded: every paint gets its final form while nobody uses it yet
static func begin(main, sun: DirectionalLight3D) -> void:
	if on:                                               # left from the world before
		on = false
		for f: String in [OBJ, MAN, EDGE]:
			(_was[f] as Shader).code = _was[f + "#"]
	if wanted():
		top = int(load("res://scripts/settings.gd").v("g_real")) == 2
		flat_ = not full() and int(load("res://scripts/settings.gd").v("g_light")) == 0
		if full():
			sun.rotation_degrees.x = -30.0
		if top:
			sun.rotation_degrees = Vector3(-17.0, -62.0, 0.0)
		main.Cartoon.set_flat(flat_, sun, main.environment)
		start(main, sun)


static func _pbr(c: String, line: String) -> String:
	c = c.substr(0, c.find("void light()"))
	c = c.replace("cull_disabled, specular_disabled", "cull_disabled").replace("render_mode specular_disabled;", "render_mode cull_back;")
	return c.replace("ROUGHNESS = 1.0;", line)


static func start(main, sun: DirectionalLight3D) -> void:
	var env: Environment = main.environment
	var Night: Script = load("res://scripts/night.gd")
	Night.install(main.Cartoon._codes)
	town = Shader.new()
	var c: String = (load("res://max/town.gdshader" if top else TOWN) as Shader).code
	if not full():
		c = c.replace("shader_type spatial;", "shader_type spatial;\n#define LITE" + ("\n#define FLATLIT" if flat_ else ""))
	if flat_:
		c = c.replace("diffuse_burley, specular_schlick_ggx", "unshaded, shadows_disabled")
	town.code = Night.dress(c)
	_was = {}
	for f: String in [OBJ, MAN, EDGE]:
		var sh: Shader = load(f)
		_was[f] = sh
		_was[f + "#"] = main.Cartoon._codes.get(f, sh.code)
	on = true
	if not flat_:
		(_was[OBJ] as Shader).code = _pbr(_was[OBJ + "#"], "ALBEDO = mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, 0.8) * 0.6; ROUGHNESS = 0.32; SPECULAR = 0.5;")
	if not flat_:
		(_was[MAN] as Shader).code = _pbr(_was[MAN + "#"], "ALBEDO = mix(vec3(dot(COLOR.rgb, vec3(0.3, 0.59, 0.11))), COLOR.rgb, 0.75) * 0.72; ROUGHNESS = 0.78; SPECULAR = 0.3;")
	(_was[EDGE] as Shader).code = "shader_type spatial;\nvoid vertex() { VERTEX = vec3(0.0); }\nvoid fragment() { discard; }"
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = Shader.new()
	var k: String = (load("res://max/sky.gdshader" if top else "res://city/real_sky.gdshader") as Shader).code
	if top:
		sm.set_shader_parameter("pic", load("res://max/base/sky.webp"))
	sm.shader.code = k if full() else k.replace("shader_type sky;", "shader_type sky;\n#define LITE")
	sm.set_shader_parameter("sun_d", sun.global_basis.z)
	sm.set_shader_parameter("nt", load("res://city/noise.res"))
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_256 if full() else Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.sky = sky
	_night_sky(main, sm)
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = 0.55
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.2
	env.glow_enabled = full()
	env.glow_intensity = 0.35
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.3
	env.ssao_enabled = full()
	env.ssao_radius = 1.6
	env.ssao_intensity = 2.4
	env.ssil_enabled = full()
	env.ssr_enabled = full()
	env.ssr_max_steps = 56
	env.ssr_fade_in = 0.12
	env.ssr_fade_out = 2.0
	env.adjustment_saturation = 1.22
	env.adjustment_contrast = 1.16
	env.fog_light_color = Color(0.66, 0.70, 0.76)
	env.fog_aerial_perspective = 0.55
	env.fog_sun_scatter = 0.12
	sun.light_color = Color(1.0, 0.87, 0.70)
	sun.light_energy = 2.9
	if full():
		sun.light_angular_distance = 0.5
		sun.shadow_blur = 1.0
	else:                                                # graphics of phones draw blocks of light into such soft shadows (S25+): the plain ones of the cartoon
		sun.shadow_bias = 0.16
		sun.shadow_normal_bias = 3.0
	if top:
		_top(main, sun, env)
	if main.get("sky_play"):
		main.sky_play._sun_rot = sun.rotation
		main.sky_play._fog = env.fog_light_color


## Low warm sun, haze in the distance, light bounced from walls and lawns
static func _top(main, sun: DirectionalLight3D, env: Environment) -> void:
	sun.light_color = Color(1.0, 0.78, 0.55)
	sun.light_energy = 3.4
	env.ambient_light_energy = 0.62
	env.tonemap_exposure = 1.0
	env.adjustment_saturation = 1.22
	env.adjustment_contrast = 1.20
	env.fog_light_color = Color(0.78, 0.66, 0.60)
	env.fog_aerial_perspective = 0.8
	env.fog_sun_scatter = 0.16
	env.glow_enabled = true
	env.glow_intensity = 0.4
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.6
	if full():
		env.sdfgi_enabled = true
		env.sdfgi_use_occlusion = true
		env.sdfgi_min_cell_size = 0.3
		env.sdfgi_energy = 0.9
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.0009
		env.volumetric_fog_albedo = Color(1.0, 0.92, 0.85)
		env.volumetric_fog_anisotropy = 0.6
		env.volumetric_fog_length = 120.0
		env.volumetric_fog_sky_affect = 0.15
		sun.light_volumetric_fog_energy = 1.2
	var l: CanvasLayer = (load("res://scripts/max_light.gd") as Script).new()
	l.main = main
	l.sun = sun
	main.add_child.call_deferred(l)


## Called when the world stands: real plants and details
static func more(main) -> void:
	if on and top:
		var cars: Node = (load("res://scripts/max_cars.gd") as Script).new()
		cars.name = "MaxCars"
		cars.main = main
		main.add_child(cars)
	if not on or not top or main.map_id != "namesti":
		return
	for f: String in ["max_garden", "max_house"]:
		var p := "res://scripts/%s.gd" % f
		if ResourceLoader.exists(p):
			var n: Node3D = (load(p) as Script).new()
			n.name = f
			main.add_child(n)
			n.build(main)
			if not full() and n.has_method("set_low"):
				n.set_low(true)


static func _night_sky(main, sm: ShaderMaterial) -> void:
	if main.get("sky_play"):
		main.sky_play._sky = sm
		main.sky_play._apply()


## The paint of the town needs to know where the sun is and gets the noise worked out beforehand
static func dress(m: ShaderMaterial, main) -> void:
	m.set_shader_parameter("nt", load("res://city/noise.res"))
	if top:
		for q: Array in [["t_diff", "diff"], ["t_nor", "nor"], ["t_arm", "arm"]]:
			m.set_shader_parameter(q[0], load("res://max/base/%s.webp" % q[1]))
		if main.map_id == "namesti":
			var hs: Array = []
			if ResourceLoader.exists("res://scripts/max_house.gd"):
				hs = (load("res://scripts/max_house.gd") as Script).get_script_constant_map().get("HIDE", [])
			var a: Array = []
			var b: Array = []
			for i in 12:
				a.append(Vector4(hs[i][0].x, hs[i][0].y, hs[i][0].z, hs[i][2]) if i < hs.size() else Vector4.ZERO)
				b.append(Vector4(hs[i][1].x, hs[i][1].y, hs[i][1].z, 1.0) if i < hs.size() else Vector4.ZERO)
			m.set_shader_parameter("hide_c", a)
			m.set_shader_parameter("hide_s", b)
			if ResourceLoader.exists("res://scripts/max_garden.gd"):
				m.set_shader_parameter("clear_c", Vector4(500.0, -150.0, 75.0, 0.0))
	for c in main.get_children():
		if c is DirectionalLight3D:
			m.set_shader_parameter("sun_d", c.global_basis.z)
