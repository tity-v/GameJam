shader_type canvas_item;

varying vec2 world_px;

void vertex() {
	world_px = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

float hash21(vec2 cell) {
	return fract(sin(dot(cell, vec2(27.13, 61.97))) * 4375.17);
}

float smooth_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float macro_patch(vec2 ap, vec2 seed) {
	return smooth_noise(ap / 160.0 + seed) * 0.72 + smooth_noise(ap / 80.0 + seed * 1.7) * 0.28;
}

vec3 map_shell_ch3(float lum) {
	// 保留温润外亮棱并温和越过 0.40 触发微光，黑幕外区域由 blackout.gd 严格归零
	if (lum < 0.20) { return vec3(0.027, 0.059, 0.063); } // #070f10
	if (lum < 0.30) { return vec3(0.059, 0.114, 0.114); } // #0f1d1d
	if (lum < 0.50) { return vec3(0.122, 0.212, 0.196); } // #1f3632
	if (lum < 0.68) { return vec3(0.205, 0.318, 0.285); } // #345149
	if (lum < 0.82) { return vec3(0.335, 0.448, 0.398); } // #557265 (温和越过 0.40)
	return vec3(0.435, 0.535, 0.472);                     // #6f8878
}

void fragment() {
	vec4 tile = texture(TEXTURE, UV);
	float lum = tile.r;
	bool is_field = lum > 73.0 / 255.0 && lum < 92.0 / 255.0;
	float detail_mod = lum < 82.0 / 255.0 ? 0.95 : 1.0;

	vec2 ap = floor(world_px * 0.5);
	bool is_special = macro_patch(ap, vec2(5.3, 11.7)) > 0.67;

	vec3 color;
	if (!is_field) {
		color = map_shell_ch3(lum);
	} else {
		vec3 base = vec3(0.074, 0.142, 0.132); // 略微压暗 ~12%
		if (!is_special) {
			// 约 78% 第三章通用暗青砌块 (24x12)
			float row = floor(ap.y / 12.0);
			vec2 bpos = ap + vec2(mod(row, 2.0) * 12.0, 0.0);
			vec2 cell = floor(bpos / vec2(24.0, 12.0));
			vec2 loc = mod(bpos, vec2(24.0, 12.0));
			float age = hash21(cell + vec2(13.0, 2.0));
			color = base + (age - 0.5) * 0.011;
			if (loc.x < 1.0 || loc.y >= 11.0) {
				color *= 0.925;
			} else if (loc.y < 1.0) {
				color *= 1.02;
			}
		} else {
			// 约 22% 成片神庙石板 (24x24 大尺度，仅少数留淡单框与微青铜印)
			vec2 cell = floor(ap / 24.0);
			vec2 loc = mod(ap, 24.0);
			float age = hash21(cell);
			color = base * 0.97 + (age - 0.5) * 0.011;
			if (loc.x < 1.0 || loc.y >= 23.0) {
				color *= 0.92;
			} else if (loc.y < 1.0) {
				color *= 1.02;
			}
			if (age > 0.68) {
				bool ring = (loc.x >= 5.0 && loc.x <= 18.0 && loc.y >= 5.0 && loc.y <= 18.0)
					&& (loc.x == 5.0 || loc.x == 18.0 || loc.y == 5.0 || loc.y == 18.0);
				if (ring) {
					color *= 0.94;
				} else if (age > 0.85 && loc.x >= 11.0 && loc.x <= 12.0 && loc.y >= 11.0 && loc.y <= 12.0) {
					color = mix(color, vec3(0.205, 0.195, 0.135), 0.28);
				}
			}
		}
		color *= detail_mod;
	}

	COLOR = vec4(color, tile.a);
}
