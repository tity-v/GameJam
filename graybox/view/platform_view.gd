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
	var hw := sz.x * 0.5
	var hh := sz.y * 0.5
	var pal := ThemeUtil.palette(parent)
	var breath := 0.85 + 0.15 * sin(_t * 3.0)

	# 1. 往返导轨（虚线 + 两端小止挡，低透明度不抢前景）
	if parent.has_method("route_start") and parent.has_method("route_end"):
		var a := to_local(parent.route_start())
		var b := to_local(parent.route_end())
		var dist := a.distance_to(b)
		if dist > 4.0:
			var dir := (b - a) / dist
			var rail_col := Color(pal.frame_light.r, pal.frame_light.g, pal.frame_light.b, 0.30)
			var step := 10.0
			var cursor := 4.0
			while cursor < dist - 4.0:
				var p0 := a + dir * cursor
				var p1 := a + dir * minf(cursor + 5.0, dist - 4.0)
				draw_line(p0, p1, rail_col, 1.4, true)
				cursor += step
			for end_pt in [a, b]:
				draw_circle(end_pt, 3.2, Color(pal.frame_dark.r, pal.frame_dark.g, pal.frame_dark.b, 0.72))
				draw_arc(end_pt, 3.2, 0.0, TAU, 12, Color(pal.accent.r, pal.accent.g, pal.accent.b, 0.45), 1.0, true)

	# 2. 平台载板本体（上亮下深、带底部桁架暗纹）
	var rect := Rect2(-hw, -hh, sz.x, sz.y)
	draw_rect(rect, pal.panel_base)
	# 顶部薄荷搪瓷亮边（一眼认出可踩踏移动板）
	draw_rect(Rect2(-hw, -hh, sz.x, 3.2), pal.accent.lerp(pal.panel_hi, 0.35))
	draw_line(Vector2(-hw + 1.0, -hh + 0.6), Vector2(hw - 1.0, -hh + 0.6), Color(1.0, 0.99, 0.96, 0.65), 1.0)
	# 底部钢梁暗沿
	draw_rect(Rect2(-hw, hh - 3.0, sz.x, 3.0), pal.frame_dark)
	# 侧边包头
	draw_rect(Rect2(-hw, -hh, 5.0, sz.y), pal.frame_mid)
	draw_rect(Rect2(hw - 5.0, -hh, 5.0, sz.y), pal.frame_mid)
	draw_rect(rect, pal.frame_dark, false, 1.1)

	# 防滑凹纹
	var ribs := maxi(2, int(floor((sz.x - 24.0) / 20.0)))
	for i in ribs:
		var rx := lerpf(-hw + 14.0, hw - 14.0, float(i) / float(maxi(1, ribs - 1)))
		draw_rect(Rect2(rx - 4.5, -hh + 5.5, 9.0, 2.0), Color(pal.frame_dark.r, pal.frame_dark.g, pal.frame_dark.b, 0.55))

	# 3. 中央微光行进指示芯
	draw_circle(Vector2(0.0, 1.0), 6.2 * breath, Color(pal.accent.r, pal.accent.g, pal.accent.b, 0.16))
	draw_circle(Vector2(0.0, 1.0), 2.4, pal.accent.lightened(0.25))
	draw_circle(Vector2(0.0, 1.0), 1.1, Color(1.0, 0.99, 0.95, 0.9))
