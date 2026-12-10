shader_type canvas_item;
render_mode unshaded;

// 第一章背景墙：把 32px 纯色底图换成 64x64「四大格一块」大砖。
// 只有精确命中 7 个墙面 fill 色的像素才会被砖纹替换，结构细节（腰线/壁柱/
// 顶梁/断面/钢筋/剥落小砖/外露收边）保持图集原色不动。

uniform sampler2D brick_tex : filter_nearest, repeat_enable;
uniform float brick_size : hint_range(16.0, 256.0) = 64.0;
uniform vec2 brick_origin = vec2(0.0, 0.0);
uniform vec3 base_fill : source_color = vec3(0.556863, 0.623529, 0.666667); // #8e9faa
uniform float match_epsilon = 0.002;

varying vec2 room_position;
varying vec4 v_modulate;

bool near_color(vec3 a, vec3 b, float eps) {
	return max(max(abs(a.r - b.r), abs(a.g - b.g)), abs(a.b - b.b)) <= eps;
}

bool is_wall_fill(vec3 c) {
	return near_color(c, vec3(142.0, 159.0, 170.0) / 255.0, match_epsilon)  // 8e9faa 主墙
		|| near_color(c, vec3(120.0, 140.0, 152.0) / 255.0, match_epsilon)  // 788c98 墙裙
		|| near_color(c, vec3(113.0, 133.0, 145.0) / 255.0, match_epsilon)  // 718591 墙根
		|| near_color(c, vec3(135.0, 153.0, 164.0) / 255.0, match_epsilon)  // 8799a4 壁柱正面
		|| near_color(c, vec3(126.0, 145.0, 157.0) / 255.0, match_epsilon)  // 7e919d 壁柱暗面
		|| near_color(c, vec3(118.0, 137.0, 149.0) / 255.0, match_epsilon)  // 768995 顶梁梁体
		|| near_color(c, vec3(130.0, 148.0, 160.0) / 255.0, match_epsilon); // 8294a0 墙裙凸壁
}

void vertex() {
	// canvas_item 的 fragment 阶段 COLOR 已经乘过 TEXTURE，所以调制色必须在顶点阶段先存下来。
	v_modulate = COLOR;
	room_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec4 tile = texture(TEXTURE, UV);
	vec3 out_rgb = tile.rgb;

	if (tile.a > 0.99 && is_wall_fill(tile.rgb)) {
		vec2 p = floor(room_position + brick_origin);
		vec2 local = mod(p, vec2(brick_size));
		vec2 brick_uv = (local + vec2(0.5)) / brick_size;
		vec3 brick = texture(brick_tex, brick_uv).rgb;
		// 用大砖的相对明暗叠在各自底色上：墙裙比主墙深、壁柱比主墙亮，全部保留。
		out_rgb = clamp(tile.rgb + (brick - base_fill), 0.0, 1.0);
	}

	COLOR = vec4(out_rgb, tile.a) * v_modulate;
}
