shader_type canvas_item;
// 章节选择背景的整屏像素后处理（挂在低分辨率 SubViewportContainer 上）。
// 与关卡天空（city_sky：4px 吸附、不做棋盘点阵）同一套规矩：
//   · 整像素：一格 = 低分辨率视口的 1 个像素（屏幕上 4×4）
//   · 色阶量化成干净的色带，不加抖动噪点
//   · 少量 1 格大小的漂浮尘粒，随章节换色/换方向

uniform float levels = 22.0;
uniform vec4 mote_color : source_color = vec4(0.86, 0.92, 1.0, 1.0);
uniform float mote_amount = 0.0;
uniform float mote_drift = 0.0;
uniform vec2 mote_shift = vec2(0.0);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// 一层尘粒：cell 格一颗，按 speed 漂移，横向按整格摆动
float motes(vec2 px, float cell, float speed, float density, float seed) {
	vec2 p = px + mote_shift * (cell / 24.0);
	p.y -= mote_drift * speed;
	vec2 id = floor(p / cell);
	float h = hash(id + seed);
	if (h > density) {
		return 0.0;
	}
	vec2 spot = floor(vec2(hash(id + seed + 3.1), hash(id + seed + 7.7)) * (cell - 2.0)) + 1.0;
	spot.x += floor(sin(TIME * (0.5 + h) + h * 40.0) * 1.5 + 0.5);
	vec2 local = floor(p - id * cell);
	float hit = step(abs(local.x - spot.x), 0.0) * step(abs(local.y - spot.y), 0.0);
	float twinkle = step(0.35, fract(TIME * (0.18 + h * 0.3) + h * 9.0));
	return hit * mix(0.45, 1.0, twinkle);
}

void fragment() {
	vec2 res = vec2(textureSize(TEXTURE, 0));
	vec2 px = floor(UV * res);
	vec3 c = texture(TEXTURE, (px + 0.5) / res).rgb;
	if (mote_amount > 0.0) {
		float far = motes(px, 18.0, 2.2, 0.55 * mote_amount, 1.0);
		float near = motes(px, 31.0, 4.6, 0.38 * mote_amount, 9.0);
		c = mix(c, mote_color.rgb, far * 0.42 + near * 0.78);
	}
	c = floor(c * levels + 0.5) / levels;
	COLOR = vec4(c, 1.0);
}
