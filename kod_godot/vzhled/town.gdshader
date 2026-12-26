// The highest look of the town: like city/real.gdshader, but the surfaces are photographs (Poly Haven, ambientCG, CC0): stone, plaster, wet asphalt, glass and grass worked out from the
// kind of surface that the map builders wrote into UV2.x. Real light, only for strong graphics.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

varying vec3 v_world;
varying vec3 v_wn;
varying flat float v_kind;
varying flat float v_two;
uniform vec3 sun_d = vec3(0.3, 0.6, 0.6);
uniform sampler2DArray t_diff : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray t_nor : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray t_arm : filter_linear_mipmap_anisotropic, repeat_enable;       // occlusion, roughness
uniform vec4 clear_c = vec4(0.0, 0.0, -1.0, 0.0);      // x, z, radius: here grow real plants instead of the cartoon ones
uniform vec4 hide_c[12];                               // boxes where real things stand: centre, turn
uniform vec4 hide_s[12];                               // size, 1 = used
const vec3 AVG[12] = {vec3(0.281, 0.23, 0.151), vec3(0.214, 0.151, 0.093), vec3(0.06, 0.109, 0.023), vec3(0.193, 0.2, 0.198), vec3(0.119, 0.062, 0.031), vec3(0.161, 0.139, 0.111), vec3(0.112, 0.11, 0.098), vec3(0.424, 0.402, 0.347), vec3(0.407, 0.366, 0.351), vec3(0.216, 0.178, 0.136), vec3(0.114, 0.037, 0.013), vec3(0.082, 0.049, 0.009)};
const float SIZE[12] = {1.5, 2.0, 1.6, 1.8, 2.0, 1.0, 3.0, 2.0, 2.0, 1.8, 3.4, 2.0};      // metres of one picture

#ifdef LITE
uniform sampler2D nt : filter_linear_mipmap, repeat_enable;          // city/noise.res: everything random worked out beforehand
float hash(vec2 p) { return texelFetch(nt, ivec2(mod(floor(p * 7.0), 256.0)), 0).b; }
float noise(vec2 p) { return texture(nt, p / 256.0).r; }
float fbm(vec2 p) { return texture(nt, p / 16.0).g; }
#else
float hash(vec2 p) { p = fract(p * vec2(0.1031, 0.1130)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x * 7.13); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
	float s = 0.0, a = 0.5;
		for (int i = 0; i < 4; i++) { s += a * noise(p); p = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6)) * p + 7.3; a *= 0.5; }
	return s / 0.9375;
}
#endif
float line(float d, float w, float px) { return 1.0 - smoothstep(w, w + px, abs(d)); }
vec2 bond(vec2 uv, vec2 s, float shift) { vec2 q = uv / s; q.x += mod(floor(q.y), 2.0) * shift; return q; }
float joint(vec2 q, vec2 s, float w) { vec2 e = (0.5 - abs(fract(q) - 0.5)) * s; return smoothstep(0.0, w, min(e.x, e.y)); }

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	v_kind = UV2.x + 0.5;
	v_two = UV2.y;
}

// how high the surface stands out, in metres
float height(int k, vec2 u, float leaf) {
	if (k == 1) { vec2 q = bond(u, vec2(0.16), 0.5); return 0.012 * joint(q, vec2(0.16), 0.045) + 0.006 * hash(floor(q)) + 0.003 * noise(u * 60.0); }
	if (k == 2) { vec2 q = bond(u, vec2(0.6, 0.6), 0.5); return 0.010 * joint(q, vec2(0.6), 0.018) + 0.004 * hash(floor(q)) + 0.002 * noise(u * 70.0); }
	if (k == 3) { return 0.012 * noise(u * vec2(120.0, 34.0)) + 0.012 * noise(u.yx * vec2(140.0, 40.0) + 5.0) + 0.05 * noise(u * 3.0); }
	if (k == 4) { vec2 q = bond(u, vec2(0.22, 0.30), 0.5); vec2 f = fract(q); return 0.035 * f.y + 0.018 * sin(f.x * 3.1416) + 0.012 * hash(floor(q)); }
	if (k == 5) { float r = floor(u.y / 0.3); vec2 s = vec2(0.45 + 0.35 * hash(vec2(r, 1.0)), 0.3); vec2 q = u / s + vec2(hash(vec2(r, 5.0)) * 9.0, 0.0); return 0.035 * joint(q, s, 0.05) + 0.022 * fbm(u * 9.0) + 0.02 * hash(floor(q)); }
	if (k == 6) { vec2 q = u / 0.5; return 0.008 * joint(q, vec2(0.5), 0.02); }
	if (k == 7) { return 0.03 * smoothstep(0.0, 0.2, fract(u.y / 0.14)); }
	if (k == 9) { return 0.007 * noise(u * 85.0) + 0.006 * noise(u * 38.0); }
	if (k == 12) { return 0.05 * noise(u * 17.0) + 0.03 * noise(u * 34.0 + 3.0); }
	if (leaf > 0.5) { return 0.28 * noise(u * 5.0) + 0.20 * noise(u * 11.0 + 3.0); }
	return 0.0035 * noise(u * 34.0) + 0.004 * fbm(u * 5.0);
}

void fragment() {
	vec3 c = COLOR.rgb;
	vec2 uv = UV;
	int k = int(v_kind);
	vec3 wn = normalize(v_wn);
	bool flat_ = abs(wn.y) > 0.6;
	vec2 side = normalize(vec2(wn.z, -wn.x) + 1e-5);
	vec2 u = flat_ ? v_world.xz : vec2(dot(v_world.xz, side), v_world.y);        // metres on the surface itself
	if (k == 4 || k == 7) { u = uv; }
	// everything measured between neighbouring pixels comes first, before any branch or discard: phones (Adreno) lose it later and draw blocks
	vec2 ux = dFdx(u), uy = dFdy(u);
	vec3 vx = dFdx(VERTEX), vy = dFdy(VERTEX);
	float px = max(length(dFdx(uv)), length(dFdy(uv)));
	float pu = max(length(ux), length(uy));
	bool gone = false;
	float near = 1.0 - smoothstep(0.03, 0.11, px);
	float ink = 0.0;
	float glass_ = 0.0;
	float leaf = 0.0;
	float rough = 0.9, spec = 0.35, bump = 1.0, ao = 1.0;
	bool plain = k == 0 || k > 14;
	if (plain && c.g > c.r * 1.15 && c.g > c.b * 2.6 && c.g < 0.53) { leaf = 1.0; }
	if (plain && !flat_ && max(c.r, 0.02) * 1.7 < c.b && c.b > c.g * 1.1 && c.r < 0.2 && c.b < 0.7) { glass_ = 1.0; }
	float big = fbm(u * 0.22), mid = fbm(u * 1.7 + 11.0);
	float grey = dot(c, vec3(0.3, 0.59, 0.11));
	if (k == 13) {                                // Prague house front: bays 3 m, floors 3.3 m, UV2.y = seed
		vec2 q = vec2(uv.x / 3.0, uv.y / 3.3);
		vec2 id = floor(q);
		vec2 f = vec2(fract(q.x) * 3.0 - 1.5, fract(q.y) * 3.3);
		float s1 = hash(vec2(v_two * 97.0, 3.0)), s2 = hash(vec2(v_two * 53.0, 11.0)), s3 = hash(vec2(v_two * 31.0, 23.0));
		vec3 trim = s1 < 0.7 ? vec3(0.90, 0.88, 0.80) : min(c * 1.45, vec3(1.0));
		vec3 dark = vec3(0.012, 0.010, 0.016);
		float aa = clamp(px * 0.7, 0.0, 0.4);
		if (uv.y < 0.0) {
			c = c * 0.42 + 0.03;
		} else {
			bool ground = id.y < 1.0;
			vec2 hs = ground ? vec2(1.12, 1.18) : vec2(0.50 + 0.1 * s2, 0.80 + 0.12 * s3);
			vec2 ce = ground ? vec2(0.0, 1.55) : vec2(0.0, 1.72);
			bool shop = ground && s2 > 0.38;
			if (ground && !shop) { hs = vec2(0.52, 0.80); ce.y = 1.85; }
			bool door = ground && abs(id.x - floor(1.0 + s3 * 3.0)) < 0.5;
			if (door) { hs = vec2(0.70, 1.32); ce.y = 1.36; }
			vec2 d = abs(f - ce) - hs;
			float r = max(d.x, d.y);
			if (!ground && s3 > 0.62) { r = max(r, length(vec2(f.x, max(0.0, f.y - ce.y - hs.y + hs.x))) - hs.x - 0.02); }   // round heads
			if (ground) { c *= s1 > 0.5 ? 0.80 : 0.92; if (s1 > 0.55 && near > 0.0) { ink = max(ink, step(0.93, fract(uv.y / 0.42)) * 0.35); } }
			if (!shop) {
				c = mix(trim, c, smoothstep(0.15 - aa, 0.15 + aa, r));
				ink = max(ink, line(r - 0.17, 0.018, px));
				if (!ground && abs(f.y - (ce.y - hs.y - 0.20)) < 0.07 && abs(f.x) < hs.x + 0.24) { c = trim; }
				if (!ground && s2 > 0.5 && abs(f.y - (ce.y + hs.y + 0.30)) < 0.07 && abs(f.x) < hs.x + 0.24) { c = trim; }
			}
			float g = hash(id + vec2(v_two * 41.0, 7.0));
			if (r < 0.0) {
				vec2 l = f - ce;
				vec3 glass = g < 0.78 ? vec3(0.105, 0.265, 0.39) : vec3(0.035, 0.06, 0.11);
				if (g > 0.95) { glass = vec3(0.75, 0.55, 0.22); }
				if (door) {
					glass = s1 < 0.5 ? vec3(0.15, 0.055, 0.025) : vec3(0.05, 0.12, 0.08);
				}
				float fr = max(r, -min(abs(l.x) - 0.035, abs(l.y - hs.y * 0.38) - 0.035));
				vec3 frame = shop ? vec3(0.03, 0.03, 0.045) : (s2 < 0.75 ? vec3(0.86, 0.84, 0.78) : vec3(0.20, 0.10, 0.05));
				c = mix(glass, frame, smoothstep(-0.075 - aa, -0.075 + aa, fr) * (door ? 0.0 : 1.0));
				float sh = l.x * 0.75 - l.y + 0.1 + g * 0.3;
				
				if (fr < -0.075 && !door) { glass_ = 1.0; }
				ink = max(ink, line(r, 0.022, px));
				if (door) { ink = max(ink, line(l.x, 0.02, px)); }
			}
			if (shop && f.y > 2.76 && f.y < 3.22) {     // painted shop board
				float h = hash(vec2(v_two * 19.0, floor(id.x / 3.0)));
				c = h < 0.2 ? vec3(0.62, 0.06, 0.06) : (h < 0.4 ? vec3(0.04, 0.16, 0.42) : (h < 0.6 ? vec3(0.05, 0.25, 0.12) : (h < 0.8 ? vec3(0.80, 0.42, 0.06) : vec3(0.10, 0.08, 0.10))));
				ink = max(ink, line(f.y - 2.76, 0.02, px));
			}
			if (!ground && f.y < 0.16) { c = id.y < 2.0 ? trim : mix(c, trim, step(0.6, s1)); ink = max(ink, line(f.y - 0.16, 0.012, px) * (id.y < 2.0 ? 1.0 : 0.4)); }
		}
	} else if (k == 14) {                                // church wall: tall pointed windows
		vec2 f = vec2(fract(uv.x / 4.4) * 4.4 - 2.2, uv.y);
		float w = 0.75, y0 = 3.0, y1 = max(6.0, v_two * 60.0);
		float top = y1 - max(0.0, abs(f.x)) * 2.2;
		float r = max(abs(f.x) - w, max(y0 - f.y, f.y - top));
		if (r < 0.28) { c = mix(c, vec3(0.75, 0.70, 0.60), 0.7); }
		if (r < 0.0) {
			c = vec3(0.10, 0.20, 0.30) + 0.14 * vec3(hash(floor(vec2(f.x, f.y) / 0.42)), hash(floor(vec2(f.x, f.y) / 0.42) + 3.0), hash(floor(vec2(f.x, f.y) / 0.42) + 9.0));
			glass_ = 1.0;
			ink = max(line(f.x, 0.05, px), line(fract(f.y / 0.9) - 0.5, 0.04, px));
		}
		ink = max(ink, line(r, 0.03, px));
		if (uv.y < 0.5) { c *= 0.6; }
	}
	// the paint of a cartoon turned into the colours of real things
	vec3 paint = mix(vec3(dot(c, vec3(0.3, 0.59, 0.11))), c, 0.62);
	float wet = 0.0;
	bool photo = k == 1 || k == 2 || k == 3 || k == 4 || k == 5 || k == 7 || k == 9 || k == 11 || k == 12;
	if (photo) {                                         // a photograph comes below
		if (k == 1 || k == 2 || k == 9) { spec = 0.5; }
	} else if (k == 1 || k == 2 || k == 9) {
		vec2 q = k == 1 ? bond(u, vec2(0.16), 0.5) : bond(u, vec2(0.6), 0.5);
		float one = mix(0.5, hash(floor(q)), k == 9 ? 0.0 : 1.0 - smoothstep(0.04, 0.25, pu));
		c = paint * (k == 9 ? 0.40 : 0.30) * (0.72 + 0.5 * one) * (0.70 + 0.6 * mid);
		if (k != 9) { c *= mix(0.72, mix(0.45, 1.0, joint(q, k == 1 ? vec2(0.16) : vec2(0.6), 0.02)), 1.0 - smoothstep(0.02, 0.12, pu)); }
		else { c *= 0.85 + 0.3 * noise(u * 70.0) * (1.0 - smoothstep(0.01, 0.05, pu)); c *= 1.0 - 0.45 * line(noise(u * 0.45) - 0.5, 0.006, pu * 0.6) * step(0.55, noise(u * 0.13 + 9.0)); }
		float pool = fbm(u * 0.17 + 3.0) + 0.10 * (mid - 0.5);
		wet = smoothstep(0.52, 0.60, pool);
		float damp = smoothstep(0.34, 0.56, pool);
		c *= mix(1.0, 0.50, damp);
		rough = mix(mix(0.80, 0.38, damp), 0.035, wet);
		spec = 0.5;
		bump = 1.0 - wet * 0.97;
	} else if (k == 3 || leaf > 0.5 || k == 11) {
		float a = 0.5 * noise(u * vec2(120.0, 34.0)) + 0.5 * noise(u.yx * vec2(140.0, 40.0) + 5.0), b = noise(u * 5.0 + 3.0);
		vec3 dry = vec3(0.21, 0.19, 0.075), fresh = vec3(0.060, 0.115, 0.022);
		c = mix(fresh, dry, smoothstep(0.42, 0.80, big + 0.25 * (mid - 0.5)) * (leaf > 0.5 ? 0.18 : 0.75)) * (0.55 + 0.9 * mix(0.5, a, 1.0 - smoothstep(0.02, 0.1, pu))) * (0.7 + 0.6 * b);
		if (leaf > 0.5) { c *= (0.45 + 0.9 * noise(u * 11.0 + 3.0)) * mix(0.8, 1.25, clamp(grey * 3.0, 0.0, 1.0)); BACKLIGHT = c * 0.6; }
		rough = 0.85; spec = 0.25;
	} else if (k == 4) {
		vec2 q = bond(u, vec2(0.22, 0.30), 0.5);
		float n_ = 1.0 - smoothstep(0.04, 0.25, pu);
		c = paint * 0.46 * (0.68 + 0.62 * mix(0.5, hash(floor(q)), n_)) * (0.72 + 0.55 * mid);
		c *= mix(0.86, mix(0.40, 1.0, smoothstep(0.0, 0.16, fract(q.y))), n_);
		c = mix(c, vec3(0.065, 0.070, 0.045), smoothstep(0.58, 0.82, big) * 0.6);          // moss
		rough = 0.72;
	} else if (k == 5) {
		float r = floor(u.y / 0.3); vec2 s = vec2(0.45 + 0.35 * hash(vec2(r, 1.0)), 0.3); vec2 q = u / s + vec2(hash(vec2(r, 5.0)) * 9.0, 0.0);
		c = paint * 0.62 * (0.62 + 0.7 * hash(floor(q))) * (0.65 + 0.7 * fbm(u * 6.0)) * mix(0.55, 1.0, joint(q, s, 0.03));
	} else if (k == 8) {
		c = vec3(0.012, 0.030, 0.032); rough = 0.05; spec = 0.6;
		vec2 w = v_world.xz;
		vec2 g = vec2(noise(w * 1.3 + TIME * 0.35) - noise(w * 1.3 + vec2(0.3, 0.0) + TIME * 0.35), noise(w * 1.3 + 9.0 - TIME * 0.3) - noise(w * 1.3 + vec2(9.0, 9.3) - TIME * 0.3));
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(g.x * 0.30, 1.0, g.y * 0.30)), 0.0)).xyz);
		bump = 0.0;
		if (COLOR.b > 0.5 && COLOR.g > 0.3) {            // a garden pool: clear water over blue tiles, the net of light on its floor
			vec3 v = normalize(v_world - CAMERA_POSITION_WORLD);
			vec2 fl = w + v.xz / max(-v.y, 0.25) * 0.85 + g * 0.35;      // where the look falls on the floor
			vec2 cell = fl / 0.30;
			float tile = 0.80 + 0.20 * joint(cell, vec2(0.30), 0.012) - 0.08 * hash(floor(cell));
			float a = noise(fl * 4.6 + TIME * 0.42), b = noise(fl * 4.6 + 17.0 - TIME * 0.27);
			float net = pow(1.0 - abs(a - b), 9.0);
			c = vec3(0.045, 0.27, 0.36) * tile * (0.85 + 0.55 * net);
			c = mix(c, vec3(0.012, 0.085, 0.12), clamp(length(v.xz) / max(-v.y, 0.1) * 0.10, 0.0, 0.7));
			rough = 0.03; spec = 0.5;
		}
	} else if (k == 12) {
		c = paint * 0.5 * (0.45 + 1.0 * noise(u * 17.0)) * (0.7 + 0.6 * hash(floor(u * 17.0)));
	} else if (k == 6) {
		vec2 q = u / 0.5;
		c = paint * 0.6 * (0.8 + 0.4 * hash(floor(q))) * mix(0.5, 1.0, joint(q, vec2(0.5), 0.012)); rough = 0.35; spec = 0.5;
	} else if (glass_ > 0.5) {
		float room = hash(floor(v_world.xz / 1.4) + floor(v_world.y / 1.6) * 7.0);
		c = mix(vec3(0.012, 0.016, 0.018), vec3(0.055, 0.052, 0.045), room * room);
		rough = 0.04; spec = 0.9; bump = 0.0;
		NORMAL = normalize(NORMAL + (vec3(hash(floor(u / 0.8)), hash(floor(u / 0.8) + 4.0), 0.5) - 0.5) * 0.02);
	} else {                                             // plaster, boards, metal: stains, dust and rain marks
		c = paint * (0.60 + 0.14 * smoothstep(0.35, 0.65, big)) * (0.84 + 0.32 * mid);
		if (!flat_) {
			float run = fbm(vec2(u.x * 2.6, u.y * 0.16));
			c *= mix(1.0, 0.66, smoothstep(0.50, 0.78, run) * 0.75);
			if (k == 13) { c *= mix(0.62, 1.0, smoothstep(0.0, 1.5, uv.y + mid * 0.7)); }
		}
		rough = 0.88;
		if (k == 7) { c *= mix(0.55, 1.0, smoothstep(0.0, 0.12, fract(u.y / 0.14))); }
	}
	// the photograph: which one, how much of the paint stays
	int ph = -1;
	float own = 0.0;                                     // 1 = the colour of the photograph itself
	vec3 hue = mix(vec3(dot(COLOR.rgb, vec3(0.3, 0.59, 0.11))), COLOR.rgb, 0.7);
	vec2 pv = u, gx = ux, gy = uy;
	if (k == 1) { ph = 0; own = 0.75; }
	else if (k == 2) { ph = grey > 0.45 ? 9 : 1; own = 0.55; }
	else if (k == 3 || k == 11) { ph = 2; own = 0.9; }
	else if (k == 4) { bool clay = COLOR.r > COLOR.b * 1.5; ph = clay ? 10 : 3; own = clay ? 0.7 : 0.75; }
	else if (k == 5) { ph = 4; own = 0.15; }
	else if (k == 7) { ph = 5; own = 0.35; pv = u.yx; gx = ux.yx; gy = uy.yx; }
	else if (k == 9) { ph = 6; own = 0.85; }
	else if (k == 12) { ph = 7; own = 0.6; }
	else if ((k == 0 || k > 12) && glass_ < 0.5 && leaf < 0.5) {
		bool wood_ = COLOR.r > COLOR.b * 1.9 && COLOR.r < 0.55 && COLOR.g < COLOR.r * 0.85;
		ph = wood_ ? 5 : 8; own = 0.0; hue = COLOR.rgb;
		if (wood_ && flat_) { ph = 11; own = 0.15; }             // dug earth
	}
	vec3 pn = vec3(0.0, 0.0, 1.0);
	float pno = 0.0;
	if (ph >= 0) {
		vec3 q = vec3(pv / SIZE[ph], float(ph));
		q.y = -q.y;
		vec2 hx = gx / SIZE[ph] * vec2(1.0, -1.0), hy = gy / SIZE[ph] * vec2(1.0, -1.0);
		vec3 t = textureGrad(t_diff, q, hx, hy).rgb;
		vec3 arm = textureGrad(t_arm, q, hx, hy).rgb;
		pn = textureGrad(t_nor, q, hx, hy).xyz * 2.0 - 1.0;
		if (ph == 2) {                                   // a meadow: two sizes over each other, dry and mown patches, no carpet pattern
			mat2 tw = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
			vec3 q2 = vec3(tw * u / 7.3, 2.0);
			vec3 t2 = textureGrad(t_diff, q2, tw * ux / 7.3, tw * uy / 7.3).rgb, t3 = textureGrad(t_diff, vec3(u / 2.9 + 3.7, 11.0), ux / 2.9, uy / 2.9).rgb;
			float a = smoothstep(0.02, 0.12, pu);
			t = mix(t, t2, 0.35 + 0.4 * a);
			t = mix(t, t3 * vec3(1.15, 1.35, 1.6), smoothstep(0.46, 0.74, big + 0.3 * (mid - 0.5)) * 0.55);
			t *= mix(vec3(0.80, 0.92, 0.72), vec3(1.22, 1.14, 0.95), smoothstep(0.3, 0.7, fbm(u * 0.06 + 5.0)));
			t = mix(t, vec3(dot(t, vec3(0.33))), 0.10);
		}
		vec3 rel = t / AVG[ph];
		float fade = 1.0 - smoothstep(0.05, 0.5, pu);
		vec3 base = mix(hue * (ph == 8 ? 0.72 : 0.55), AVG[ph], own);
		vec3 was = c;
		c = base * mix(vec3(1.0), rel, mix(0.55, 1.0, fade));
		if (ph == 8) {                                   // render and paint: stains and rain marks of the walls stay, only softer
			c = hue * 0.70 * mix(vec3(1.0), rel, 0.55) * mix(0.90, 1.04, mid);
			if (!flat_) { c *= mix(1.0, 0.86, smoothstep(0.52, 0.8, fbm(vec2(u.x * 2.6, u.y * 0.16)))); }
			if (k == 13) { c *= mix(0.62, 1.0, smoothstep(0.0, 1.5, uv.y + mid * 0.7)); }
		}
		c *= mix(1.0, arm.r, 0.7 * fade);
		rough = clamp(arm.g, 0.25, 1.0);
		if (ph == 8) { rough = grey < 0.12 ? 0.45 : 0.85; }
		if (ph == 2) { rough = 0.9; spec = 0.2; }
		if (ph == 0 || ph == 1 || ph == 6 || ph == 9) {              // here and there still damp
			float pool = fbm(u * 0.17 + 3.0) + 0.10 * (mid - 0.5);
			wet = smoothstep(0.60, 0.66, pool) * 0.8;
			float damp = smoothstep(0.44, 0.62, pool);
			c *= mix(1.0, 0.62, damp);
			rough = mix(mix(rough, rough * 0.6, damp), 0.05, wet);
		}
		pno = (ph == 8 ? 0.45 : 1.0) * (1.0 - wet) * (1.0 - smoothstep(0.02, 0.35, pu));
		bump = 0.0;
	}
	c = mix(c, vec3(0.018, 0.016, 0.015), ink * near * 0.55);
	// relief
	float e = clamp(pu * 1.2, 0.004, 0.08);
	bump *= 1.0 - smoothstep(0.03, 0.16, pu) * (leaf > 0.5 ? 0.3 : 1.0);
#ifdef LITE
	bump *= 1.0 - smoothstep(0.012, 0.035, pu);          // weaker graphics: relief only close by
#endif
#ifdef FLATLIT
	bump = 0.0;
#endif
	if (pno > 0.01) {
		float det = gx.x * gy.y - gx.y * gy.x;
		if (abs(det) > 1e-12) {
			vec3 t = (vx * gy.y - vy * gx.y) / det, b = (vy * gx.x - vx * gy.x) / det;
			float lt = length(t), lb = length(b);
			vec3 nn = NORMAL * max(pn.z, 0.2) + (t / max(lt, 1e-4) * pn.x + b / max(lb, 1e-4) * pn.y) * pno;
			float ln = length(nn);
			if (ln > 0.05 && ln < 10.0 && lt < 50.0 && lb < 50.0) { NORMAL = nn / ln; }
		}
	}
	if (bump > 0.01) {
		float h = height(k, u, leaf), hx = height(k, u + vec2(e, 0.0), leaf), hy = height(k, u + vec2(0.0, e), leaf);
		float det = ux.x * uy.y - ux.y * uy.x;
		if (abs(det) > 1e-12) {
			vec3 t = (vx * uy.y - vy * ux.y) / det, b = (vy * ux.x - vx * uy.x) / det;
			vec3 g = t * (hx - h) / e + b * (hy - h) / e;
			g *= min(1.0, 1.6 / max(length(g), 0.001));
			vec3 nn = normalize(NORMAL - g * bump);
			NORMAL = FRONT_FACING ? nn : normalize(NORMAL + g * bump);
		}
		ao = leaf > 0.5 ? mix(0.55, 1.0, smoothstep(0.05, 0.4, h)) : 1.0;
	}
	if (leaf > 0.5 && !flat_ || leaf > 0.5) {            // ragged edges of the crowns
		float rim = abs(dot(normalize(v_wn), normalize(CAMERA_POSITION_WORLD - v_world)));
		if (rim < 0.42 * noise(u * 9.0) * (1.0 - smoothstep(0.08, 0.3, pu))) { gone = true; }
	}
	for (int i = 0; i < 12; i++) {
		if (hide_s[i].w > 0.5) {
			vec3 q = v_world - hide_c[i].xyz;
			float cs = cos(hide_c[i].w), sn = sin(hide_c[i].w);
			q = abs(vec3(q.x * cs - q.z * sn, q.y, q.x * sn + q.z * cs));
			if (all(lessThan(q, hide_s[i].xyz * 0.5))) { gone = true; }
		}
	}
	if (plain && COLOR.g > COLOR.r * 1.15 && COLOR.g > COLOR.b * 2.15 && COLOR.g < 0.53 && distance(v_world.xz, clear_c.xy) < clear_c.z && distance(COLOR.rgb, vec3(0.106, 0.258, 0.052)) > 0.012) { gone = true; }
	if (gone) { discard; }
#ifdef FLATLIT
	{                                                    // no light passes at all: sun, sky and the mirror of puddles and glass right here
		vec3 n = normalize(v_wn) * (FRONT_FACING ? 1.0 : -1.0);
		c *= vec3(0.62, 0.72, 0.90) * (0.62 + 0.38 * n.y) * 1.25 + vec3(1.0, 0.87, 0.70) * 2.5 * max(dot(n, sun_d), 0.0);
		if (rough < 0.4) {
			vec3 v = normalize(v_world - CAMERA_POSITION_WORLD);
			vec3 r = reflect(v, n);
			float f = (0.04 + 0.96 * pow(1.0 - max(-dot(v, n), 0.0), 5.0)) * (1.0 - rough * 2.4);
			float cl = texture(nt, r.xz / (abs(r.y) + 0.15) * 0.05).g;
			c = mix(c, mix(vec3(0.30, 0.42, 0.62), vec3(0.85, 0.84, 0.82), smoothstep(0.42, 0.66, cl)), clamp(f * 1.3 + (glass_ > 0.5 ? 0.12 : 0.0), 0.0, 0.85));
		}
	}
#endif
	ALBEDO = clamp(c, vec3(0.0), vec3(0.92));
	if (any(isnan(NORMAL)) || dot(NORMAL, NORMAL) < 0.1) { NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz); }
	if (k != 13 && v_two > 0.5) { EMISSION = c * 0.8; }
	ROUGHNESS = rough;
	SPECULAR = spec;
	AO = ao;
	AO_LIGHT_AFFECT = 0.4;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
}
