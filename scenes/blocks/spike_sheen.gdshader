shader_type canvas_item;

varying vec4 v_modulate;

float spike_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

void vertex() {
	v_modulate = COLOR;
}

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	if (base.a < 0.01) {
		COLOR = vec4(0.0);
	} else {
		vec2 tile_uv = fract(UV);
		float tooth_x = fract(tile_uv.x * 2.0);
		float v = tile_uv.y;

		float tip_sheen = (1.0 - smoothstep(0.0, 0.55, v)) * 0.11;
		float base_ao = smoothstep(0.68, 1.0, v) * 0.14;
		float bevel = (0.5 - tooth_x) * 0.09 * (1.0 - smoothstep(0.75, 1.0, v));
		float grain = (spike_hash(floor(UV * vec2(32.0, 16.0))) - 0.5) * 0.04;

		vec3 cool_tint = vec3(0.84, 0.90, 0.94);
		vec3 col = base.rgb * (1.0 - base_ao + bevel + grain) + cool_tint * tip_sheen;
		COLOR = vec4(clamp(col, vec3(0.0), vec3(1.0)), base.a) * v_modulate;
	}
}
