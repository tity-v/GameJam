@tool
extends Node2D
## 门的独立视觉与动效层（碰撞与开关逻辑仍由父节点 door.gd 控制）。
## 特点：
## - 贴合各章石板混凝土/手绘石板青基调，支持铁门（iron_door）暗苔铁变体。
## - 自动识别竖向门与横向折桥/闸板（如 TurnBridge、ExitGate），并抵消非等比父缩放防压扁。
## - 门扇采用柔和缓动开合 + 接缝微光呼吸 + 开合瞬间的边缘微光闪动。
## - 关联标识直接嵌在门框额枋/侧边框凹槽内，触发时实时点亮。

const ThemeUtil = preload("res://graybox/view/theme.gd")

@export var panel_texture: Texture2D = preload("res://assets/mechanisms/door_closed.png"):
	set(value):
		panel_texture = value
		queue_redraw()
@export var frame_color := Color("#283341"):
	set(value):
		frame_color = value
		queue_redraw()
@export var seam_color := Color("#263443"):
	set(value):
		seam_color = value
		queue_redraw()
@export_enum("standard", "iron") var style_variant := "standard":
	set(value):
		style_variant = value
		queue_redraw()

var openness := 0.0:
	set(value):
		var clamped := clampf(value, 0.0, 1.0)
		if not is_equal_approx(openness, clamped):
			_last_delta = clamped - openness
			_glint = clampf(_glint + absf(_last_delta) * 2.4, 0.0, 1.0)
		openness = clamped
		queue_redraw()

var _t := 0.0
var _glint := 0.0
var _last_delta := 0.0


func _ready() -> void:
	var parent := get_parent()
	if parent != null:
		parent.set_meta(&"renders_own_badges", true)
		if not Engine.is_editor_hint():
			var patch := parent.get_node_or_null("Patch") as CanvasItem
			if patch != null:
				patch.visible = false


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_t += delta
	if _glint > 0.0:
		_glint = maxf(0.0, _glint - delta * 2.8)
	queue_redraw()


func _ease_io(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)


func _draw() -> void:
	var parent := get_parent() as Node2D
	if parent == null or not "block_size" in parent:
		return
	var raw_size: Vector2 = parent.block_size
	var s := parent.scale
	var sx := absf(s.x) if absf(s.x) > 0.001 else 1.0
	var sy := absf(s.y) if absf(s.y) > 0.001 else 1.0
	var w := raw_size.x * sx
	var h := raw_size.y * sy
	if w < 2.0 or h < 2.0:
		return

	# 在等比视觉空间里绘制，避免缩放门（如 Ch2-1 ExitGate）的边框、铆钉、符文被拉伸变形。
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0 / sx, 1.0 / sy))

	var pal := ThemeUtil.palette(parent)
	var is_iron := style_variant == "iron" or parent.name.contains("Iron") or frame_color.g > frame_color.b + 0.02
	var f_dark: Color = Color("#131d1b") if is_iron else pal.frame_dark
	var f_mid: Color = Color("#2a3a36") if is_iron else pal.frame_mid
	var f_hi: Color = Color("#617870") if is_iron else pal.frame_light
	var leaf_base: Color = Color("#31423e") if is_iron else pal.panel_base
	var leaf_hi: Color = Color("#71887f") if is_iron else pal.panel_hi
	var accent: Color = Color("#e8be78") if is_iron else pal.accent

	var horizontal := w > h * 1.35
	var t_open := _ease_io(openness)
	var breath := 0.85 + 0.15 * sin(_t * 2.6)
	var frame_w := clampf(minf(w, h) * 0.14, 2.5, 4.5)

	# 1. 门洞内侧深影（打开时显出有纵深的暗槽，不空洞）
	draw_rect(Rect2(0, 0, w, h), Color(f_dark.r, f_dark.g, f_dark.b, 0.42 + 0.28 * (1.0 - t_open)))

	# 2. 双扇滑门主体
	if not horizontal:
		var half := w * 0.5
		var vis := maxf(0.0, (half - frame_w * 0.6) * (1.0 - t_open))
		if vis > 0.5:
			var left_rect := Rect2(frame_w * 0.6, frame_w * 0.5, vis, h - frame_w)
			var right_rect := Rect2(w - frame_w * 0.6 - vis, frame_w * 0.5, vis, h - frame_w)
			_draw_leaf(left_rect, leaf_base, leaf_hi, f_dark, false)
			_draw_leaf(right_rect, leaf_base, leaf_hi, f_dark, true)
			# 门扇闭合/移动的中央能量微缝
			var seam_a := (0.28 * breath + _glint * 0.45) * (1.0 - t_open * 0.85)
			var lx := left_rect.end.x
			var rx := right_rect.position.x
			draw_line(Vector2(lx, frame_w), Vector2(lx, h - frame_w), Color(accent.r, accent.g, accent.b, seam_a), 1.4)
			draw_line(Vector2(rx, frame_w), Vector2(rx, h - frame_w), Color(accent.r, accent.g, accent.b, seam_a), 1.4)
			if t_open < 0.08:
				# 闭合中心锁缝微光
				draw_line(Vector2(half, frame_w + 6.0), Vector2(half, h - frame_w - 6.0), Color(accent.r, accent.g, accent.b, 0.22 * breath), 3.2)
				draw_line(Vector2(half, frame_w + 6.0), Vector2(half, h - frame_w - 6.0), Color(0.95, 0.99, 0.98, 0.55 * breath), 1.0)
	else:
		# 横向折桥 / 水平闸板（如 TurnBridge、ExitGate）：从两侧向中间合拢
		var half_x := w * 0.5
		var vis_x := maxf(0.0, (half_x - frame_w * 0.6) * (1.0 - t_open))
		if vis_x > 0.5:
			var l_rect := Rect2(frame_w * 0.6, frame_w * 0.5, vis_x, h - frame_w)
			var r_rect := Rect2(w - frame_w * 0.6 - vis_x, frame_w * 0.5, vis_x, h - frame_w)
			_draw_horiz_leaf(l_rect, leaf_base, leaf_hi, f_dark)
			_draw_horiz_leaf(r_rect, leaf_base, leaf_hi, f_dark)
			var seam_a := (0.30 * breath + _glint * 0.45) * (1.0 - t_open * 0.85)
			draw_line(Vector2(l_rect.end.x, frame_w), Vector2(l_rect.end.x, h - frame_w), Color(accent.r, accent.g, accent.b, seam_a), 1.5)
			draw_line(Vector2(r_rect.position.x, frame_w), Vector2(r_rect.position.x, h - frame_w), Color(accent.r, accent.g, accent.b, seam_a), 1.5)

	# 3. 精致门框（始终留在原地，开门后依然读得出这里是门槽）
	# 上下导轨 + 左右收揽柱
	draw_rect(Rect2(0, 0, w, frame_w), f_mid)
	draw_rect(Rect2(0, h - frame_w, w, frame_w), f_mid)
	draw_rect(Rect2(0, 0, frame_w, h), f_mid)
	draw_rect(Rect2(w - frame_w, 0, frame_w, h), f_mid)
	# 顶部与左内沿亮边（手绘金属倒角感）
	draw_line(Vector2(0, 0.5), Vector2(w, 0.5), Color(f_hi, 0.85), 1.2)
	draw_line(Vector2(0.5, 0), Vector2(0.5, h), Color(f_hi, 0.45), 1.0)
	draw_rect(Rect2(0, 0, w, h), f_dark, false, 1.0)

	# 四角微铆钉
	for rx: float in [frame_w * 0.5, w - frame_w * 0.5]:
		for ry: float in [frame_w * 0.5, h - frame_w * 0.5]:
			draw_circle(Vector2(rx, ry), 1.1, f_hi)

	var badges := ThemeUtil.get_badges(parent, "switch")
	var inv_flag: bool = (parent.get("initially_open") == true) and _is_ch4_v5(parent)
	var border_col: Color = Color("#ff8f70", 0.90) if inv_flag else Color(f_hi.r, f_hi.g, f_hi.b, 0.48)
	if not badges.is_empty():
		var strip_r := 3.6 if minf(w, h) < 28.0 else 4.2
		var spacing := strip_r * 2.55
		if horizontal or w >= badges.size() * spacing + 10.0:
			var badge_y := h * 0.5 if h <= 28.0 else maxf(10.0, frame_w + 6.5)
			var panel_w := badges.size() * spacing + 6.0
			var plate := Rect2(w * 0.5 - panel_w * 0.5, badge_y - strip_r - 2.5, panel_w, strip_r * 2.0 + 5.0)
			draw_rect(plate, Color(f_dark.r, f_dark.g, f_dark.b, 0.88))
			draw_rect(plate, border_col, false, 1.2 if inv_flag else 1.0)
			ThemeUtil.draw_badge_strip(self, Vector2(w * 0.5, badge_y), badges, strip_r, spacing, false, _t)
			if inv_flag:
				var nx := plate.end.x - 5.0
				var ny := plate.position.y - 3.0
				draw_polyline(PackedVector2Array([Vector2(nx - 4.0, ny), Vector2(nx + 2.0, ny), Vector2(nx + 2.0, ny + 3.2)]), Color("#ff9c7a", 0.95), 1.3, true)
		else:
			var panel_h := badges.size() * spacing + 6.0
			var cy := minf(h * 0.5, maxf(panel_h * 0.5 + 6.0, 22.0))
			var plate := Rect2(w * 0.5 - strip_r - 2.5, cy - panel_h * 0.5, strip_r * 2.0 + 5.0, panel_h)
			draw_rect(plate, Color(f_dark.r, f_dark.g, f_dark.b, 0.88))
			draw_rect(plate, border_col, false, 1.2 if inv_flag else 1.0)
			ThemeUtil.draw_badge_strip(self, Vector2(w * 0.5, cy), badges, strip_r, spacing, true, _t)
			if inv_flag:
				var nx := plate.position.x + plate.size.x * 0.5
				var ny := plate.position.y - 3.2
				draw_polyline(PackedVector2Array([Vector2(nx - 3.5, ny), Vector2(nx + 2.5, ny), Vector2(nx + 2.5, ny + 3.2)]), Color("#ff9c7a", 0.95), 1.3, true)


func _is_ch4_v5(node: Node) -> bool:
	var cur := node
	while cur != null:
		if cur.get_meta(&"ch4_visual_links_v5", false) == true:
			return true
		cur = cur.get_parent()
	return false


func _draw_leaf(rect: Rect2, base: Color, hi: Color, dark: Color, is_right: bool) -> void:
	draw_rect(rect, base)
	# 微妙明暗层次：顶部亮面 + 底部沉淀
	draw_rect(Rect2(rect.position, Vector2(rect.size.x, minf(4.0, rect.size.y * 0.15))), Color(hi, 0.35))
	draw_rect(Rect2(rect.position.x, rect.end.y - minf(6.0, rect.size.y * 0.15), rect.size.x, minf(6.0, rect.size.y * 0.15)), Color(dark, 0.32))
	# 内嵌压花格线（像老旧大楼的石板铁门）
	if rect.size.x >= 5.0 and rect.size.y >= 24.0:
		var inset := Rect2(rect.position + Vector2(2.0, 6.0), Vector2(maxf(1.0, rect.size.x - 4.0), rect.size.y - 12.0))
		draw_rect(inset, Color(dark, 0.32), false, 1.0)
		var segs := maxi(1, int(round(rect.size.y / 44.0)))
		for k in range(1, segs):
			var y := rect.position.y + rect.size.y * float(k) / float(segs)
			draw_line(Vector2(rect.position.x + 1.5, y), Vector2(rect.end.x - 1.5, y), Color(dark, 0.45), 1.0)
			draw_line(Vector2(rect.position.x + 1.5, y + 1.0), Vector2(rect.end.x - 1.5, y + 1.0), Color(hi, 0.25), 1.0)
	# 内侧合缝高光线
	var edge_x := rect.position.x if is_right else rect.end.x - 1.0
	draw_line(Vector2(edge_x, rect.position.y), Vector2(edge_x, rect.end.y), Color(hi, 0.42), 1.0)


func _draw_horiz_leaf(rect: Rect2, base: Color, hi: Color, dark: Color) -> void:
	draw_rect(rect, base)
	# 顶面踩踏搪瓷亮边（呼应大楼平台顶边）
	draw_rect(Rect2(rect.position, Vector2(rect.size.x, 3.0)), Color(hi, 0.85))
	draw_rect(Rect2(rect.position.x, rect.end.y - 3.0, rect.size.x, 3.0), Color(dark, 0.55))
	# 面板分段铆接纹
	var step := 28.0
	var x := rect.position.x + step
	while x < rect.end.x - 4.0:
		draw_line(Vector2(x, rect.position.y + 3.0), Vector2(x, rect.end.y - 3.0), Color(dark, 0.45), 1.0)
		draw_line(Vector2(x + 1.0, rect.position.y + 3.0), Vector2(x + 1.0, rect.end.y - 3.0), Color(hi, 0.22), 1.0)
		x += step
