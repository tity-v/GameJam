shader_type canvas_item;
render_mode unshaded;

varying vec2 world_position;
varying vec2 cam_origin;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	vec2 zoom = max(vec2(length(CANVAS_MATRIX[0].xy), length(CANVAS_MATRIX[1].xy)), vec2(0.001));
	cam_origin = -CANVAS_MATRIX[3].xy / zoom;
}

void fragment() {
	// 4px 像素对齐，严格贴合第三章原背景 #080e0f (0.031, 0.055, 0.059) 的低调暗青灰，安静罗列远距离大厅排柱
	const float PX = 4.0;
	vec2 view_pos = world_position - cam_origin;
	vec2 p = floor(view_pos / PX) * PX;

	vec3 base_teal = vec3(0.031, 0.055, 0.059);
	vec3 deep_void = vec3(0.018, 0.033, 0.036);
	float depth_v = clamp(p.y / 704.0, 0.0, 1.0);
	vec3 col = mix(deep_void, vec3(0.024, 0.043, 0.047), depth_v * 0.7);

	// 1. 最远排大厅细柱阵（安静隐没于幽暗深处）
	vec2 p1 = floor((view_pos + cam_origin * vec2(0.07, 0.03)) / PX) * PX;
	float bay1 = 64.0;
	float story1 = 416.0;
	float lx1 = mod(p1.x, bay1);
	float ly1 = mod(p1.y, story1);
	float edge1 = min(lx1, bay1 - lx1);
	float ax1 = abs(lx1 - bay1 * 0.5);
	bool beam1 = ly1 < 16.0;
	float dy1 = max(32.0 - ly1, 0.0);
	bool arch1 = ly1 >= 16.0 && ly1 < 32.0 && (ax1 * ax1 + dy1 * dy1) >= 24.0 * 24.0;
	bool col1 = edge1 < 6.0;
	if (beam1 || arch1 || col1) {
		col = vec3(0.026, 0.047, 0.051);
	}

	// 2. 中远排大厅柱列（匀称柱距、简洁一阶柱头柱础、轻柔拱缘）
	vec2 p2 = floor((view_pos + cam_origin * vec2(0.14, 0.06)) / PX) * PX;
	float bay2 = 112.0;
	float story2 = 480.0;
	float lx2 = mod(p2.x, bay2);
	float ly2 = mod(p2.y, story2);
	float edge2 = min(lx2, bay2 - lx2);
	float ax2 = abs(lx2 - bay2 * 0.5);
	bool beam2 = ly2 < 20.0;
	bool cap2 = ly2 >= 20.0 && ly2 < 32.0 && edge2 < 14.0;
	bool base2 = ly2 >= story2 - 12.0 && edge2 < 14.0;
	float dy2 = max(48.0 - ly2, 0.0);
	bool arch2 = ly2 >= 20.0 && ly2 < 48.0 && (ax2 * ax2 + dy2 * dy2) >= 44.0 * 44.0;
	bool shaft2 = edge2 < 10.0;
	if (beam2 || cap2 || base2 || arch2 || shaft2) {
		vec3 stone2 = vec3(0.035, 0.061, 0.065);
		if (shaft2 && !cap2 && !base2 && edge2 < 4.0) {
			stone2 = vec3(0.028, 0.050, 0.054);
		} else if (shaft2 && lx2 < 4.0) {
			stone2 = vec3(0.043, 0.073, 0.076);
		}
		col = stone2;
	}

	// 3. 稍近一排宽距高柱（超 84% 视野留白，保留庄严排柱纵深而不显眼）
	vec2 p3 = floor((view_pos + cam_origin * vec2(0.22, 0.10)) / PX) * PX;
	float bay3 = 208.0;
	float story3 = 560.0;
	float lx3 = mod(p3.x, bay3);
	float ly3 = mod(p3.y, story3);
	float edge3 = min(lx3, bay3 - lx3);
	float ax3 = abs(lx3 - bay3 * 0.5);
	bool beam3 = ly3 < 24.0;
	bool cap3 = ly3 >= 24.0 && ly3 < 40.0 && edge3 < 20.0;
	bool base3 = ly3 >= story3 - 16.0 && edge3 < 20.0;
	float dy3 = max(72.0 - ly3, 0.0);
	bool arch3 = ly3 >= 24.0 && ly3 < 72.0 && (ax3 * ax3 + dy3 * dy3) >= 84.0 * 84.0;
	bool shaft3 = edge3 < 16.0;
	if (beam3 || cap3 || base3 || arch3 || shaft3) {
		vec3 stone3 = vec3(0.045, 0.077, 0.080);
		if (shaft3 && !cap3 && !base3 && edge3 < 4.0) {
			stone3 = vec3(0.034, 0.060, 0.064);
		} else if ((shaft3 && lx3 < 4.0) || ly3 < 4.0) {
			stone3 = vec3(0.055, 0.091, 0.093);
		} else if (shaft3 && lx3 >= bay3 - 4.0) {
			stone3 = vec3(0.027, 0.048, 0.052);
		}
		col = stone3;
	}

	// 统一轻雾面纱融入原背景 #080e0f，绝不抢光圈内地形与机关视线
	float haze = 0.24 + 0.04 * sin((p.x + floor(TIME * 0.5) * PX) * 0.008 + p.y * 0.012);
	col = mix(col, base_teal, clamp(haze, 0.20, 0.28));

	COLOR = vec4(col, 1.0);
}
