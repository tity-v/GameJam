@tool
extends Node2D
## 移动平台的独立视觉与动效层（路径与往返物理仍在 platform.gd）。
## 外观：淡雅虚线导轨 + 两端微锚点（直观读出往返范围）+ 与第三章升降台同系的石板钢质载台，
## 顶面带醒目薄荷亮边，底部带微光行进核心灯。

const ThemeUtil = preload("res://graybox/view/theme.gd")

var _t := 0.0


func _ready() -> void:
	if not Engine.is_editor_hint():
		var face := get_parent().get_node_or_null("Face") as CanvasItem
		if face != null:
			face.visible = false


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	var parent := get_parent() as Node2D
	if parent == null:
		return
	var col := parent.get_node_or_null("Collision") as CollisionShape2D
	var sz := Vector2(96, 16)
	if col != null and col.shape is RectangleShape2D:
		sz = (col.shape as RectangleShape2D).size
	var w := floorf(sz.x)
	var h := floorf(sz.y)
	var hw := floorf(w * 0.5)
	var hh := floorf(h * 0.5)
	var pal := ThemeUtil.palette(parent)
	var step_t := floorf(_t * 12.0) / 12.0
	var glow_px := 1 if sin(step_t * 3.0) > 0.0 else 0

	# 1. 像素往返导轨（沿导轨步进的 2px 像素点线 + 两端 6x6 切角像素止挡块）
	if parent.has_method("route_start") and parent.has_method("route_end"):
		var a := to_local(parent.route_start())
		var b := to_local(parent.route_end())
		var dist := a.distance_to(b)
		if dist > 4.0:
			var dir := (b - a) / dist
			var rail_col := Color(pal.frame_light.r, pal.frame_light.g, pal.frame_light.b, 0.34)
			var cursor := 4.0
			while cursor < dist - 4.0:
				var seg_len := minf(4.0, dist - 4.0 - cursor)
				var dot_steps := maxi(1, int(ceilf(seg_len / 2.0)))
				for di in dot_steps:
					var pt := ThemeUtil.snap(a + dir * (cursor + float(di) * 2.0), 2.0)
					ThemeUtil.draw_px_rect(self, pt.x - 1.0, pt.y - 1.0, 2.0, 2.0, rail_col)
				cursor += 10.0
			for end_pt in [a, b]:
				var ep := ThemeUtil.snap(end_pt)
				ThemeUtil.draw_px_rect(self, ep.x - 2.0, ep.y - 3.0, 4.0, 6.0, Color(pal.frame_dark.r, pal.frame_dark.g, pal.frame_dark.b, 0.85))
				ThemeUtil.draw_px_rect(self, ep.x - 3.0, ep.y - 2.0, 6.0, 4.0, Color(pal.frame_dark.r, pal.frame_dark.g, pal.frame_dark.b, 0.85))
				ThemeUtil.draw_px_rect(self, ep.x - 1.0, ep.y - 1.0, 2.0, 2.0, Color(pal.accent.r, pal.accent.g, pal.accent.b, 0.72))

	# 2. 像素工业载板本体（与第三章升降台同系）
	ThemeUtil.draw_px_rect(self, -hw, -hh, w, h, pal.frame_dark)
	if w > 2.0 and h > 2.0:
		ThemeUtil.draw_px_rect(self, -hw + 1.0, -hh + 1.0, w - 2.0, h - 2.0, pal.panel_base)
	# 顶部 3px 薄荷搪瓷亮边 + 1px 最亮棱
	ThemeUtil.draw_px_rect(self, -hw, -hh, w, minf(3.0, h), pal.accent.lerp(pal.panel_hi, 0.35))
	if w > 2.0:
		ThemeUtil.draw_px_rect(self, -hw + 1.0, -hh, w - 2.0, 1.0, Color(1.0, 0.99, 0.96, 0.65))
	# 底部钢梁暗沿
	if h >= 6.0 and w > 4.0:
		ThemeUtil.draw_px_rect(self, -hw + 1.0, -hh + h - 3.0, w - 2.0, 2.0, pal.frame_dark)
	# 左右 5px 铁包头与 2x2 像素铆钉
	var cap_w := minf(5.0, floorf(w * 0.25))
	if cap_w >= 3.0 and h >= 6.0:
		ThemeUtil.draw_px_rect(self, -hw + 1.0, -hh + 1.0, cap_w - 1.0, h - 2.0, pal.frame_mid)
		ThemeUtil.draw_px_rect(self, -hw + w - cap_w, -hh + 1.0, cap_w - 1.0, h - 2.0, pal.frame_mid)
		ThemeUtil.draw_px_rect(self, -hw + 2.0, -hh + 5.0, 2.0, 2.0, pal.frame_light)
		ThemeUtil.draw_px_rect(self, -hw + w - 4.0, -hh + 5.0, 2.0, 2.0, pal.frame_light)

	# 像素防滑凹纹
	var ribs := maxi(2, int(floor((w - 24.0) / 20.0)))
	for i in ribs:
		var rx := floorf(lerpf(-hw + 14.0, hw - 14.0, float(i) / float(maxi(1, ribs - 1))))
		ThemeUtil.draw_px_rect(self, rx - 4.0, -hh + 5.0, 8.0, 2.0, Color(pal.frame_dark.r, pal.frame_dark.g, pal.frame_dark.b, 0.55))

	# 3. 中央像素微光行进指示芯
	ThemeUtil.draw_px_glow_box(self, Vector2(0.0, 1.0), 5 + glow_px, 4 + glow_px, Color(pal.accent.r, pal.accent.g, pal.accent.b, 0.20))
	ThemeUtil.draw_px_rect(self, -2.0, -1.0, 4.0, 4.0, pal.frame_dark)
	ThemeUtil.draw_px_rect(self, -1.0, 0.0, 2.0, 2.0, pal.accent.lightened(0.28))
	ThemeUtil.draw_px_rect(self, 0.0, 0.0, 1.0, 1.0, Color(1.0, 0.99, 0.95, 0.92))
