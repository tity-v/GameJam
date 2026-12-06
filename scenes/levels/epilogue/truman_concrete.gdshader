shader_type canvas_item;

varying vec2 world_px;

void vertex() {
	world_px = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

float variation(vec2 cell) {
	return fract(sin(dot(cell, vec2(23.13, 71.71))) * 4375.17);
}

// 底部与最新 Ch1 钢灰砖一致；基本看不到大楼后（climb >= 0.42）过渡为蓝天清朗蓝灰砖
vec3 map_shell_epilogue(float lum, float h) {
	vec3 ch1;
	if (lum < 0.20) { ch1 = vec3(0.137, 0.184, 0.220); }
	else if (lum < 0.30) { ch1 = vec3(0.188, 0.243, 0.282); }
	else if (lum < 0.50) { ch1 = vec3(0.302, 0.369, 0.412); }
	else if (lum < 0.68) { ch1 = vec3(0.420, 0.495, 0.540); }
	else if (lum < 0.82) { ch1 = vec3(0.665, 0.735, 0.760); }
	else { ch1 = vec3(0.790, 0.835, 0.840); }

	vec3 tru;
	if (lum < 0.20) { tru = vec3(0.196, 0.310, 0.396); }
	else if (lum < 0.30) { tru = vec3(0.263, 0.392, 0.486); }
	else if (lum < 0.50) { tru = vec3(0.380, 0.525, 0.620); }
	else if (lum < 0.68) { tru = vec3(0.495, 0.640, 0.730); }
	else if (lum < 0.82) { tru = vec3(0.730, 0.835, 0.890); }
	else { tru = vec3(0.875, 0.935, 0.960); }

	return mix(ch1, tru, h);
}

void fragment() {
	vec4 tile = texture(TEXTURE, UV);
	float lum = tile.r;
	bool is_field = lum > 73.0 / 255.0 && lum < 92.0 / 255.0;
	float detail_mod = lum < 82.0 / 255.0 ? 0.95 : 1.0;

	// world_px.y 从 +608 (底层) 到 -1696 (18级顶台，共2304px)
	float climb = clamp((608.0 - world_px.y) / 2304.0, 0.0, 1.0);
	float h_smooth = smoothstep(0.42, 0.94, climb);

	vec3 color;
	if (!is_field) {
		color = map_shell_epilogue(lum, h_smooth);
	} else {
		vec2 ap = floor(world_px * 0.5);
		float row = floor(ap.y / 12.0);
		vec2 bpos = ap + vec2(mod(row, 2.0) * 12.0, 0.0);
		vec2 cell = floor(bpos / vec2(24.0, 12.0));
		vec2 loc = mod(bpos, vec2(24.0, 12.0));
		float age = variation(cell);

		vec3 base_ch1 = vec3(0.220, 0.278, 0.318);
		vec3 base_tru = vec3(0.345, 0.478, 0.572);
		vec3 base = mix(base_ch1, base_tru, h_smooth);

		float age_amp = mix(0.012, 0.008, h_smooth);
		color = base + (age - 0.5) * age_amp;

		if (loc.x < 1.0 || loc.y >= 11.0) {
			color *= mix(0.925, 0.945, h_smooth);
		} else if (loc.y < 1.0) {
			color *= mix(1.02, 1.015, h_smooth);
		}
		color *= mix(detail_mod, 1.0, h_smooth * 0.4);
	}

	COLOR = vec4(color, tile.a);
}
