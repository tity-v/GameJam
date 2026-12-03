shader_type canvas_item;
render_mode unshaded;
// 章节氛围与光照层：叠在房间画面最上层、所有 CanvasLayer（HUD/暂停）下方。
// 效果：
//   1. 双环柔光泛光（灯、窗、星、日轮、传送门、出口光晕）
//   2. 轻微大气景深雾与斜向体积光束（缓慢呼吸、按亮度加权，不破坏第三章纯黑）
//   3. 分区冷暖调色（暗部偏石板蓝/紫、亮部偏手绘米白/暖金）
//   4. 暗角与主菜单同源的水彩纸纹
// 所有加法项对纯黑像素（lum == 0）归零，严格守住第三章「真黑」。

uniform sampler2D screen : hint_screen_texture, filter_linear, repeat_disable;

uniform vec3 shadow_tint = vec3(1.0);
uniform vec3 highlight_tint = vec3(1.0);
uniform float saturation = 1.0;
uniform float contrast = 1.0;

// 主环境光源（窗光 / 月光 / 夕照）
uniform vec3 light_color = vec3(1.0, 0.9, 0.7);
uniform vec2 light_origin = vec2(0.15, -0.1);
uniform float light_strength = 0.0;
uniform float light_radius = 1.0;

// 体积斜光束（丁达尔窗光 / 月光柱 / 夕阳光束）
uniform vec3 ray_color = vec3(1.0, 0.94, 0.82);
uniform float ray_strength = 0.0;
uniform float ray_angle = 0.55;
uniform float ray_density = 5.5;
uniform vec2 parallax_shift = vec2(0.0);

// 柔光泛光
uniform vec3 glow_color = vec3(1.0);
uniform float glow_threshold = 0.65;
uniform float glow_strength = 0.0;
uniform float glow_radius = 6.0;

// 空气底雾（蔚蓝式的低处薄霭，仅作用于非纯黑区域）
uniform vec3 mist_color = vec3(0.55, 0.65, 0.72);
uniform float mist_strength = 0.0;

// 暗角与手绘纸纹
uniform float vignette = 0.25;
uniform vec3 vignette_color = vec3(0.0);
uniform float grain = 0.012;
uniform float paper = 0.045;

float hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float value_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 t = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(hash(cell), hash(cell + vec2(1.0, 0.0)), t.x),
		mix(hash(cell + vec2(0.0, 1.0)), hash(cell + vec2(1.0)), t.x), t.y);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec3 base = texture(screen, uv).rgb;
	vec3 c = base;
	float base_lum = dot(base, vec3(0.299, 0.587, 0.114));
	// 严格保护第三章纯黑（黑幕外 pixel 亮度为 0 时不抬黑）。
	float lit_mask = smoothstep(0.004, 0.035, base_lum);

	// 1. 双环柔和泛光：内圈勾边，外圈弥散。
	if (glow_strength > 0.0) {
		vec3 acc = vec3(0.0);
		for (int i = 0; i < 12; i++) {
			float a = float(i) * 0.5235988 + 0.22;
			vec2 d = vec2(cos(a), sin(a)) * SCREEN_PIXEL_SIZE * glow_radius;
			vec3 s1 = max(texture(screen, uv + d).rgb - glow_threshold, vec3(0.0));
			vec3 s2 = max(texture(screen, uv + d * 2.5).rgb - glow_threshold, vec3(0.0));
			acc += s1 + s2 * 0.65;
		}
		// 黑幕区域外圈仍允许微弱溢出光晕（如火盆边缘），但极暗处受控不发灰。
		c += (acc / 12.0) * glow_strength * glow_color;
	}

	// 2. 分区冷暖调色 + 对比/饱和微调。
	float lum = dot(c, vec3(0.299, 0.587, 0.114));
	c *= mix(shadow_tint, highlight_tint, smoothstep(0.05, 0.85, lum));
	float l2 = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(l2), c, saturation);
	c = max((c - 0.44) * contrast + 0.44, vec3(0.0));

	// 3. 呼吸环境主光（窗光 / 月光 / 夕照）。
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 q = (uv - light_origin) * vec2(aspect, 1.0);
	float breath = 0.91 + 0.09 * sin(TIME * 0.42);
	float radial = 1.0 - smoothstep(0.0, light_radius, length(q));
	float wash = light_strength * breath * radial * radial;
	c += light_color * wash * (0.35 + 0.65 * l2) * lit_mask;

	if (ray_strength > 0.0) {
		vec2 ray_uv = uv + parallax_shift * vec2(0.24, 0.14);
		float coord = ray_uv.x * cos(ray_angle) + ray_uv.y * sin(ray_angle);
		float wave1 = 0.5 + 0.5 * sin(coord * ray_density * 6.28318 + TIME * 0.16);
		float wave2 = 0.5 + 0.5 * sin(coord * (ray_density * 1.63) * 6.28318 - TIME * 0.11 + 1.4);
		float beam = pow(wave1 * 0.65 + wave2 * 0.35, 2.4);
		float v_fade = smoothstep(1.05, 0.05, uv.y) * smoothstep(-0.08, 0.18, uv.y);
		float s_fade = 0.45 + 0.55 * radial;
		c += ray_color * beam * v_fade * s_fade * ray_strength * (0.4 + 0.6 * l2) * lit_mask;
	}

	// 5. 低处空气薄雾：增加前后景纵深感。
	if (mist_strength > 0.0) {
		float h_mist = smoothstep(0.42, 1.02, uv.y);
		float drift = value_noise(vec2(uv.x * 5.0 + TIME * 0.04, uv.y * 3.0));
		float mist = h_mist * (0.68 + 0.32 * drift) * mist_strength * lit_mask;
		c = mix(c, max(c, mist_color * 0.72) + mist_color * 0.28, mist);
	}

	// 6. 柔和暗角。
	vec2 v = (uv - 0.5) * vec2(1.0, 1.12);
	float vig = smoothstep(0.34, 0.88, length(v) * 1.18) * vignette;
	c = mix(c, vignette_color * (0.45 + 0.55 * l2), vig);

	// 7. 手绘水彩纸纹 + 极轻颗粒（与主菜单同源）。
	float blot = value_noise(FRAGCOORD.xy / 92.0) * 0.58 + value_noise(FRAGCOORD.xy / 29.0) * 0.42;
	c *= 1.0 + (blot - 0.5) * paper;
	c += (hash(floor(FRAGCOORD.xy / 2.0)) - 0.5) * grain * (0.25 + 0.75 * l2) * lit_mask;

	COLOR = vec4(clamp(c, 0.0, 1.0), 1.0);
}
