shader_type canvas_item;
render_mode unshaded;

uniform float alpha : hint_range(0.0, 1.0) = 1.0;
uniform float sweep : hint_range(0.0, 1.0) = 1.0;
uniform float motion = 1.0;
uniform vec3 accent_tint = vec3(0.65, 0.79, 0.76);
uniform float hour_angle = 0.0;
uniform float minute_angle = 0.0;
uniform float trail_minute_angle = 0.0;
uniform float trail_hour_angle = 0.0;
uniform float arrive_ripple : hint_range(0.0, 1.0) = 0.0;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0)), f.x), f.y);
}

float chalk_brush(vec2 uv) {
	vec2 rot = vec2(uv.x * 0.86 - uv.y * 0.51, uv.x * 0.51 + uv.y * 0.86);
	float broad = vnoise(rot * vec2(7.0, 26.0));
	float fine = vnoise(rot * vec2(18.0, 72.0));
	float paper = vnoise(uv * 55.0);
	return broad * 0.52 + fine * 0.30 + paper * 0.18;
}

float hand_stroke(vec2 p, float ang, float back_len, float front_len, float half_w, float rough) {
	vec2 dir = vec2(cos(ang), sin(ang));
	vec2 perp = vec2(-dir.y, dir.x);
	float along = dot(p, dir);
	float across = dot(p, perp);
	float t = clamp((along + back_len) / max(0.001, back_len + front_len), 0.0, 1.0);
	float w = half_w * mix(1.05, 0.62, t);
	float jitter = (rough - 0.5) * 0.0045;
	float m_along = smoothstep(-back_len - 0.006, -back_len + 0.004, along)
		* (1.0 - smoothstep(front_len - 0.007, front_len + 0.005, along));
	float m_across = 1.0 - smoothstep(w - 0.003, w + 0.004, abs(across + jitter));
	return m_along * m_across;
}

void fragment() {
	vec2 p = UV - 0.5;
	float dist = length(p);
	float ang = atan(p.y, p.x);

	float phase = TIME * 0.45;
	vec2 drift = vec2(sin(phase + UV.y * 6.0), cos(phase * 0.8 + UV.x * 6.0));
	vec2 uv_b = UV + motion * drift * 0.0025;

	float brush = chalk_brush(uv_b);
	float ring_wobble = (vnoise(vec2(cos(ang) * 2.6 + 4.1, sin(ang) * 2.6 + 1.7)) - 0.5) * 0.022;
	float dry_edge = (vnoise(vec2(ang * 9.0, dist * 24.0)) - 0.5) * 0.016;
	float r_eff = dist + ring_wobble;

	float order = clamp(dist * 1.5 + brush * 0.35, 0.0, 1.0);
	float age = sweep * 1.24 - 0.10 - order;
	float coat = smoothstep(-0.09, 0.09, age);

	float disc_r = 0.345 + dry_edge * 0.9;
	float disc_mask = 1.0 - smoothstep(disc_r - 0.014, disc_r + 0.018, r_eff);
	vec3 slate_base = mix(vec3(0.17, 0.21, 0.24), vec3(0.27, 0.32, 0.36), brush);
	slate_base = mix(slate_base, slate_base * mix(vec3(0.92, 0.95, 1.0), accent_tint * 1.15, 0.38), 0.28);

	float ring_dist = abs(r_eff - 0.342);
	float ring_thick = 0.0085 + (brush - 0.5) * 0.004;
	float ring_break = smoothstep(0.18, 0.42, brush);
	float ring_mask = (1.0 - smoothstep(ring_thick - 0.003, ring_thick + 0.005, ring_dist)) * (0.58 + 0.42 * ring_break);

	float sector = mod(ang + 3.14159265 + 0.2617994, 0.5235988) - 0.2617994;
	int tick_idx = int(floor(mod(ang + 3.14159265 + 0.2617994, 6.2831853) / 0.5235988));
	bool major = (tick_idx % 3) == 0;
	float tick_in = major ? 0.258 : 0.282;
	float tick_out = 0.312;
	float tick_w = (major ? 0.0055 : 0.0035) / max(0.15, dist);
	float tick_ang_m = 1.0 - smoothstep(tick_w * 0.5, tick_w * 1.25, abs(sector + (brush - 0.5) * 0.012));
	float tick_rad_m = smoothstep(tick_in - 0.005, tick_in + 0.005, r_eff) * (1.0 - smoothstep(tick_out - 0.005, tick_out + 0.005, r_eff));
	float tick_mask = tick_ang_m * tick_rad_m * (major ? 0.78 : 0.36) * (0.72 + 0.28 * brush);

	float smear_mask = 0.0;
	float diff = minute_angle - trail_minute_angle;
	if (abs(diff) > 0.015) {
		float rel = mod(minute_angle - ang + 3.14159265, 6.2831853) - 3.14159265;
		float span = clamp(diff, 0.02, 4.2);
		if (rel >= 0.0 && rel <= span) {
			float fade_arc = pow(1.0 - rel / span, 1.5);
			float band = smoothstep(0.05, 0.09, dist) * (1.0 - smoothstep(0.23, 0.27, dist));
			smear_mask = fade_arc * band * (0.45 + 0.55 * brush) * 0.32;
		}
	}
	float ghost_m = hand_stroke(p, trail_minute_angle, 0.02, 0.245, 0.0075, brush) * 0.38;
	float ghost_h = hand_stroke(p, trail_hour_angle, 0.016, 0.160, 0.010, brush) * 0.30;

	float hour_m = hand_stroke(p, hour_angle, 0.024, 0.168, 0.011, brush);
	float min_m = hand_stroke(p, minute_angle, 0.030, 0.252, 0.0072, brush);
	float center_dot = 1.0 - smoothstep(0.014, 0.021, dist + (brush - 0.5) * 0.004);

	float ripple_m = 0.0;
	if (arrive_ripple > 0.005 && arrive_ripple < 0.995) {
		float rr = mix(0.34, 0.47, arrive_ripple);
		ripple_m = exp(-pow((r_eff - rr) / 0.012, 2.0)) * (1.0 - arrive_ripple) * (0.55 + 0.45 * brush) * 0.55;
	}

	vec3 chalk_white = vec3(0.84, 0.86, 0.85) * (0.90 + 0.14 * brush);
	vec3 chalk_accent = mix(vec3(0.70, 0.82, 0.80), accent_tint, 0.55) * (0.90 + 0.14 * brush);

	vec3 col = slate_base;
	col = mix(col, chalk_accent, smear_mask);
	col = mix(col, chalk_accent, clamp(ghost_m + ghost_h, 0.0, 0.48));
	col = mix(col, chalk_white, tick_mask * 0.82);
	col = mix(col, mix(chalk_white, chalk_accent, 0.35), ring_mask * 0.85);
	col = mix(col, chalk_white, hour_m * 0.92);
	col = mix(col, chalk_accent, min_m * 0.94);
	col = mix(col, chalk_white, center_dot * 0.92);
	col += chalk_accent * ripple_m;

	float shape_a = clamp(max(disc_mask * 0.86, max(ring_mask * 0.92, ripple_m)), 0.0, 1.0);
	COLOR = vec4(col, shape_a * coat * alpha);
}
