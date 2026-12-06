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
	var w := floorf(raw_size.x * sx)
	var h := floorf(raw_size.y * sy)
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
	var step_f := floorf(_t * 12.0)
	var step_t := step_f / 12.0
	var breath := 0.85 + 0.15 * sin(step_t * 2.6)
	var frame_w := clampf(floorf(minf(w, h) * 0.14), 3.0, 5.0)
	var inset_x := floorf(frame_w * 0.6)
	var inset_y := floorf(frame_w * 0.5)

	# 1. 门洞内侧像素暗槽（打开时显出有纵深的凹槽）
	ThemeUtil.draw_px_rect(self, 0.0, 0.0, w, h, Color(f_dark.r, f_dark.g, f_dark.b, 0.48 + 0.28 * (1.0 - t_open)))
	if w > frame_w * 2.0 and h > frame_w * 2.0:
		ThemeUtil.draw_px_rect(self, frame_w, frame_w, w - frame_w * 2.0, 1.0, Color(0.0, 0.0, 0.0, 0.28))

	# 2. 双扇滑门主体（严格整像素对齐）
	if not horizontal:
		var half := floorf(w * 0.5)
		var vis := floorf(maxf(0.0, (half - inset_x) * (1.0 - t_open)))
		if vis >= 1.0:
			var lh := maxf(1.0, h - inset_y * 2.0)
			var left_rect := Rect2(inset_x, inset_y, vis, lh)
			var right_rect := Rect2(w - inset_x - vis, inset_y, vis, lh)
			_draw_leaf(left_rect, leaf_base, leaf_hi, f_dark, false)
			_draw_leaf(right_rect, leaf_base, leaf_hi, f_dark, true)
			# 门扇闭合/移动的中央像素能量微缝
			var seam_a := (0.30 * breath + _glint * 0.45) * (1.0 - t_open * 0.85)
			var lx := floorf(left_rect.end.x) - 1.0
			var rx := floorf(right_rect.position.x)
			var seam_h := maxf(2.0, h - frame_w * 2.0)
			ThemeUtil.draw_px_rect(self, lx - 1.0, frame_w, 2.0, seam_h, Color(accent.r, accent.g, accent.b, seam_a))
			ThemeUtil.draw_px_rect(self, rx, frame_w, 2.0, seam_h, Color(accent.r, accent.g, accent.b, seam_a))
			if t_open < 0.08 and h > frame_w * 2.0 + 12.0:
				# 闭合中心锁缝像素微光与偶发星芒
				var lock_y := frame_w + 6.0
				var lock_h := h - frame_w * 2.0 - 12.0
				ThemeUtil.draw_px_rect(self, half - 2.0, lock_y, 4.0, lock_h, Color(accent.r, accent.g, accent.b, 0.20 * breath))
				ThemeUtil.draw_px_rect(self, half - 1.0, lock_y, 2.0, lock_h, Color(0.95, 0.99, 0.98, 0.56 * breath))
				if int(step_f) % 10 < 2:
					ThemeUtil.draw_px_sparkle(self, Vector2(half, floorf(h * 0.5)), 2, Color(accent.r, accent.g, accent.b, 0.72), Color(1.0, 0.99, 0.94, 0.95))
	else:
		# 横向折桥 / 水平闸板（如 TurnBridge、ExitGate）：从两侧向中间合拢
		var half_x := floorf(w * 0.5)
		var vis_x := floorf(maxf(0.0, (half_x - inset_x) * (1.0 - t_open)))
		if vis_x >= 1.0:
			var lh := maxf(1.0, h - inset_y * 2.0)
			var l_rect := Rect2(inset_x, inset_y, vis_x, lh)
			var r_rect := Rect2(w - inset_x - vis_x, inset_y, vis_x, lh)
			_draw_horiz_leaf(l_rect, leaf_base, leaf_hi, f_dark)
			_draw_horiz_leaf(r_rect, leaf_base, leaf_hi, f_dark)
			var seam_a := (0.32 * breath + _glint * 0.45) * (1.0 - t_open * 0.85)
			var seam_h := maxf(2.0, h - frame_w * 2.0)
			ThemeUtil.draw_px_rect(self, floorf(l_rect.end.x) - 1.0, frame_w, 2.0, seam_h, Color(accent.r, accent.g, accent.b, seam_a))
			ThemeUtil.draw_px_rect(self, floorf(r_rect.position.x) - 1.0, frame_w, 2.0, seam_h, Color(accent.r, accent.g, accent.b, seam_a))
			if t_open < 0.08:
				ThemeUtil.draw_px_rect(self, half_x - 1.0, frame_w, 2.0, seam_h, Color(0.95, 0.99, 0.98, 0.52 * breath))

	# 3. 像素门框（始终留在原地，开门后依然读得出这里是门槽）
	ThemeUtil.draw_px_rect(self, 0.0, 0.0, w, frame_w, f_mid)
	ThemeUtil.draw_px_rect(self, 0.0, h - frame_w, w, frame_w, f_mid)
	ThemeUtil.draw_px_rect(self, 0.0, 0.0, frame_w, h, f_mid)
	ThemeUtil.draw_px_rect(self, w - frame_w, 0.0, frame_w, h, f_mid)
	# 外沿 1px 深框轮廓 + 顶/左 1px 亮倒角
	ThemeUtil.draw_px_rect(self, 0.0, 0.0, w, 1.0, f_dark)
	ThemeUtil.draw_px_rect(self, 0.0, h - 1.0, w, 1.0, f_dark)
	ThemeUtil.draw_px_rect(self, 0.0, 0.0, 1.0, h, f_dark)
	ThemeUtil.draw_px_rect(self, w - 1.0, 0.0, 1.0, h, f_dark)
	if w > 2.0 and h > 2.0:
		ThemeUtil.draw_px_rect(self, 1.0, 1.0, w - 2.0, 1.0, Color(f_hi.r, f_hi.g, f_hi.b, 0.85))
		ThemeUtil.draw_px_rect(self, 1.0, 1.0, 1.0, h - 2.0, Color(f_hi.r, f_hi.g, f_hi.b, 0.50))

	# 四角 2x2 像素微铆钉
	var riv_off := maxf(1.0, floorf(frame_w * 0.5) - 1.0)
	for rx: float in [riv_off, w - riv_off - 2.0]:
		for ry: float in [riv_off, h - riv_off - 2.0]:
			ThemeUtil.draw_px_rect(self, rx, ry, 2.0, 2.0, f_hi)

	var badges := ThemeUtil.get_badges(parent, "switch")
	var inv_flag: bool = (parent.get("initially_open") == true) and _is_ch4_v5(parent)
	var border_col: Color = Color("#ff8f70", 0.90) if inv_flag else Color(f_hi.r, f_hi.g, f_hi.b, 0.56)
	if not badges.is_empty():
		var strip_r := 3.6 if minf(w, h) < 28.0 else 4.2
		var spacing := floorf(strip_r * 2.55)
		if horizontal or w >= badges.size() * spacing + 10.0:
			var badge_y := floorf(h * 0.5 if h <= 28.0 else maxf(10.0, frame_w + 7.0))
			var panel_w := floorf(badges.size() * spacing + 6.0)
			var panel_h := floorf(strip_r * 2.0 + 5.0)
			var px0 := floorf(w * 0.5 - panel_w * 0.5)
			var py0 := floorf(badge_y - panel_h * 0.5)
			ThemeUtil.draw_px_rect(self, px0, py0, panel_w, panel_h, Color(f_dark.r, f_dark.g, f_dark.b, 0.90))
			ThemeUtil.draw_px_rect(self, px0, py0, panel_w, 1.0, border_col)
			ThemeUtil.draw_px_rect(self, px0, py0 + panel_h - 1.0, panel_w, 1.0, border_col)
			ThemeUtil.draw_px_rect(self, px0, py0, 1.0, panel_h, border_col)
			ThemeUtil.draw_px_rect(self, px0 + panel_w - 1.0, py0, 1.0, panel_h, border_col)
			ThemeUtil.draw_badge_strip(self, Vector2(floorf(w * 0.5), badge_y), badges, strip_r, spacing, false, _t)
			if inv_flag:
				var nx := px0 + panel_w - 8.0
				var ny := py0 - 3.0
				ThemeUtil.draw_px_rect(self, nx, ny, 6.0, 2.0, Color("#ff9c7a", 0.95))
				ThemeUtil.draw_px_rect(self, nx + 4.0, ny, 2.0, 4.0, Color("#ff9c7a", 0.95))
		else:
			var panel_h := floorf(badges.size() * spacing + 6.0)
			var panel_w := floorf(strip_r * 2.0 + 5.0)
			var cy := floorf(minf(h * 0.5, maxf(panel_h * 0.5 + 6.0, 22.0)))
			var px0 := floorf(w * 0.5 - panel_w * 0.5)
			var py0 := floorf(cy - panel_h * 0.5)
			ThemeUtil.draw_px_rect(self, px0, py0, panel_w, panel_h, Color(f_dark.r, f_dark.g, f_dark.b, 0.90))
			ThemeUtil.draw_px_rect(self, px0, py0, panel_w, 1.0, border_col)
			ThemeUtil.draw_px_rect(self, px0, py0 + panel_h - 1.0, panel_w, 1.0, border_col)
			ThemeUtil.draw_px_rect(self, px0, py0, 1.0, panel_h, border_col)
			ThemeUtil.draw_px_rect(self, px0 + panel_w - 1.0, py0, 1.0, panel_h, border_col)
			ThemeUtil.draw_badge_strip(self, Vector2(floorf(w * 0.5), cy), badges, strip_r, spacing, true, _t)
			if inv_flag:
				var nx := floorf(px0 + panel_w * 0.5 - 3.0)
				var ny := py0 - 3.0
				ThemeUtil.draw_px_rect(self, nx, ny, 6.0, 2.0, Color("#ff9c7a", 0.95))
				ThemeUtil.draw_px_rect(self, nx + 4.0, ny, 2.0, 4.0, Color("#ff9c7a", 0.95))


func _is_ch4_v5(node: Node) -> bool:
	var cur := node
	while cur != null:
		if cur.get_meta(&"ch4_visual_links_v5", false) == true:
			return true
		cur = cur.get_parent()
	return false


func _draw_leaf(rect: Rect2, base: Color, hi: Color, dark: Color, is_right: bool) -> void:
	var x := floorf(rect.position.x)
	var y := floorf(rect.position.y)
	var lw := floorf(rect.size.x)
	var lh := floorf(rect.size.y)
	if lw < 1.0 or lh < 1.0:
		return
	ThemeUtil.draw_px_rect(self, x, y, lw, lh, base)
	# 像素顶部亮棱与底部沉淀
	ThemeUtil.draw_px_rect(self, x, y, lw, minf(2.0, lh), Color(hi.r, hi.g, hi.b, 0.42))
	if lh >= 4.0:
		ThemeUtil.draw_px_rect(self, x, y + lh - 2.0, lw, 2.0, Color(dark.r, dark.g, dark.b, 0.36))
	# 内嵌装甲压框与每 32px 像素分段横梁 + 铆钉
	if lw >= 5.0 and lh >= 18.0:
		var ix := x + 2.0
		var iy := y + 4.0
		var iw := maxf(2.0, lw - 4.0)
		var ih := maxf(4.0, lh - 8.0)
		ThemeUtil.draw_px_rect(self, ix, iy, iw, 1.0, Color(dark.r, dark.g, dark.b, 0.40))
		ThemeUtil.draw_px_rect(self, ix, iy + ih - 1.0, iw, 1.0, Color(dark.r, dark.g, dark.b, 0.40))
		ThemeUtil.draw_px_rect(self, ix, iy, 1.0, ih, Color(dark.r, dark.g, dark.b, 0.40))
		ThemeUtil.draw_px_rect(self, ix + iw - 1.0, iy, 1.0, ih, Color(dark.r, dark.g, dark.b, 0.40))
		if iw >= 4.0:
			ThemeUtil.draw_px_rect(self, ix + 1.0, iy + 1.0, iw - 2.0, 1.0, Color(hi.r, hi.g, hi.b, 0.28))
		var seg_y := iy + 32.0
		while seg_y < iy + ih - 6.0:
			ThemeUtil.draw_px_rect(self, x + 1.0, seg_y, maxf(1.0, lw - 2.0), 2.0, Color(dark.r, dark.g, dark.b, 0.50))
			ThemeUtil.draw_px_rect(self, x + 1.0, seg_y + 2.0, maxf(1.0, lw - 2.0), 1.0, Color(hi.r, hi.g, hi.b, 0.28))
			if lw >= 8.0:
				ThemeUtil.draw_px_rect(self, x + 2.0, seg_y - 3.0, 2.0, 2.0, Color(hi.r, hi.g, hi.b, 0.45))
				ThemeUtil.draw_px_rect(self, x + lw - 4.0, seg_y - 3.0, 2.0, 2.0, Color(hi.r, hi.g, hi.b, 0.45))
			seg_y += 32.0
	# 内侧合缝 1px 像素高光线
	var edge_x := x if is_right else x + lw - 1.0
	ThemeUtil.draw_px_rect(self, edge_x, y, 1.0, lh, Color(hi.r, hi.g, hi.b, 0.48))


func _draw_horiz_leaf(rect: Rect2, base: Color, hi: Color, dark: Color) -> void:
	var x := floorf(rect.position.x)
	var y := floorf(rect.position.y)
	var lw := floorf(rect.size.x)
	var lh := floorf(rect.size.y)
	if lw < 1.0 or lh < 1.0:
		return
	ThemeUtil.draw_px_rect(self, x, y, lw, lh, base)
	# 顶面 2px 踩踏搪瓷亮边 + 1px 最亮棱
	ThemeUtil.draw_px_rect(self, x, y, lw, minf(2.0, lh), Color(hi.r, hi.g, hi.b, 0.85))
	ThemeUtil.draw_px_rect(self, x, y, lw, 1.0, Color(1.0, 0.99, 0.96, 0.35))
	if lh >= 4.0:
		ThemeUtil.draw_px_rect(self, x, y + lh - 2.0, lw, 2.0, Color(dark.r, dark.g, dark.b, 0.58))
	# 每 24px 钢板拼接像素竖缝与铆钉
	var step := 24.0
	var sx := x + step
	while sx < x + lw - 4.0:
		if lh > 6.0:
			ThemeUtil.draw_px_rect(self, sx, y + 3.0, 1.0, lh - 5.0, Color(dark.r, dark.g, dark.b, 0.52))
			ThemeUtil.draw_px_rect(self, sx + 1.0, y + 3.0, 1.0, lh - 5.0, Color(hi.r, hi.g, hi.b, 0.25))
		if lh >= 10.0:
			ThemeUtil.draw_px_rect(self, sx - 3.0, y + 4.0, 2.0, 2.0, Color(hi.r, hi.g, hi.b, 0.45))
		sx += step
