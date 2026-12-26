// Cars and other ready-made models in the cartoon style: their colour or texture flattened to a few
// tones, two light bands.
shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform vec4 albedo : source_color = vec4(1.0);
uniform sampler2D tex : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform bool use_vertex = false;
uniform bool textured = false;
uniform float glow = 0.0;
uniform bool repaint = false;              // new colour from the garage
uniform vec3 from_c = vec3(-1.0);
uniform vec4 to_c : source_color = vec4(1.0);
uniform int deco = 0;                      // stickers from the workshop: 1 stripes, 2 flames, 3 dots, 4 stars, 5 hearts, 6 chequers, 7 zebra
uniform mat4 deco_x = mat4(1.0);           // from the mesh to the car
uniform vec4 deco_b = vec4(2.0, -2.0, 0.9, 1.4);   // nose, tail, half width, top
uniform vec4 deco_c : source_color = vec4(1.0);
varying vec3 v_p;
varying vec3 v_o;
void vertex() {
	v_p = VERTEX;
	v_o = NORMAL;
	if (deco > 0) { v_p = (deco_x * vec4(VERTEX, 1.0)).xyz; v_o = mat3(deco_x) * NORMAL; }
}
vec3 sticker(vec3 c, vec3 p, vec3 n) {
	n = abs(normalize(n));
	bool side = n.x > n.y && n.x > n.z;
	if (deco == 1) { return (!side && abs(abs(p.x) - deco_b.z * 0.21) < deco_b.z * 0.12) ? deco_c.rgb : c; }
	if (deco == 2) {
		float q = (deco_b.x - p.z) / (deco_b.x - deco_b.y);
		float s = side ? p.y * 5.2 : p.x * 4.2;
		float t = abs(fract(s) * 2.0 - 1.0);
		float f = 0.20 + 0.34 * t * t + 0.10 * sin(floor(s) * 2.4) + 0.03 * sin(p.z * 14.0);
		return q < f * 0.45 ? vec3(1.0, 0.72, 0.05) : (q < f * 0.78 ? vec3(1.0, 0.30, 0.02) : (q < f ? vec3(0.75, 0.03, 0.02) : c));
	}
	vec2 u = side ? p.zy : (n.y > n.z ? p.zx : p.xy);
	if (deco == 6) {
		if (side ? (p.y > 0.62 || p.y < 0.38) : n.y < n.z || abs(p.x) > deco_b.z * 0.42) { return c; }
		vec2 k = floor(u / 0.12);
		return mod(k.x + k.y, 2.0) < 0.5 ? vec3(0.02) : vec3(0.95);
	}
	if (deco == 7) { return sin(p.z * 13.0 + sin(p.y * 7.0 + p.x * 5.0) * 1.5) > 0.35 ? vec3(0.02, 0.02, 0.03) : c; }
	vec2 g = u / 0.34;
	g.x += 0.5 * mod(floor(g.y), 2.0);
	vec2 d = (fract(g) - 0.5) * 2.0;
	bool hit;
	if (deco == 3) { hit = length(d) < 0.56; }
	else if (deco == 4) {
		if (!side && n.y > n.z) { d = d.yx; }
		float a = atan(d.x, d.y);
		float w = abs(fract(a / 1.2566) - 0.5) * 2.0;
		hit = length(d) < mix(0.34, 0.80, pow(1.0 - w, 1.0));
	} else {
		if (!side && n.y > n.z) { d = -d.yx; }
		d = d * 1.35 + vec2(0.0, -0.15);
		float h = d.y - sqrt(abs(d.x)) * 0.62;
		hit = d.x * d.x + h * h * 1.1 < 0.62;
	}
	return hit ? deco_c.rgb : c;
}
void fragment() {
	vec3 c = albedo.rgb;
	if (use_vertex) {
		vec3 v = COLOR.rgb;
		if (distance(v, from_c) < 0.022) {
			if (repaint) { v = to_c.rgb; }
			if (deco > 0) { v = sticker(v, v_p, v_o); }
		}
		c *= v;
	}
	if (textured) {
		vec3 t = pow(textureLod(tex, UV, 1.5).rgb, vec3(1.0 / 2.2));
		t = floor(t * 6.0 + 0.5) / 6.0;
		float l = dot(t, vec3(0.3, 0.55, 0.15));
		t = clamp(mix(vec3(l), t, 1.35), 0.0, 1.0);
		c *= pow(t, vec3(2.2));
		if (deco > 0 && l > 0.30) { c = sticker(c, v_p, v_o); }
	} else if (deco > 0 && !use_vertex) { c = sticker(c, v_p, v_o); }
	ALBEDO = c;
	EMISSION = c * glow;
	ROUGHNESS = 1.0;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
}
void light() {
	float l = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * smoothstep(0.13, 0.17, l);
}
