shader_type canvas_item;
render_mode unshaded;
// 远景城市剪影（三层）。直接按背景视口的 320×176 像素格生成：
// 楼宽、楼顺、窗格都是整数像素，楼间留 1 格缝，窗是 1 格小方块。

uniform vec2 parallax;
uniform bool dusk = false;

float hash(float n) {
	return fract(sin(n * 127.1 + 13.7) * 43758.5453);
}

vec4 city_texel(vec2 q, float depth) {
	float width = 6.0 + depth * 4.0;
	float key = floor(q.x / width) + depth * 71.0;
	float dx = mod(q.x, width);
	float facade = hash(key + 9.0);
	float stagger = floor(hash(key) * (15.0 + depth * 5.0));
	float roof = (dusk ? 116.0 : 118.0) + depth * 21.0 - stagger;
	float penthouse = step(0.67, facade) * step(floor(width * 0.3), dx)
		* step(dx, floor(width * 0.65)) * (2.0 + depth);
	if (q.y < roof - penthouse || dx < 1.0) {
		return vec4(0.0);
	}
	vec3 day_color = mix(vec3(0.43, 0.51, 0.54), vec3(0.22, 0.31, 0.35), depth * 0.5);
	vec3 night_color = mix(vec3(0.60, 0.34, 0.45), vec3(0.105, 0.13, 0.21), depth * 0.5);
	vec3 ink = mix(day_color, night_color, float(dusk));
	ink += (facade - 0.5) * 0.035;
	// 楼顶亮边 1 格
	ink = mix(ink, ink * 1.12 + 0.02, step(q.y, roof - penthouse));
	vec2 w = mod(vec2(dx - 1.0, q.y - roof - 2.0), vec2(2.0, 2.0 + step(1.0, depth)));
	float window_mask = step(0.5, w.x) * step(w.y, 0.5)
		* step(2.0, dx) * step(dx, width - 2.0) * step(roof + 2.0, q.y);
	float seed = hash(key + floor(q.y / 3.0) * 7.0 + floor(dx / 2.0) * 53.0);
	bool lit = dusk && seed > 0.86;
	ink = mix(ink, lit ? vec3(0.84, 0.59, 0.43) : ink * 0.72, window_mask * (lit ? 0.9 : 0.54));
	float alpha = mix(0.52, 0.93, depth * 0.5);
	return vec4(ink * alpha, alpha);
}

vec4 sample_city(vec2 q, float depth) {
	// 移动时混合相邻像素的颜色与覆盖率，让楼边逐渐跨过像素格。
	vec2 cell = floor(q);
	vec2 weight = fract(q);
	vec4 top = mix(city_texel(cell, depth), city_texel(cell + vec2(1.0, 0.0), depth), weight.x);
	vec4 bottom = mix(city_texel(cell + vec2(0.0, 1.0), depth), city_texel(cell + vec2(1.0), depth), weight.x);
	return mix(top, bottom, weight.y);
}

void fragment() {
	vec2 pos = floor(UV * vec2(320.0, 176.0));
	vec4 painted = vec4(0.0);
	for (int i = 0; i < 3; i++) {
		float depth = float(i);
		vec4 layer = sample_city(pos + parallax * (0.06 + depth * 0.1), depth);
		painted = layer + painted * (1.0 - layer.a);
	}
	COLOR = vec4(painted.rgb / max(painted.a, 0.0001), painted.a);
}
