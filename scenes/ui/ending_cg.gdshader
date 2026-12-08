shader_type canvas_item;
// 终章 CG：模糊 + 淡入。blur_uv 从 0.012 动画到 0，fade 从 0 到 1。

uniform float blur_uv = 0.0;
uniform float fade = 1.0;

void fragment() {
	vec4 acc = vec4(0.0);
	float total = 0.0;
	for (int i = -2; i <= 2; i++) {
		for (int j = -2; j <= 2; j++) {
			vec2 off = vec2(float(i), float(j)) * blur_uv;
			float w = 1.0 - (abs(float(i)) + abs(float(j))) * 0.12;
			acc += texture(TEXTURE, UV + off) * w;
			total += w;
		}
	}
	acc /= max(total, 0.0001);
	COLOR = vec4(acc.rgb, acc.a * fade);
}
