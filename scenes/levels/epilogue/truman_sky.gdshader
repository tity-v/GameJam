shader_type canvas_item;
render_mode unshaded;

// 0.0 = 完全第一章清冷晨雾与摩天楼群；大楼基本沉出视野后（~0.46起）才逐渐显现本游戏风格的像素蓝天与像素积云
uniform float truman_t : hint_range(0.0, 1.0) = 0.0;
uniform vec2 cam_origin = vec2(0.0);

varying vec2 screen_px;

void vertex() {
	screen_px = VERTEX;
}

float hash11(float p) {
	return fract(sin(p * 127.1 + 31.7) * 43758.5453);
}

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// 4px 像素化蓬松平底积云（宽大舒展的像素云朵团，返回 0=天空, 1=云底影, 2=云体, 3=云顶亮边）
int sample_pixel_cloud(vec2 pc, float seed_shift, float density_bias) {
	float cell_w = 420.0;
	float cid = floor((pc.x + seed_shift) / cell_w);
	float exist = hash11(cid * 19.7 + density_bias * 7.0);
	if (exist < 0.24) {
		return 0;
	}
	float lx = mod(pc.x + seed_shift, cell_w) - cell_w * 0.5;
	float base_y = 148.0 + floor(hash11(cid * 43.1 + 3.0) * 26.0) * 12.0 + density_bias * 116.0;
	float w_main = 68.0 + hash11(cid * 7.9) * 48.0;
	if (pc.y > base_y || pc.y < base_y - 84.0 || abs(lx) > w_main + 92.0) {
		return 0;
	}
	// 四枚圆顶像素团合成舒展平底积云
	float h0 = sqrt(max(0.0, 1.0 - pow(lx / w_main, 2.0))) * 52.0;
	float h1 = sqrt(max(0.0, 1.0 - pow((lx + w_main * 0.68) / (w_main * 0.58), 2.0))) * 32.0;
	float h2 = sqrt(max(0.0, 1.0 - pow((lx - w_main * 0.64) / (w_main * 0.62), 2.0))) * 34.0;
	float h3 = sqrt(max(0.0, 1.0 - pow((lx - w_main * 0.18) / (w_main * 0.44), 2.0))) * 58.0;
	float cloud_h = floor(max(max(h0, h1), max(h2, h3)) / 4.0) * 4.0;
	if (cloud_h < 4.0) {
		return 0;
	}
	float top_y = base_y - cloud_h;
	if (pc.y < top_y || pc.y >= base_y) {
		return 0;
	}
	if (pc.y < top_y + 4.0) {
		return 3; // 云顶亮缘
	}
	if (pc.y >= base_y - 8.0) {
		return 1; // 平底灰蓝底影
	}
	return 2; // 洁白像素云体
}

void fragment() {
	const float PX = 4.0;
	vec2 view_pos = UV * vec2(1280.0, 704.0);
	vec2 p = floor(view_pos / PX) * PX;
	float t = clamp(truman_t, 0.0, 1.0);

	// 直到大楼基本不可见 (~0.40 起渐散) 后，才逐步转开为蓝天与白云
	float blue_t = smoothstep(0.40, 0.84, t);
	float cloud_t = smoothstep(0.42, 0.82, t);
	float city_fade = 1.0 - smoothstep(0.36, 0.60, t);

	// 1. 第一章清冷晨雾底色 -> 本游戏统一像素分带蓝天
	float h_grad = clamp(p.y / 640.0, 0.0, 1.0);
	vec3 ch1_sky = mix(vec3(0.45, 0.53, 0.60), vec3(0.55, 0.61, 0.66), smoothstep(0.0, 0.55, h_grad));
	ch1_sky = mix(ch1_sky, vec3(0.63, 0.67, 0.67), smoothstep(0.45, 1.0, h_grad));

	vec3 truman_sky = mix(vec3(0.247, 0.573, 0.784), vec3(0.400, 0.714, 0.878), smoothstep(0.0, 0.52, h_grad));
	truman_sky = mix(truman_sky, vec3(0.659, 0.871, 0.941), smoothstep(0.48, 1.0, h_grad));

	vec3 sky = mix(ch1_sky, truman_sky, blue_t);

	// 左上清晨暖光随上升完全收敛
	vec2 sun_shift = floor(cam_origin * vec2(0.03, 0.02) / PX) * PX;
	vec2 sun_pos = vec2(200.0, 36.0) - sun_shift;
	float sun_dist = length(p - sun_pos);
	sky += vec3(0.065, 0.052, 0.028) * exp(-sun_dist / 320.0) * (1.0 - blue_t);
	sky += vec3(0.040, 0.032, 0.016) * exp(-sun_dist / 120.0) * (1.0 - blue_t);

	// 低空薄云带（Ch1同款，随上升淡出）
	if (blue_t < 0.99) {
		vec2 p_c1 = floor((view_pos + cam_origin * vec2(0.04, 0.02)) / PX) * PX;
		float cx1 = p_c1.x + floor(TIME * 0.8) * PX;
		float c1 = sin(cx1 * 0.010 + p_c1.y * 0.015) + 0.45 * sin(cx1 * 0.026 - p_c1.y * 0.018);
		float band1 = mod(p_c1.y + floor(cx1 / 84.0) * PX, 96.0);
		if (p_c1.y < 340.0 && c1 > 0.38 && band1 < 4.0 + floor(c1 * 2.0) * PX) {
			sky = mix(sky, vec3(0.66, 0.70, 0.70), 0.22 * (1.0 - blue_t));
		}
	}

	// 2. 第一章远/中/近三层正视图像素摩天楼群（随攀登大幅下沉，~0.48 时基本沉出屏底）
	if (city_fade > 0.01) {
		vec3 city_col = sky;

		// 远景楼（sink 960）
		vec2 p_far = floor((view_pos + vec2(0.0, -t * 960.0) + cam_origin * vec2(0.13, 0.05)) / PX) * PX;
		float fw = 64.0;
		float f_blk = floor(p_far.x / fw);
		float f_lx = mod(p_far.x, fw);
		if (hash11(f_blk * 7.3) > 0.18 && f_lx >= 4.0 && f_lx < fw - 4.0) {
			float f_roof = 80.0 + floor(hash11(f_blk * 13.7) * 18.0) * 12.0;
			if (p_far.y >= f_roof) {
				float fog = smoothstep(180.0, 620.0, p_far.y);
				city_col = mix(vec3(0.52, 0.58, 0.63), vec3(0.62, 0.66, 0.67), fog * 0.78);
				if (f_lx < 8.0 || p_far.y < f_roof + 4.0) {
					city_col += vec3(0.025, 0.022, 0.014) * (1.0 - fog * 0.6);
				}
			}
		}

		// 中景高楼与水塔（sink 1120）
		vec2 p_mid = floor((view_pos + vec2(0.0, -t * 1120.0) + cam_origin * vec2(0.23, 0.09)) / PX) * PX;
		float mw = 76.0;
		float m_blk = floor(p_mid.x / mw);
		float m_lx = mod(p_mid.x, mw);
		if (hash11(m_blk * 11.9 + 5.0) > 0.22 && m_lx >= 8.0 && m_lx < mw - 8.0) {
			float m_h1 = hash11(m_blk * 19.3 + 2.0);
			float m_h2 = hash11(m_blk * 37.7 + 9.0);
			float m_roof = 112.0 + floor(m_h1 * 20.0) * 12.0;
			float m_bw = mw - 16.0;
			float m_cx = m_lx - 8.0;
			if (p_mid.y >= m_roof) {
				float canyon = smoothstep(200.0, 680.0, p_mid.y);
				vec3 m_col = mix(vec3(0.46, 0.53, 0.58), vec3(0.58, 0.64, 0.66), canyon * 0.68);
				if (m_cx < 4.0 || p_mid.y < m_roof + 4.0) {
					m_col = mix(m_col, vec3(0.66, 0.66, 0.61), 0.36 * (1.0 - canyon * 0.5));
				}
				if (p_mid.y >= m_roof + 12.0 && m_cx >= 8.0 && m_cx < m_bw - 8.0) {
					float gx = mod(m_cx - 8.0, 8.0);
					float gy = mod(p_mid.y - (m_roof + 12.0), 12.0);
					if (gx < 4.0 && gy < 8.0) {
						float ws = hash21(vec2(m_blk * 17.0 + floor((m_cx - 8.0) / 8.0), floor((p_mid.y - (m_roof + 12.0)) / 12.0) * 13.0));
						if (ws > 0.89) {
							m_col = mix(m_col, vec3(0.66, 0.65, 0.58), 0.35 * (1.0 - canyon * 0.45));
						} else if (ws > 0.28) {
							m_col = mix(m_col, vec3(0.55, 0.62, 0.66), 0.36 * (1.0 - canyon * 0.55));
						}
					}
				}
				city_col = m_col;
			} else if (m_h2 > 0.62 && m_cx >= 16.0 && m_cx < 32.0 && p_mid.y >= m_roof - 20.0) {
				city_col = vec3(0.46, 0.53, 0.58);
			}
		}

		// 近景邻楼（sink 1260）
		vec2 p_near = floor((view_pos + vec2(0.0, -t * 1260.0) + cam_origin * vec2(0.35, 0.14)) / PX) * PX;
		float nw = 132.0;
		float n_blk = floor(p_near.x / nw);
		float n_lx = mod(p_near.x, nw);
		if (hash11(n_blk * 17.1 + 3.0) > 0.48 && n_lx >= 16.0 && n_lx < nw - 16.0) {
			float n_roof = 96.0 + floor(hash11(n_blk * 21.7 + 7.0) * 18.0) * 12.0;
			if (p_near.y >= n_roof) {
				float n_mist = smoothstep(240.0, 704.0, p_near.y);
				vec3 n_col = mix(vec3(0.42, 0.49, 0.54), vec3(0.55, 0.61, 0.64), n_mist * 0.58);
				if (n_lx < 20.0 || p_near.y < n_roof + 4.0) {
					n_col = mix(n_col, vec3(0.61, 0.64, 0.62), 0.46 * (1.0 - n_mist * 0.40));
				}
				city_col = n_col;
			}
		}

		// 第一章晨雾面纱（随进入蓝天散开）
		float extra_mist = clamp(0.24 + 0.24 * smoothstep(140.0, 680.0, p.y), 0.22, 0.48) * (1.0 - blue_t);
		city_col = mix(city_col, vec3(0.62, 0.66, 0.67), extra_mist * 0.55);
		sky = mix(sky, city_col, city_fade);
	}

	// 3. 高空《楚门》神韵：本游戏统一 4px 像素风平底积云 + 远天低空像素云海带
	if (cloud_t > 0.01) {
		float drift = floor(TIME * 2.4) * PX;
		// 远天像素云海（下端略带淡薄云层呼应远景地平感）
		vec2 pc_far = floor((view_pos + cam_origin * vec2(0.06, 0.04) + vec2(drift * 0.5, 0.0)) / PX) * PX;
		int cf = sample_pixel_cloud(pc_far, 180.0, 2.6);
		if (cf > 0) {
			vec3 ccol_f = cf == 3 ? vec3(0.90, 0.96, 0.99) : (cf == 2 ? vec3(0.80, 0.91, 0.96) : vec3(0.66, 0.83, 0.92));
			sky = mix(sky, ccol_f, 0.72 * cloud_t);
		}
		// 中层与上层舒展高光像素积云
		vec2 pc_mid = floor((view_pos + cam_origin * vec2(0.09, 0.06) + vec2(drift * 0.75, 0.0)) / PX) * PX;
		int cm = sample_pixel_cloud(pc_mid, 310.0, 1.4);
		if (cm > 0) {
			vec3 ccol_m = cm == 3 ? vec3(0.94, 0.98, 1.00) : (cm == 2 ? vec3(0.83, 0.93, 0.97) : vec3(0.64, 0.81, 0.90));
			sky = mix(sky, ccol_m, 0.82 * cloud_t);
		}
		vec2 pc_near = floor((view_pos + cam_origin * vec2(0.12, 0.08) + vec2(drift, 0.0)) / PX) * PX;
		int cn = sample_pixel_cloud(pc_near, 42.0, 0.2);
		if (cn > 0) {
			vec3 ccol_n = cn == 3 ? vec3(0.96, 0.99, 1.00) : (cn == 2 ? vec3(0.86, 0.94, 0.98) : vec3(0.62, 0.79, 0.89));
			sky = mix(sky, ccol_n, 0.90 * cloud_t);
		}
	}

	COLOR = vec4(sky, 1.0);
}
