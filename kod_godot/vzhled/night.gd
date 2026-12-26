extends RefCounted
## Night in the paint itself: every shader of the town, the cars and the people gets the same few lines. Everything is tinted by
## gts_tint, only what is near a street lamp (a small map of light round the player), in the beam of his car or right beside him
## keeps its colours, and windows of houses light up. Costs nothing by day.

const TINT := Vector3(0.30, 0.36, 0.66)
const SIZE := 256                         # metres and pixels of the map of light
const FILES := ["res://city/cartoon.gdshader", "res://city/cartoon_lite.gdshader", "res://city/toon_obj.gdshader", "res://characters/cartoon/person.gdshader"]
const HEAD := """
global uniform float gts_night;
global uniform vec3 gts_tint;
global uniform vec4 gts_me;
global uniform vec4 gts_car;
global uniform vec4 gts_dir;
global uniform vec4 gts_org;
global uniform sampler2D gts_map : filter_linear, repeat_disable;
vec3 gts_light(vec3 w) {
	vec2 q = (w.xz - gts_org.xy) / %d.0;
	vec3 l = vec3(0.0);
	if (q.x > 0.0 && q.y > 0.0 && q.x < 1.0 && q.y < 1.0) {
		vec4 m = texture(gts_map, q);
		l = m.rgb * m.rgb * smoothstep(8.5, 3.0, w.y - (gts_org.z + m.a * 255.0 * 0.5));
	}
	float r = distance(w, gts_me.xyz);
	l += vec3(0.95, 0.85, 0.68) * smoothstep(abs(gts_me.w), abs(gts_me.w) * 0.25, r) * (gts_me.w > 9.0 ? 0.55 : 0.38);
	if (gts_dir.w > 0.5) {
		vec3 d = w - gts_car.xyz;
		float a = dot(d, gts_dir.xyz);
		float s = length(d - gts_dir.xyz * a);
		if (a > 0.0) { l += vec3(1.0, 0.95, 0.78) * smoothstep(42.0, 6.0, a) * (1.0 - smoothstep(a * 0.16 + 0.7, a * 0.34 + 1.4, s)); }
	}
	return min(l, vec3(1.0));
}
"""
const BODY := """
	if (gts_night > 0.003) {
		vec3 nw_ = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		vec3 nb_ = ALBEDO;
WINDOWS
		vec3 nl_ = gts_light(nw_) * gts_night;
		ALBEDO = nb_ * mix(vec3(1.0), gts_tint, gts_night) * (1.0 - nl_);
		EMISSION += nb_ * nl_ * 0.92;
	}
"""
const WINDOWS := """
		if (distance(nb_, vec3(0.107, 0.264, 0.393)) < 0.045 || distance(nb_, vec3(0.16, 0.30, 0.42)) < 0.03 || distance(nb_, vec3(0.034, 0.060, 0.107)) < 0.02) {
			vec3 nc_ = floor(vec3(nw_.x / 7.0 + 0.3, nw_.y / 3.2, nw_.z / 7.0 + 0.6));
			float nr_ = fract(sin(dot(nc_, vec3(12.9, 78.2, 37.7))) * 4375.5);
			if (nr_ > 0.52) { EMISSION += mix(vec3(1.0, 0.62, 0.20), vec3(1.0, 0.80, 0.42), fract(nr_ * 17.0)) * gts_night * 0.95; nb_ = vec3(0.0); }
		}
"""


## Once, before the shaders are used for the first time
static func install(codes: Dictionary) -> void:
	if Engine.has_meta("gts_night"):
		return
	Engine.set_meta("gts_night", true)
	var im := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	var tex := ImageTexture.create_from_image(im)
	Engine.set_meta("gts_tex", tex)
	var rs := RenderingServer
	rs.global_shader_parameter_add("gts_night", rs.GLOBAL_VAR_TYPE_FLOAT, 0.0)
	rs.global_shader_parameter_add("gts_tint", rs.GLOBAL_VAR_TYPE_VEC3, TINT)
	for n: String in ["gts_me", "gts_car", "gts_dir", "gts_org"]:
		rs.global_shader_parameter_add(n, rs.GLOBAL_VAR_TYPE_VEC4, Vector4(0, -9999, 0, 0))
	rs.global_shader_parameter_add("gts_map", rs.GLOBAL_VAR_TYPE_SAMPLER2D, tex)
	var keep: Array = []                                  # a shader that nobody holds would be read from the disk again, without the night
	for f: String in FILES:
		var sh: Shader = load(f)
		keep.append(sh)
		var c: String = sh.code
		var i := c.find(";", c.find("render_mode")) + 1
		c = c.substr(0, i) + HEAD % SIZE + c.substr(i)
		var b := BODY.replace("WINDOWS", WINDOWS if "cartoon" in f.get_file() else "")
		if "person" in f:
			c = c.replace("ALBEDO = COLOR.rgb; ROUGHNESS = 1.0; }", "ALBEDO = COLOR.rgb; ROUGHNESS = 1.0;\n" + b + "}")
		else:
			c = c.replace("\tif (!FRONT_FACING) { NORMAL = -NORMAL; }", b + "\tif (!FRONT_FACING) { NORMAL = -NORMAL; }")
		codes[f] = c
		sh.code = c
	Engine.set_meta("gts_keep", keep)


## The same few lines put into the paint of the realistic town (real_look.gd)
static func dress(c: String) -> String:
	var i := c.find(";", c.find("render_mode")) + 1
	c = c.substr(0, i) + HEAD % SIZE + c.substr(i)
	return c.replace("\tif (!FRONT_FACING) { NORMAL = -NORMAL; }", BODY.replace("WINDOWS", "\t\tif (glass_ > 0.5 && hash(floor(vec2(nw_.x + nw_.z, nw_.y) / 3.1)) > 0.5) { EMISSION += vec3(1.0, 0.66, 0.26) * gts_night * 1.4; }") + "\tif (!FRONT_FACING) { NORMAL = -NORMAL; }")
