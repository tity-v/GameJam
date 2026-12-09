shader_type canvas_item;
// 章节背景转面：新一章的天空沿转动方向像素擦入。
// 擦除边缘每行错开 0~3 格，边带里再按格随机点亮，形成参差的像素边，而不是半透明叠化。

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform float reveal = 1.0;
uniform float direction = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec4 c = textureLod(screen_tex, SCREEN_UV, 0.0);
	if (c.a > 0.0001) {
		c.rgb /= c.a;
	}
	if (reveal < 0.999) {
		vec2 px = floor(FRAGCOORD.xy);
		float x = direction > 0.0 ? 1.0 - SCREEN_UV.x : SCREEN_UV.x;
		float row = floor(hash(vec2(floor(px.y / 2.0), 3.7)) * 4.0) / 80.0;
		float edge = reveal * 1.25 - 0.09;
		float band = (edge - (x + row)) / 0.09;
		if (band < 0.0 || (band < 1.0 && hash(px) > band)) {
			discard;
		}
	}
	COLOR = c;
}
