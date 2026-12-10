shader_type canvas_item;

uniform bool night = false;
uniform float sunset : hint_range(0.0, 1.0) = 0.0;
uniform float trim_depth : hint_range(0.0, 1.0) = 0.0;
uniform int chapter_style : hint_range(0, 3) = 0;
varying vec2 world_px;

void vertex() {
	world_px = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

float variation(vec2 cell) {
	return fract(sin(dot(cell, vec2(23.13, 71.71))) * 4375.17);
}

float smooth_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(variation(i), variation(i + vec2(1.0, 0.0)), u.x),
		mix(variation(i + vec2(0.0, 1.0)), variation(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float macro_patch(vec2 ap, vec2 seed) {
	return smooth_noise(ap / 160.0 + seed) * 0.72 + smooth_noise(ap / 80.0 + seed * 1.7) * 0.28;
}

// 精修版灰度阶映射：柔和外轮廓(42) -> 壳下影(64) -> 过渡(112) -> 侧亮(152) -> 顶亮(196) -> 脊高光(224)
vec3 map_shell_ch1(float lum) {
	if (lum < 0.20) { return vec3(0.137, 0.184, 0.220); } // #232f38
	if (lum < 0.30) { return vec3(0.188, 0.243, 0.282); } // #303e48
	if (lum < 0.50) { return vec3(0.302, 0.369, 0.412); } // #4d5e69
	if (lum < 0.68) { return vec3(0.420, 0.495, 0.540); } // #6b7e8a
	if (lum < 0.82) { return vec3(0.665, 0.735, 0.760); } // #aabbc2 (温和触及 0.72 暖晨光泛光)
	return vec3(0.790, 0.835, 0.840);                     // #c9d5d6
}

vec3 map_shell_ch2(float lum) {
	if (lum < 0.20) { return vec3(0.094, 0.086, 0.165); } // #18162a
	if (lum < 0.30) { return vec3(0.137, 0.129, 0.231); } // #23213b
	if (lum < 0.50) { return vec3(0.224, 0.212, 0.349); } // #393659
	if (lum < 0.68) { return vec3(0.320, 0.310, 0.465); } // #524f77
	if (lum < 0.82) { return vec3(0.495, 0.505, 0.655); } // #7e81a7 (清冷银蓝月光受光边，越过 0.52 泛光)
	return vec3(0.625, 0.650, 0.790);                     // #9fa6c9
}

vec3 map_shell_ch4(float lum, float sun) {
	vec3 outline = vec3(0.102, 0.082, 0.160); // #1a1529
	vec3 shadow  = mix(vec3(0.165, 0.140, 0.245), vec3(0.215, 0.155, 0.245), sun);
	vec3 trans   = mix(vec3(0.268, 0.222, 0.340), vec3(0.365, 0.252, 0.315), sun);
	vec3 side    = mix(vec3(0.395, 0.325, 0.430), vec3(0.545, 0.378, 0.375), sun);
	vec3 toplit  = mix(vec3(0.585, 0.475, 0.535), vec3(0.815, 0.595, 0.455), sun); // 暖橘金夕阳顶面，清晰触发 0.62 金色泛光
	vec3 hilight = mix(vec3(0.690, 0.575, 0.590), vec3(0.945, 0.745, 0.540), sun);
	if (lum < 0.20) { return outline; }
	if (lum < 0.30) { return shadow; }
	if (lum < 0.50) { return trans; }
	if (lum < 0.68) { return side; }
	if (lum < 0.82) { return toplit; }
	return hilight;
}

void fragment() {
	vec4 tile = texture(TEXTURE, UV);
	float lum = tile.r;
	bool is_field = lum > 73.0 / 255.0 && lum < 92.0 / 255.0;
	float detail_mod = lum < 82.0 / 255.0 ? 0.95 : 1.0;

	int style = chapter_style;
	if (style == 0) {
		if (sunset > 0.01) {
			style = 3;
		} else if (night) {
			style = 1;
		}
	}

	// 严格 2px 艺术像素对齐；大部分用通用砖块，特殊砖块成大片偶发调味、去无意义条纹并略微压暗内部
	vec2 ap = floor(world_px * 0.5);
	bool is_special = macro_patch(ap, vec2(3.1, 7.7) + float(style) * 5.3) > 0.67;

	vec3 color = tile.rgb;

	if (style == 0) {
		// 第一章：约 78% 通用像素砌砖 + 约 22% 成片厂房混凝土方板
		if (!is_field) {
			color = map_shell_ch1(lum);
		} else {
			vec3 base = vec3(0.220, 0.278, 0.318);
			if (!is_special) {
				float row = floor(ap.y / 12.0);
				vec2 bpos = ap + vec2(mod(row, 2.0) * 12.0, 0.0);
				vec2 cell = floor(bpos / vec2(24.0, 12.0));
				vec2 loc = mod(bpos, vec2(24.0, 12.0));
				float age = variation(cell);
				color = base + (age - 0.5) * 0.012;
				if (loc.x < 1.0 || loc.y >= 11.0) {
					color *= 0.925;
				} else if (loc.y < 1.0) {
					color *= 1.02;
				}
			} else {
				vec2 cell = floor(ap / 24.0);
				vec2 loc = mod(ap, 24.0);
				float age = variation(cell + vec2(19.0, 5.0));
				color = base * 0.97 + (age - 0.5) * 0.012;
				if (loc.x < 1.0 || loc.y >= 23.0) {
					color *= 0.92;
				} else if (loc.y < 1.0) {
					color *= 1.02;
				}
				if (age > 0.65 && ((loc.x == 3.0 || loc.x == 20.0) && (loc.y == 3.0 || loc.y == 20.0))) {
					color *= 0.93;
				}
			}
			color *= detail_mod;
		}
	} else if (style == 1) {
		// 第二章：约 78% 通用砌砖 + 约 22% 成片蔚蓝 Ch2 塔楼宽石砌
		if (!is_field) {
			color = map_shell_ch2(lum);
		} else {
			vec3 base = vec3(0.156, 0.146, 0.258);
			if (!is_special) {
				float row = floor(ap.y / 12.0);
				vec2 bpos = ap + vec2(mod(row, 2.0) * 12.0, 0.0);
				vec2 cell = floor(bpos / vec2(24.0, 12.0));
				vec2 loc = mod(bpos, vec2(24.0, 12.0));
				float age = variation(cell + vec2(4.0, 9.0));
				color = base + (age - 0.5) * 0.012;
				// 砖缝只留极轻的转折，避免 2px 暗线在夜景里读成"黑色缝隙"
				if (loc.x < 1.0 || loc.y >= 11.0) {
					color *= 0.972;
				} else if (loc.y < 1.0) {
					color *= 1.008;
				}
			} else {
				float row = floor(ap.y / 14.0);
				float bw = mod(row, 2.0) < 0.5 ? 28.0 : 20.0;
				vec2 bpos = ap + vec2(mod(row, 2.0) * 10.0, 0.0);
				vec2 cell = floor(bpos / vec2(bw, 14.0));
				vec2 loc = mod(bpos, vec2(bw, 14.0));
				float age = variation(cell);
				color = base * 0.98 + (age - 0.5) * 0.014;
				if (loc.x < 1.0 || loc.y >= 13.0) {
					color *= 0.974;
				} else if (loc.y < 1.0) {
					color *= 1.010;
				}
			}
			color *= detail_mod;
		}
	} else {
		// 第四章：约 78% 通用废墟砌砖 + 约 22% 成片温润山岩大石块与泥土块（彻底去除斜裂条纹）
		float sun = sunset > 0.01 ? sunset : 0.55;
		if (!is_field) {
			color = map_shell_ch4(lum, sun);
		} else {
			vec3 base = mix(vec3(0.180, 0.152, 0.265), vec3(0.232, 0.172, 0.248), sun);
			if (!is_special) {
				float row = floor(ap.y / 12.0);
				vec2 bpos = ap + vec2(mod(row, 2.0) * 12.0, 0.0);
				vec2 cell = floor(bpos / vec2(24.0, 12.0));
				vec2 loc = mod(bpos, vec2(24.0, 12.0));
				float age = variation(cell + vec2(6.0, 21.0));
				color = base + (age - 0.5) * 0.012;
				if (loc.x < 1.0 || loc.y >= 11.0) {
					color *= 0.925;
				} else if (loc.y < 1.0) {
					color *= 1.02;
				}
			} else {
				float sub_pick = macro_patch(ap, vec2(17.4, 29.2));
				if (sub_pick < 0.52) {
					// 温润山体大岩块 (28x16 错缝厚石块)
					float row = floor(ap.y / 16.0);
					vec2 bpos = ap + vec2(mod(row, 2.0) * 14.0, 0.0);
					vec2 cell = floor(bpos / vec2(28.0, 16.0));
					vec2 loc = mod(bpos, vec2(28.0, 16.0));
					float age = variation(cell + vec2(2.0, 14.0));
					color = base * 0.97 + (age - 0.5) * 0.014;
					if (loc.x < 1.0 || loc.y >= 15.0) {
						color *= 0.92;
					} else if (loc.y < 1.0) {
						color *= 1.02;
					}
				} else {
					// 温和蔚蓝泥土块（微暖土紫底色 + 稀疏圆润小卵石，无条纹）
					vec2 pcell = floor(ap / 12.0);
					vec2 ploc = mod(ap, 12.0);
					float s1 = variation(pcell + vec2(8.0, 1.0));
					float s2 = variation(pcell + vec2(17.0, 11.0));
					color = mix(base, base * vec3(0.95, 0.90, 0.91), 0.32) + (s1 - 0.5) * 0.012;
					if (s1 > 0.60) {
						float ox = floor(2.0 + s1 * 4.0);
						float oy = floor(2.0 + s2 * 4.0);
						if (ploc.x >= ox && ploc.x < ox + 3.0 && ploc.y >= oy && ploc.y < oy + 2.0) {
							color *= (ploc.y == oy) ? 1.025 : 0.94;
						}
					}
				}
			}
			color *= detail_mod;
		}
	}

	if (trim_depth > 0.001) {
		vec3 recess = mix(color * vec3(0.56, 0.55, 0.68), vec3(0.17, 0.16, 0.24), 0.30);
		color = mix(color, recess, trim_depth);
	}
	COLOR = vec4(color, tile.a);
}
