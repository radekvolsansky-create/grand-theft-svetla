// The highest look: a photographed evening sky (Poly Haven, kloppenheim_06_puresky, CC0), turned so that its sun is ours.
shader_type sky;
uniform float night = 0.0;
uniform vec3 sun_d = vec3(0.3, 0.6, 0.6);
uniform sampler2D pic : source_color, filter_linear, repeat_enable;      // upper 1120 of 2048 lines, stored as (c / (1 + c)) in sRGB
float hash(vec2 p) { p = fract(p * vec2(0.1031, 0.1130)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x * 7.13); }
void sky() {
	vec3 d = EYEDIR;
	float turn = atan(d.x, -d.z) - atan(sun_d.x, -sun_d.z);
	float el = asin(clamp(d.y, -1.0, 1.0));
	float lift = max(asin(sun_d.y) - 0.141, 0.0);                       // our sun stands a little higher than in the picture
	el -= lift * smoothstep(-0.05, 0.5, el) * (1.0 - smoothstep(0.6, 1.5, el));
	vec2 p = vec2(0.6067 + turn / TAU, clamp((0.5 - max(el, -0.05) / PI) * 2048.0 / 1120.0, 0.001, 0.999));
	vec3 c = textureLod(pic, p, 0.0).rgb;
	c = min(c / max(vec3(1.0) - c, vec3(0.02)), vec3(6.0)) * 1.15;
	c = mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, 1.12);
	float s = max(dot(d, sun_d), 0.0);
	c += vec3(1.0, 0.62, 0.32) * (pow(s, 8.0) * 0.22 + pow(s, 90.0) * 0.8);
	c += vec3(1.0, 0.86, 0.66) * smoothstep(0.99980, 0.99993, s) * 60.0 * (1.0 - night);
	c = mix(c, vec3(0.20, 0.19, 0.17), smoothstep(0.0, -0.12, d.y));
	c = mix(c, c * vec3(0.012, 0.018, 0.040) + step(0.9985, hash(floor(d.xz / (abs(d.y) + 0.3) * 260.0))) * 0.5 * step(0.05, d.y), night);
	COLOR = c;
}
