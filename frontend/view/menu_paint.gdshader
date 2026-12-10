shader_type canvas_item;
uniform float motion = 1.0;
uniform float sweep : hint_range(0.0, 1.0) = 1.0;
uniform float tab_stir = 0.0;

void fragment() {
	vec2 p = UV - 0.5;
	float time = TIME * motion;
	float grain = texture(TEXTURE, UV).r;
	vec2 drag = vec2(
		sin(p.y * 12.0 + time) + 0.48 * sin(p.y * 26.0 - time * 1.3),
		cos(p.x * 13.0 - time * 0.86) + 0.46 * sin(p.x * 25.0 + time * 1.44)
	);

	// 用同一笔触控制涂块边缘与内部起伏。
	vec2 bent = p + drag * (0.009 + motion * (0.012 + tab_stir * 0.013));
	const float radius = 0.138;
	vec2 corner = abs(bent) - vec2(0.423, 0.414) + radius;
	float front = length(max(corner, 0.0)) + min(max(corner.x, corner.y), 0.0) - radius;
	front += (grain - 0.105) * 0.065 + (1.0 - sweep) * 0.43;
	float pigment = 1.0 - smoothstep(-0.006, 0.008, front);
	float bristles = 1.0 - smoothstep(0.006, 0.033, front + (grain - 0.10) * 0.15);

	float moving_grain = texture(TEXTURE, UV + drag * 0.017).r;
	float body = clamp(grain * 1.35 + moving_grain * 1.35, 0.0, 1.0);
	vec3 color = mix(vec3(0.019, 0.022, 0.032), vec3(0.145, 0.153, 0.177), body);
	color += vec3(0.022, 0.027, 0.037) * smoothstep(-0.095, -0.008, front);
	COLOR = vec4(color, max(pigment, bristles * 0.38) * smoothstep(0.0, 0.12, sweep));
}
