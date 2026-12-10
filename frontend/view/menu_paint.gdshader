shader_type canvas_item;
uniform float motion = 1.0;
uniform float sweep : hint_range(0.0, 1.0) = 1.0;
uniform sampler2D stroke_order : filter_linear, repeat_disable;
uniform vec3 cool_tint = vec3(0.76, 0.94, 1.08);
uniform float cool_mix : hint_range(0.0, 1.0) = 0.55;
uniform float tab_stir = 0.0;
uniform float roundness : hint_range(0.0, 0.3) = 0.18;

void fragment() {
	vec2 p = UV - 0.5;
	float phase = TIME * 0.52;
	vec2 drift = vec2(sin(phase + UV.y * 9.0), cos(phase * 0.81 + UV.x * 8.0));
	// 沿原贴图的笔触轻微牵动，沿用它的透明边和干笔纹理。
	vec2 ripple = vec2(sin(phase * 1.61 + UV.y * 21.0), cos(phase * 1.34 + UV.x * 18.0));
	vec2 uv = UV + motion * (drift * (0.011 + tab_stir * 0.003) + ripple * 0.002) * dot(p, p);
	vec4 ink = texture(TEXTURE, uv);
	float age = sweep * 1.18 - 0.09 - texture(stroke_order, uv).r;
	float coat = smoothstep(-0.078, 0.078, age);
	float wet = 1.0 - smoothstep(0.015, 0.080, age);

	float lum = dot(ink.rgb, vec3(0.299, 0.587, 0.114));
	vec3 cool_ink = vec3(lum) * cool_tint;
	vec3 rgb = mix(ink.rgb, cool_ink, cool_mix);
	float outer_mist = (1.0 - smoothstep(0.25, 0.92, ink.a)) * smoothstep(0.04, 0.30, ink.a);
	rgb += vec3(0.10, 0.17, 0.19) * outer_mist;
	rgb *= (1.0 + wet * 0.22);
	// 保留原贴图的干笔轮廓，只柔化离中心最远的四角。
	vec2 corner = max(abs(uv - 0.5) - vec2(0.492 - roundness), 0.0);
	float contour = 1.0 - smoothstep(roundness - 0.014, roundness + 0.027, length(corner));
	COLOR = vec4(rgb, ink.a * coat * contour);
}
