@tool
extends Node2D
## 传送门本体的独立视觉与动效层（传送判定与开关逻辑仍在 portal.gd）。
## 外观：
## - 细长拱形金属石柱门框 + 《蔚蓝》风格的流体微光帷幕、缓旋能量环、上升光丝。
## - 抵消父节点非等比缩放（兼容货运小传送门如 Deposit），保证符文与弧线绝不压扁。
## - 传送瞬间爆发柔和环形涟漪。
## - 关联标识直接嵌在本体：顶部拱冠嵌「传送门配对符文」（与落点光阵同色同形），
##   若受开关控制则在底座嵌「开关关联符文凹槽」，两类关系彻底不混淆。

const ThemeUtil = preload("res://graybox/view/theme.gd")

var _t := 0.0
var _open_blend := 1.0
var _burst := 0.0
var _prev_occupied_count := 0
var _prev_enabled := true


func _ready() -> void:
	var parent := get_parent()
	if parent != null:
		parent.set_meta(&"renders_own_badges", true)
		if not Engine.is_editor_hint():
			var face := parent.get_node_or_null("Face") as CanvasItem
			if face != null:
				face.visible = false
			_prev_enabled = parent.get("enabled") == true


func _process(delta: float) -> void:
	_t += delta
	var parent := get_parent()
	if parent == null:
		return
	var is_open: bool = true if Engine.is_editor_hint() else (parent.get("recorded_open") == true)
	_open_blend = lerpf(_open_blend, 1.0 if is_open else 0.0, 1.0 - exp(-delta * 6.5))
	if not Engine.is_editor_hint():
		var occ: Dictionary = parent.get("occupied") if "occupied" in parent else {}
		var en: bool = parent.get("enabled") == true
		if occ.size() > _prev_occupied_count or (_prev_enabled and not en):
			_burst = 1.0
		_prev_occupied_count = occ.size()
		_prev_enabled = en
	if _burst > 0.0:
		_burst = maxf(0.0, _burst - delta * 2.4)
	queue_redraw()


func _draw() -> void:
	var parent := get_parent() as Node2D
	if parent == null:
		return
	var s := parent.scale
	var sx := absf(s.x) if absf(s.x) > 0.001 else 1.0
	var sy := absf(s.y) if absf(s.y) > 0.001 else 1.0
	var hw := 16.0 * sx
	var hh := 32.0 * sy
	var compact := hh < 18.0 or hw < 12.0

	# 在世界比例空间里绘制，避免缩小后的货运门产生挤压失真。
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0 / sx, 1.0 / sy))

	var pal := ThemeUtil.palette(parent)
	var portal_badges := ThemeUtil.get_badges(parent, "portal")
	var switch_badges := ThemeUtil.get_badges(parent, "switch")

	# 传送门能量色：若有配对符文色则以它为主，略微融合柔和天青/暮紫保持唯美统一。
	var base_tint := Color("#88d8f5")
	if not portal_badges.is_empty():
		base_tint = (portal_badges[0].color as Color).lerp(Color("#d9f2ff"), 0.16)
	var core_tint := base_tint.lightened(0.38)
	var deep_tint := base_tint.darkened(0.55)

	var lit := _open_blend
	var breath := 0.88 + 0.12 * sin(_t * 2.9)

	# 1. 柔和外围泛光
	if lit > 0.02:
		draw_circle(Vector2.ZERO, maxf(hw, hh) * 0.95 * breath, Color(base_tint.r, base_tint.g, base_tint.b, 0.09 * lit))
		draw_circle(Vector2.ZERO, maxf(hw, hh) * 0.58 * breath, Color(base_tint.r, base_tint.g, base_tint.b, 0.15 * lit))

	# 2. 传送门帷幕本体（微圆角竖椭/拱门面）
	var veil_w := maxf(5.0, hw - 2.5)
	var veil_h := maxf(8.0, hh - 3.0)
	_draw_ellipse(Vector2.ZERO, veil_w, veil_h, Color(deep_tint.r, deep_tint.g, deep_tint.b, 0.42 + 0.44 * lit))

	if lit > 0.02:
		# 内层呼吸光幕
		var w1 := veil_w * (0.76 + 0.06 * sin(_t * 3.4))
		var h1 := veil_h * (0.82 + 0.04 * cos(_t * 2.7))
		_draw_ellipse(Vector2.ZERO, w1, h1, Color(base_tint.r, base_tint.g, base_tint.b, 0.46 * lit))
		# 最内层奶白高亮芯
		_draw_ellipse(Vector2.ZERO, veil_w * 0.42, veil_h * 0.58, Color(core_tint.r, core_tint.g, core_tint.b, 0.58 * lit * breath))

		# 缓慢流转的内环能量带（两条错相椭圆弧）
		for k in 2:
			var ph := _t * (1.7 + k * 0.5) + k * PI
			var ry := veil_h * 0.62
			var rx := veil_w * 0.68
			var pts := PackedVector2Array()
			for step in 13:
				var a := ph + float(step) * 0.24
				pts.append(Vector2(cos(a) * rx, sin(a) * ry))
			draw_polyline(pts, Color(1.0, 0.99, 0.95, 0.52 * lit), 1.2, true)

		# 门内缓缓上升的微光粒子（3 颗）
		for i in 3:
			var ph := fmod(_t * 0.52 + i * 0.333, 1.0)
			var mx := sin(ph * TAU + i * 2.0) * veil_w * 0.48
			var my := lerpf(veil_h * 0.72, -veil_h * 0.72, ph)
			var ma := sin(ph * PI) * 0.85 * lit
			draw_circle(Vector2(mx, my), 1.3, Color(1.0, 0.98, 0.94, ma))
	else:
		# 关闭/待机态：淡霜纹斜线，清晰区分「暂不可用」
		draw_line(Vector2(-veil_w * 0.5, -veil_h * 0.3), Vector2(veil_w * 0.5, veil_h * 0.3), Color(base_tint.r, base_tint.g, base_tint.b, 0.25), 1.0)
		draw_line(Vector2(-veil_w * 0.4, veil_h * 0.2), Vector2(veil_w * 0.4, -veil_h * 0.2), Color(base_tint.r, base_tint.g, base_tint.b, 0.22), 1.0)

	# 3. 精致双侧石板金属柱框 + 上下拱肩
	var frame_c: Color = pal.frame_mid
	var hi_c: Color = pal.frame_light.lerp(base_tint, 0.28 * lit)
	var pylon_w := 2.4 if compact else 3.2
	for side: float in [-1.0, 1.0]:
		var x: float = side * (hw - pylon_w * 0.5)
		draw_rect(Rect2(x - pylon_w * 0.5, -hh + 3.0, pylon_w, hh * 2.0 - 6.0), frame_c)
		draw_line(Vector2(x - side * pylon_w * 0.45, -hh + 4.0), Vector2(x - side * pylon_w * 0.45, hh - 4.0), hi_c, 1.0)
	# 顶部拱眉与底部石座
	draw_rect(Rect2(-hw, -hh, hw * 2.0, 3.0), frame_c)
	draw_rect(Rect2(-hw - 1.5, hh - 3.5, hw * 2.0 + 3.0, 3.5), frame_c)
	draw_line(Vector2(-hw, -hh + 0.5), Vector2(hw, -hh + 0.5), hi_c, 1.1)
	draw_line(Vector2(-hw - 1.5, hh - 3.0), Vector2(hw + 1.5, hh - 3.0), hi_c, 1.0)

	# 4. 顶部拱冠嵌入「传送门配对符文」（直接长在门顶，与落点光阵同色同形）
	if not portal_badges.is_empty():
		var crown_y := -hh - (3.0 if compact else 4.5)
		var r := 3.8 if compact else 4.6
		if portal_badges.size() == 1:
			ThemeUtil.draw_rune_socket(self, Vector2(0.0, crown_y), portal_badges[0], r, _t, true)
		else:
			ThemeUtil.draw_badge_strip(self, Vector2(0.0, crown_y), portal_badges, r * 0.88, r * 2.3, false, _t)

	# 5. 底座中央嵌入「开关关联符文」（仅当受拉杆/压板控制时出现）
	if not switch_badges.is_empty():
		var base_r := 3.2 if compact else 3.8
		ThemeUtil.draw_badge_strip(self, Vector2(0.0, hh - 1.2), switch_badges, base_r, base_r * 2.4, false, _t)

	# 6. 传送瞬间的扩散光环
	if _burst > 0.0:
		var prog := 1.0 - _burst
		var r_burst := lerpf(minf(hw, hh) * 0.6, maxf(hw, hh) * 1.35, prog)
		draw_arc(Vector2.ZERO, r_burst, 0.0, TAU, 24, Color(1.0, 0.99, 0.94, _burst * 0.85), 2.0 * _burst, true)


func _draw_ellipse(center: Vector2, rx: float, ry: float, col: Color) -> void:
	var pts := PackedVector2Array()
	var segs := 20
	for i in segs:
		var a := float(i) * TAU / float(segs)
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(pts, col)
