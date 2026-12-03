shader_type canvas_item;
render_mode unshaded;

varying vec2 world_position;
varying vec2 cam_origin;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	vec2 zoom = max(vec2(length(CANVAS_MATRIX[0].xy), length(CANVAS_MATRIX[1].xy)), vec2(0.001));
	cam_origin = -CANVAS_MATRIX[3].xy / zoom;
}

float hash11(float p) {
	return fract(sin(p * 127.1 + 31.7) * 43758.5453);
}

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	// 4px 整像素吸附（清晰干净的像素化颗粒，不做棋盘点阵噪点）
	const float PX = 4.0;
	vec2 view_pos = world_position - cam_origin;
	vec2 p = floor(view_pos / PX) * PX;

	// 1. 平和清冷晨雾底色（柔和低对比，压在 glow_threshold=0.72 之下）
	float h_grad = clamp(p.y / 640.0, 0.0, 1.0);
	vec3 zenith = vec3(0.45, 0.53, 0.60);
	vec3 mid_sky = vec3(0.55, 0.61, 0.66);
	vec3 horizon = vec3(0.63, 0.67, 0.67);
	vec3 sky = mix(zenith, mid_sky, smoothstep(0.0, 0.55, h_grad));
	sky = mix(sky, horizon, smoothstep(0.45, 1.0, h_grad));

	// 左上角柔散清晨微光
	vec2 sun_shift = floor(cam_origin * vec2(0.03, 0.02) / PX) * PX;
	vec2 sun_pos = vec2(200.0, 36.0) - sun_shift;
	float sun_dist = length(p - sun_pos);
	sky += vec3(0.065, 0.052, 0.028) * exp(-sun_dist / 320.0);
	sky += vec3(0.040, 0.032, 0.016) * exp(-sun_dist / 120.0);

	// 轻薄慢飘像素云带
	vec2 p_c1 = floor((view_pos + cam_origin * vec2(0.04, 0.02)) / PX) * PX;
	float cx1 = p_c1.x + floor(TIME * 0.8) * PX;
	float c1 = sin(cx1 * 0.010 + p_c1.y * 0.015) + 0.45 * sin(cx1 * 0.026 - p_c1.y * 0.018);
	float band1 = mod(p_c1.y + floor(cx1 / 84.0) * PX, 96.0);
	if (p_c1.y < 340.0 && c1 > 0.38 && band1 < 4.0 + floor(c1 * 2.0) * PX) {
		sky = mix(sky, vec3(0.66, 0.70, 0.70), 0.22);
	}

	vec2 p_c2 = floor((view_pos + cam_origin * vec2(0.08, 0.04)) / PX) * PX;
	float cx2 = p_c2.x + floor(TIME * 1.2) * PX + 160.0;
	float c2 = sin(cx2 * 0.008 - p_c2.y * 0.011) + 0.5 * cos(cx2 * 0.021 + p_c2.y * 0.014);
	float band2 = mod(p_c2.y + 40.0 + floor(cx2 / 68.0) * PX, 112.0);
	if (p_c2.y > 60.0 && p_c2.y < 432.0 && c2 > 0.42 && band2 < 4.0 + floor(c2 * 2.0) * PX) {
		sky = mix(sky, vec3(0.67, 0.71, 0.70), 0.24);
	}

	// 2. 远景正视图摩天楼群（隐在薄雾里的简洁像素轮廓）
	vec2 p_far = floor((view_pos + cam_origin * vec2(0.13, 0.06)) / PX) * PX;
	float fw = 64.0;
	float f_blk = floor(p_far.x / fw);
	float f_lx = mod(p_far.x, fw);
	if (hash11(f_blk * 7.3) > 0.18 && f_lx >= 4.0 && f_lx < fw - 4.0) {
		float f_h1 = hash11(f_blk * 13.7);
		float f_h2 = hash11(f_blk * 29.1);
		float f_roof = 80.0 + floor(f_h1 * 18.0) * 12.0;
		float f_bw = fw - 8.0;
		float f_cx = f_lx - 4.0;
		bool in_far = p_far.y >= f_roof;
		if (!in_far && f_h2 > 0.52 && f_cx >= 12.0 && f_cx < f_bw - 12.0 && p_far.y >= f_roof - 24.0) {
			in_far = true;
			f_roof -= 24.0;
		}
		if (!in_far && f_h2 > 0.78 && f_cx >= 24.0 && f_cx < 32.0 && p_far.y >= f_roof - 48.0) {
			in_far = true;
		}
		if (in_far) {
			float fog = smoothstep(180.0, 620.0, p_far.y);
			vec3 f_col = mix(vec3(0.52, 0.58, 0.63), vec3(0.62, 0.66, 0.67), fog * 0.78);
			if (f_cx < 4.0 || p_far.y < f_roof + 4.0) {
				f_col += vec3(0.025, 0.022, 0.014) * (1.0 - fog * 0.6);
			}
			if (mod(p_far.y - f_roof, 20.0) < 4.0) {
				f_col -= vec3(0.008, 0.008, 0.008);
			}
			sky = f_col;
		}
	}

	// 层间晨雾面纱 1
	vec2 p_v1 = floor((view_pos + cam_origin * vec2(0.17, 0.08)) / PX) * PX;
	float veil1 = 0.28 + 0.12 * smoothstep(140.0, 640.0, p_v1.y);
	float rib1 = sin((p_v1.x + floor(TIME * 0.9) * PX) * 0.014 + p_v1.y * 0.022) * 0.5 + 0.5;
	sky = mix(sky, vec3(0.63, 0.67, 0.68), clamp(veil1 + rib1 * 0.04, 0.0, 0.44));

	// 3. 中景正视图高楼大厦（像素窗格、低对比水塔，无刺眼白点/闪灯）
	vec2 p_mid = floor((view_pos + cam_origin * vec2(0.23, 0.11)) / PX) * PX;
	float mw = 76.0;
	float m_blk = floor(p_mid.x / mw);
	float m_lx = mod(p_mid.x, mw);
	if (hash11(m_blk * 11.9 + 5.0) > 0.22 && m_lx >= 8.0 && m_lx < mw - 8.0) {
		float m_h1 = hash11(m_blk * 19.3 + 2.0);
		float m_h2 = hash11(m_blk * 37.7 + 9.0);
		float m_roof = 112.0 + floor(m_h1 * 20.0) * 12.0;
		float m_bw = mw - 16.0;
		float m_cx = m_lx - 8.0;

		float step_inset = 12.0;
		float step_h = m_h2 > 0.45 ? 16.0 : 0.0;
		bool in_body = p_mid.y >= m_roof;
		bool in_top_cap = step_h > 0.0 && p_mid.y >= m_roof - step_h && p_mid.y < m_roof && m_cx >= step_inset && m_cx < m_bw - step_inset;
		float roof_top = m_roof - step_h;
		bool in_tank = m_h2 > 0.62 && m_cx >= 16.0 && m_cx < 32.0 && p_mid.y >= roof_top - 20.0 && p_mid.y < roof_top - 4.0;
		bool in_stilt = m_h2 > 0.62 && (m_cx == 16.0 || m_cx == 28.0) && p_mid.y >= roof_top - 4.0 && p_mid.y < roof_top;
		bool in_mast = m_h2 > 0.30 && m_h2 <= 0.62 && m_cx == 28.0 && p_mid.y >= roof_top - 32.0 && p_mid.y < roof_top;

		if (in_mast) {
			sky = vec3(0.45, 0.52, 0.57);
		} else if (in_tank || in_stilt) {
			vec3 tk = vec3(0.46, 0.53, 0.58);
			if (in_tank && m_cx == 16.0) {
				tk = mix(tk, vec3(0.64, 0.65, 0.61), 0.35);
			}
			sky = tk;
		} else if (in_body || in_top_cap) {
			float canyon = smoothstep(200.0, 680.0, p_mid.y);
			vec3 m_col = mix(vec3(0.46, 0.53, 0.58), vec3(0.58, 0.64, 0.66), canyon * 0.68);
			bool left_rim = (in_body && m_cx < 4.0) || (in_top_cap && m_cx == step_inset);
			bool top_rim = (in_body && p_mid.y < m_roof + 4.0 && step_h == 0.0) || (in_top_cap && p_mid.y < roof_top + 4.0) || (in_body && p_mid.y < m_roof + 4.0 && (m_cx < step_inset || m_cx >= m_bw - step_inset));
			if (left_rim || top_rim) {
				m_col = mix(m_col, vec3(0.66, 0.66, 0.61), 0.36 * (1.0 - canyon * 0.5));
			} else if (in_body && m_cx >= m_bw - 4.0) {
				m_col -= vec3(0.018, 0.018, 0.018);
			}
			if (in_body && p_mid.y >= m_roof + 12.0 && m_cx >= 8.0 && m_cx < m_bw - 8.0) {
				float gx = mod(m_cx - 8.0, 8.0);
				float gy = mod(p_mid.y - (m_roof + 12.0), 12.0);
				if (gx < 4.0 && gy < 8.0) {
					float w_col = floor((m_cx - 8.0) / 8.0);
					float w_row = floor((p_mid.y - (m_roof + 12.0)) / 12.0);
					float ws = hash21(vec2(m_blk * 17.0 + w_col, w_row * 13.0));
					if (ws > 0.89) {
						m_col = mix(m_col, vec3(0.66, 0.65, 0.58), 0.35 * (1.0 - canyon * 0.45));
					} else if (ws > 0.28) {
						m_col = mix(m_col, vec3(0.55, 0.62, 0.66), 0.36 * (1.0 - canyon * 0.55));
					}
				}
			}
			sky = m_col;
		}
	}

	// 户外斜向晨光束（轻柔不刺眼）
	vec2 p_ray = floor((view_pos + cam_origin * vec2(0.18, 0.09)) / PX) * PX;
	float ray_coord = p_ray.x - p_ray.y * 0.56;
	float ray_w = 0.5 + 0.5 * sin(ray_coord * 0.017 + 0.4) * cos(ray_coord * 0.007 - 0.8);
	float ray_mask = smoothstep(0.28, 0.86, ray_w) * (1.0 - smoothstep(220.0, 680.0, p_ray.y) * 0.45);
	float sun_bias = 0.65 + 0.45 * exp(-abs(p.x - sun_pos.x) / 560.0);
	sky += vec3(0.042, 0.036, 0.022) * ray_mask * sun_bias;

	// 4. 近景正视图邻楼、天桥与线缆（柔和像素颗粒感）
	vec2 p_near = floor((view_pos + cam_origin * vec2(0.35, 0.17)) / PX) * PX;
	float nw = 132.0;
	float n_blk = floor(p_near.x / nw);
	float n_lx = mod(p_near.x, nw);
	float n_exist = hash11(n_blk * 17.1 + 3.0);

	if (n_exist <= 0.48 && hash11(n_blk * 23.9) > 0.45) {
		float sag = floor(sin(clamp(n_lx / nw, 0.0, 1.0) * 3.14159) * 2.0) * PX;
		float cable_y = 240.0 + floor(hash11(n_blk * 5.3) * 34.0) * PX + sag;
		if (p_near.y == cable_y) {
			sky = vec3(0.41, 0.48, 0.53);
		}
		if (hash11(n_blk * 41.7) > 0.55 && p_near.y >= 292.0 && p_near.y < 308.0) {
			vec3 bridge = vec3(0.42, 0.49, 0.54);
			if (p_near.y < 296.0) {
				bridge = vec3(0.57, 0.61, 0.61);
			} else if (p_near.y >= 296.0 && p_near.y < 304.0 && mod(n_lx, 12.0) < 8.0) {
				bridge = vec3(0.55, 0.62, 0.66);
			}
			sky = bridge;
		}
	}

	if (n_exist > 0.48 && n_lx >= 16.0 && n_lx < nw - 16.0) {
		float n_h1 = hash11(n_blk * 21.7 + 7.0);
		float n_roof = 96.0 + floor(n_h1 * 18.0) * 12.0;
		float n_bw = nw - 32.0;
		float n_cx = n_lx - 16.0;
		if (p_near.y >= n_roof) {
			float n_mist = smoothstep(240.0, 704.0, p_near.y);
			vec3 n_col = mix(vec3(0.42, 0.49, 0.54), vec3(0.55, 0.61, 0.64), n_mist * 0.58);
			if (n_cx < 4.0 || p_near.y < n_roof + 4.0) {
				n_col = mix(n_col, vec3(0.61, 0.64, 0.62), 0.46 * (1.0 - n_mist * 0.40));
			} else if (n_cx >= n_bw - 4.0) {
				n_col -= vec3(0.015, 0.015, 0.015);
			}
			if (p_near.y >= n_roof + 16.0 && n_cx >= 12.0 && n_cx < n_bw - 12.0 && mod(n_cx - 12.0, 20.0) >= 16.0) {
				n_col -= vec3(0.015, 0.015, 0.015);
			} else if (p_near.y >= n_roof + 16.0 && n_cx >= 12.0 && n_cx < n_bw - 12.0) {
				float ny_band = mod(p_near.y - (n_roof + 16.0), 16.0);
				if (ny_band < 8.0 && mod(n_cx - 12.0, 20.0) < 12.0) {
					float nw_s = hash21(vec2(n_blk * 19.0 + floor((n_cx - 12.0) / 20.0), floor((p_near.y - (n_roof + 16.0)) / 16.0)));
					vec3 pane = vec3(0.38, 0.45, 0.50);
					if (nw_s > 0.87) {
						pane = vec3(0.63, 0.63, 0.57);
					} else if (nw_s > 0.42) {
						pane = vec3(0.50, 0.57, 0.61);
					}
					n_col = mix(n_col, pane, 0.42 * (1.0 - n_mist * 0.40));
				}
			}
			sky = n_col;
		}
	}

	// 5. 额外加一层柔润晨雾面纱，整体统一雾蒙蒙退隐为不抢眼的远景
	vec2 p_fog = floor((view_pos + cam_origin * vec2(0.28, 0.14)) / PX) * PX;
	float drift_f = floor(TIME * 1.1) * PX;
	float f_wave = 0.5 + 0.5 * sin((p_fog.x + drift_f) * 0.009 + p_fog.y * 0.024) * cos((p_fog.x - drift_f * 0.5) * 0.015);
	float extra_mist = clamp(0.24 + 0.24 * smoothstep(140.0, 680.0, p.y) + 0.05 * f_wave, 0.22, 0.52);
	sky = mix(sky, vec3(0.62, 0.66, 0.67), extra_mist);
	sky += vec3(0.022, 0.018, 0.011) * ray_mask * sun_bias;

	sky = min(sky, vec3(0.71, 0.71, 0.68));
	COLOR = vec4(sky, 1.0);
}
