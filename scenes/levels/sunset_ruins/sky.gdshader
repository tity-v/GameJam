shader_type canvas_item;
render_mode unshaded;
uniform float stage : hint_range(0.0, 1.0) = 0.0;
uniform vec2 sun_offset = vec2(0.0, 0.0);
uniform vec2 cam_origin = vec2(0.0, 0.0);
uniform float world_space = 0.0;
varying vec2 room_position;

void vertex() {
	room_position = VERTEX;
}

float ridge(float x) {
	return abs(fract(x) * 2.0 - 1.0);
}

float hash11(float p) {
	return fract(sin(p * 127.1) * 43758.5453);
}

void fragment() {
	vec2 view_pos = world_space > 0.5 ? (room_position - cam_origin) : room_position;
	vec2 p = floor(view_pos / 2.0) * 2.0;
	vec2 sun_shift = floor(cam_origin * vec2(0.03, 0.02) / 2.0) * 2.0;
	vec2 sun = vec2(836.0 + stage * 46.0, 448.0 - stage * 275.0) + sun_offset - sun_shift;
	float height = clamp(p.y / 560.0, 0.0, 1.0);

	vec3 zenith = mix(vec3(0.16, 0.19, 0.34), vec3(0.21, 0.22, 0.38), stage);
	vec3 mid_sky = mix(vec3(0.58, 0.36, 0.48), vec3(0.76, 0.44, 0.49), stage);
	vec3 horizon = mix(vec3(0.95, 0.65, 0.46), vec3(1.0, 0.75, 0.48), stage);
	vec3 sky = mix(zenith, mid_sky, smoothstep(0.0, 0.56, height));
	sky = mix(sky, horizon, smoothstep(0.42, 1.0, height + stage * 0.14));

	float radius = length(p - sun);
	sky += vec3(0.18, 0.10, 0.04) * exp(-radius / 165.0);
	sky += vec3(0.22, 0.15, 0.06) * exp(-radius / 62.0);
	if (radius < 34.0) {
		sky = mix(sky, vec3(1.0, 0.87, 0.62), smoothstep(34.0, 29.0, radius) * 0.55);
	}
	if (radius < 28.0) {
		sky = vec3(1.0, 0.91, 0.70);
	}

	vec2 p_star = floor((view_pos + cam_origin * vec2(0.04, 0.02)) / 2.0) * 2.0;
	if (p_star.y < 190.0) {
		vec2 cell = floor(p_star / 24.0);
		float s = hash11(cell.x * 19.3 + cell.y * 57.7);
		if (s > 0.975) {
			vec2 lp = mod(p_star, 24.0) - vec2(10.0, 10.0);
			if (abs(lp.x) < 2.0 && abs(lp.y) < 2.0) {
				float fade_star = (1.0 - smoothstep(40.0, 190.0, p_star.y)) * (0.45 + 0.35 * sin(TIME * 1.4 + s * 40.0));
				sky = mix(sky, vec3(0.95, 0.92, 0.98), fade_star * 0.55);
			}
		}
	}

	vec2 p_cloud_hi = floor((view_pos + cam_origin * vec2(0.06, 0.03)) / 2.0) * 2.0;
	float drift_hi = floor(TIME * 2.2) * 2.0;
	float cx1 = p_cloud_hi.x + drift_hi;
	float cloud_hi = sin(cx1 * 0.011 + p_cloud_hi.y * 0.014) + sin(cx1 * 0.027 - p_cloud_hi.y * 0.019) * 0.45;
	float band_hi = mod(p_cloud_hi.y + floor(cx1 / 74.0) * 2.0, 92.0);
	if (p_cloud_hi.y < 360.0 && cloud_hi > 0.34 && band_hi < 2.0 + cloud_hi * 4.5) {
		vec3 c_top = mix(vec3(0.74, 0.52, 0.62), vec3(0.99, 0.79, 0.65), smoothstep(60.0, 320.0, p_cloud_hi.y));
		sky = mix(sky, c_top, 0.36);
	}

	vec2 p_cloud_lo = floor((view_pos + cam_origin * vec2(0.10, 0.05)) / 2.0) * 2.0;
	float drift_lo = floor(TIME * 4.0) * 2.0;
	float cx2 = p_cloud_lo.x + drift_lo + 140.0;
	float cloud_lo = sin(cx2 * 0.0085 - p_cloud_lo.y * 0.010) + cos(cx2 * 0.021 + p_cloud_lo.y * 0.015) * 0.5;
	float band_lo = mod(p_cloud_lo.y + 34.0 + floor(cx2 / 58.0) * 2.0, 118.0);
	if (p_cloud_lo.y > 120.0 && p_cloud_lo.y < 430.0 && cloud_lo > 0.42 && band_lo < 4.0 + cloud_lo * 5.5) {
		float under = step(2.0 + cloud_lo * 3.5, band_lo);
		vec3 c_col = mix(vec3(0.88, 0.64, 0.64), vec3(1.0, 0.85, 0.64), under * 0.75 + exp(-radius / 260.0) * 0.35);
		sky = mix(sky, c_col, 0.44);
	}

	vec2 p_far = floor((view_pos + cam_origin * vec2(0.16, 0.08)) / 2.0) * 2.0;
	float x_far = p_far.x + stage * 44.0;
	float far_ridge = 344.0 + ridge(x_far / 460.0) * 86.0 + ridge(x_far / 168.0) * 24.0 + ridge(x_far / 72.0) * 8.0;
	if (p_far.y > far_ridge) {
		float valley_mist = smoothstep(far_ridge, far_ridge + 140.0, p_far.y);
		vec3 far_col = mix(vec3(0.54, 0.39, 0.50), vec3(0.75, 0.54, 0.55), valley_mist * 0.55);
		float crest = 1.0 - smoothstep(0.0, 6.0, p_far.y - far_ridge);
		far_col = mix(far_col, vec3(0.98, 0.76, 0.60), crest * (0.45 + 0.35 * exp(-abs(p.x - sun.x) / 360.0)));
		sky = far_col;
	}

	vec2 p_near = floor((view_pos + cam_origin * vec2(0.26, 0.13)) / 2.0) * 2.0;
	float x_near = p_near.x + stage * 44.0;
	float near_ridge = 428.0 + ridge(x_near / 350.0) * 68.0 + ridge(x_near / 98.0) * 18.0 + ridge(x_near / 44.0) * 5.0;
	if (p_near.y > near_ridge) {
		float near_mist = smoothstep(near_ridge, near_ridge + 120.0, p_near.y);
		vec3 near_col = mix(vec3(0.35, 0.30, 0.44), vec3(0.50, 0.39, 0.48), near_mist * 0.48);
		float crest = 1.0 - smoothstep(0.0, 4.0, p_near.y - near_ridge);
		near_col = mix(near_col, vec3(0.84, 0.56, 0.54), crest * (0.38 + 0.30 * exp(-abs(p.x - sun.x) / 320.0)));
		sky = near_col;
	}

	vec2 p_ruin = floor((view_pos + cam_origin * vec2(0.38, 0.18)) / 2.0) * 2.0;
	float x_ruin = p_ruin.x + stage * 44.0;
	float block = floor(x_ruin / 52.0);
	float bh = hash11(block * 3.7);
	float spire = step(0.76, bh) * step(10.0, mod(x_ruin, 52.0)) * step(mod(x_ruin, 52.0), 34.0) * 28.0;
	float roof = 524.0 + 36.0 * sin(block * 17.0) + step(40.0, mod(x_ruin, 52.0)) * 12.0 - spire;
	if (p_ruin.y >= roof) {
		float base_haze = smoothstep(roof, 704.0, p_ruin.y);
		vec3 ruin_col = mix(vec3(0.22, 0.22, 0.33), vec3(0.31, 0.27, 0.38), base_haze * 0.45);
		if (p_ruin.y < roof + 2.0) {
			ruin_col = mix(ruin_col, vec3(0.68, 0.48, 0.50), 0.32);
		}
		float wx = floor(mod(x_ruin, 52.0) / 10.0);
		float wy = floor((p_ruin.y - roof) / 18.0);
		if (mod(x_ruin, 10.0) >= 3.0 && mod(x_ruin, 10.0) < 7.0 && mod(p_ruin.y - roof, 18.0) >= 5.0 && mod(p_ruin.y - roof, 18.0) < 11.0) {
			if (hash11(block * 31.0 + wx * 7.0 + wy * 13.0) > 0.72) {
				ruin_col = mix(ruin_col, vec3(0.66, 0.46, 0.48), 0.42);
			}
		}
		sky = ruin_col;
	}

	COLOR = vec4(sky, 1.0);
}
