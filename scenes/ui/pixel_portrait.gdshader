shader_type canvas_item;
// 头像像素化：按 cell_px 屏幕像素一格降采样（格内 3x3 平均），轻度色阶量化。
// bob：整格竖向偏移（说话时上下跳）；flash：换表情时的白闪。

uniform float cell_px = 3.0;
uniform vec2 rect_size = vec2(144.0, 144.0);
uniform float bob = 0.0;
uniform float flash = 0.0;
uniform float levels = 20.0;

varying vec4 v_mod;

void vertex() {
	v_mod = COLOR;
}

void fragment() {
	vec2 cells = max(floor(rect_size / cell_px), vec2(1.0));
	vec2 uv = UV;
	uv.y += bob / cells.y;
	vec2 c = floor(uv * cells);
	vec4 acc = vec4(0.0);
	for (int i = 0; i < 3; i++) {
		for (int j = 0; j < 3; j++) {
			vec2 p = (c + (vec2(float(i), float(j)) + 0.5) / 3.0) / cells;
			acc += texture(TEXTURE, clamp(p, vec2(0.0), vec2(1.0)));
		}
	}
	acc /= 9.0;
	acc.rgb = floor(acc.rgb * levels + 0.5) / levels;
	acc.rgb = mix(acc.rgb, vec3(0.86, 0.92, 1.0), flash);
	COLOR = acc * v_mod;
}
