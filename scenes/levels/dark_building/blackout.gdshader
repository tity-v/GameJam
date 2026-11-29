shader_type canvas_item;

uniform vec4 sources[32];
uniform int count = 0;
uniform int primary_count = 32;
uniform float faint_reveal_cap : hint_range(0.0, 1.0) = 0.12;
uniform float drift = 0.0;
// 由内向外衰减曲线。1.0 = 线性（原行为）；越大中心越保、外圈越早暗。
uniform float falloff = 1.0;

// 局部黑暗区（如 4-2）的暴露边界距离场，让黑暗外轮廓使用与光圈一致的手绘笔触羽化，消灭生硬直角切边。
uniform sampler2D edge_mask : filter_linear, repeat_disable;
uniform vec4 mask_rect = vec4(0.0, 0.0, 1.0, 1.0);
uniform bool has_edge_mask = false;

varying vec2 location;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float brush_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 t = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), t.x),
		mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0)), t.x), t.y);
}

void vertex() {
	location = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

float reveal_brush(float opening, float detail) {
	float t = opening + opening * (1.0 - opening) * detail;
	return 0.24 * smoothstep(0.08, 0.17, t)
		+ 0.40 * smoothstep(0.32, 0.43, t) + 0.36 * smoothstep(0.65, 0.83, t);
}

void fragment() {
	float opening = 0.0;
	float faint_opening = 0.0;
	for (int i = 0; i < count; i++) {
		vec4 s = sources[i];
		float raw = clamp((s.w - distance(location, s.xy)) / max(0.01, s.w - s.z), 0.0, 1.0);
		float strength = pow(raw, falloff);
		if (i < primary_count) {
			opening = max(opening, strength);
		} else {
			faint_opening = max(faint_opening, strength);
		}
	}

	float edge_opening = 0.0;
	if (has_edge_mask) {
		vec2 muv = (location - mask_rect.xy) / max(mask_rect.zw, vec2(1.0));
		float inward = texture(edge_mask, clamp(muv, vec2(0.0), vec2(1.0))).r;
		edge_opening = clamp(1.0 - inward, 0.0, 1.0);
	}

	float combined = max(opening, edge_opening);
	vec3 paint = vec3(0.0);
	float coverage = 1.0 - combined;
	if ((combined > 0.0 || faint_opening > 0.0) && combined < 1.0) {
		// 大笔块决定轮廓，斜向窄笔束和刷毛只在过渡带内留痕。
		vec2 p = location + vec2(sin(drift * 0.55), cos(drift * 0.39)) * 2.0;
		vec2 brush = vec2(dot(p, vec2(0.91, -0.41)), dot(p, vec2(0.41, 0.91)));
		float patch = brush_noise(p / 28.0);
		float stroke = brush_noise(brush / vec2(24.0, 3.4));
		float hair = brush_noise(brush / vec2(13.0, 1.3));
		float detail = (patch - 0.5) * 1.9 + (stroke - 0.5) * 1.35 + (hair - 0.5) * 0.45;
		float reveal = max(reveal_brush(combined, detail),
			reveal_brush(faint_opening, detail) * faint_reveal_cap);
		coverage = 1.0 - reveal;

		// 黑暗边缘的光照过渡晕边（光圈边缘与局部黑暗洞口边缘共用同一套手绘笔触语言）：
		float rim_band = sin(3.14159 * reveal);
		float inner_kiss = smoothstep(0.28, 0.92, reveal) * (1.0 - smoothstep(0.86, 1.0, reveal));
		float outer_mist = smoothstep(0.02, 0.48, reveal) * (1.0 - smoothstep(0.45, 0.85, reveal));
		float shimmer = 0.88 + 0.12 * sin(drift * 2.4 + patch * 6.28318);
		vec3 cool_edge = vec3(0.11, 0.19, 0.20) * (0.45 + 0.55 * stroke);
		vec3 warm_rim = vec3(0.56, 0.39, 0.22) * (0.55 + 0.45 * stroke);
		float light_weight = smoothstep(0.02, 0.22, opening);
		float boundary_weight = smoothstep(0.02, 0.25, edge_opening) * 0.45;
		paint = (cool_edge * (0.65 * rim_band + 0.75 * outer_mist)
			+ warm_rim * inner_kiss * (0.85 * light_weight + boundary_weight)) * shimmer;
		coverage = clamp(coverage + inner_kiss * 0.12 * max(light_weight, boundary_weight), 0.0, 1.0);
	}
	COLOR = vec4(paint, coverage);
}
