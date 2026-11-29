@tool
extends Node2D
## 拉杆的独立视觉与动效层（碰撞与拨动逻辑仍在 lever.gd）。
## 外观：铸铁半圆底座 + 弧形刻度槽 + 锥形金属杆与微光球头 + 拨动瞬间的微光涟漪；
## 关联标识直接嵌在半圆底座正面的凹槽里，拨通后点亮。

const ThemeUtil = preload("res://graybox/view/theme.gd")

var _t := 0.0
var _spark := 0.0
var _was_active := false


func _ready() -> void:
	var parent := get_parent()
	if parent != null:
		parent.set_meta(&"renders_own_badges", true)
		_was_active = parent.get("active") == true
		if not Engine.is_editor_hint():
			var arm := parent.get_node_or_null("Arm") as CanvasItem
			if arm != null:
				arm.visible = false


func _process(delta: float) -> void:
	_t += delta
	var parent := get_parent()
	if parent != null and not Engine.is_editor_hint():
		var now_on: bool = parent.get("active") == true
		if now_on != _was_active:
			_spark = 1.0
			_was_active = now_on
	if _spark > 0.0:
		_spark = maxf(0.0, _spark - delta * 3.0)
	queue_redraw()


func _draw() -> void:
	var parent := get_parent() as Node2D
	if parent == null:
		return
	var arm := parent.get_node_or_null("Arm") as Node2D
	var angle: float = arm.rotation if arm != null else (PI * 0.25)
	var is_on: bool = parent.get("active") == true
	var pal := ThemeUtil.palette(parent)
	var badges := ThemeUtil.get_badges(parent, "switch")

	var knob_col: Color = pal.accent if is_on else pal.warm.lerp(pal.frame_light, 0.35)
	if not badges.is_empty():
		knob_col = (badges[0].color as Color) if is_on else (badges[0].color as Color).lerp(pal.frame_light, 0.52)

	var breath := 0.88 + 0.12 * sin(_t * 3.1)

	# 1. 背景弧形行程导槽
	draw_arc(Vector2(0, -1), 16.0, -PI * 0.82, -PI * 0.18, 16, Color(pal.frame_light.r, pal.frame_light.g, pal.frame_light.b, 0.32), 1.4, true)
	for side: float in [-1.0, 1.0]:
		var stop_pt := Vector2(sin(side * PI * 0.25), -cos(side * PI * 0.25)) * 16.0 + Vector2(0, -1)
		draw_circle(stop_pt, 1.6, pal.frame_light)

	# 2. 锥形金属拉杆 + 顶端球形把手（完全同步 Arm.rotation）
	var dir := Vector2(sin(angle), -cos(angle))
	var perp := Vector2(cos(angle), sin(angle))
	var tip := dir * 25.0
	var shaft := PackedVector2Array([
		-perp * 2.4, perp * 2.4,
		tip + perp * 1.3, tip - perp * 1.3,
	])
	draw_colored_polygon(shaft, pal.frame_mid)
	draw_line(-perp * 0.8, tip - perp * 0.4, pal.panel_hi, 1.0, true)

	# 顶端球头 + 激活微光晕
	if is_on:
		draw_circle(tip, 9.5 * breath, Color(knob_col.r, knob_col.g, knob_col.b, 0.18))
		draw_circle(tip, 5.8, Color(knob_col.r, knob_col.g, knob_col.b, 0.32))
	draw_circle(tip, 4.0, pal.frame_dark)
	draw_circle(tip, 3.0, knob_col)
	draw_circle(tip + Vector2(-0.9, -0.9), 1.1, Color(1.0, 0.98, 0.94, 0.85 if is_on else 0.45))

	# 拨动瞬间的微光环
	if _spark > 0.0:
		var prog := 1.0 - _spark
		draw_arc(tip, lerpf(4.0, 16.0, prog), 0.0, TAU, 18, Color(1.0, 0.97, 0.90, _spark * 0.8), 1.4 * _spark, true)

	# 3. 铸铁半圆底座（稳贴地面）
	var base_pts := PackedVector2Array([
		Vector2(-12.0, 4.0), Vector2(-10.0, -3.0), Vector2(-5.5, -6.5),
		Vector2(5.5, -6.5), Vector2(10.0, -3.0), Vector2(12.0, 4.0),
	])
	draw_colored_polygon(base_pts, pal.frame_mid)
	draw_polyline(base_pts, pal.frame_dark, 1.1, true)
	draw_line(Vector2(-5.0, -5.8), Vector2(5.0, -5.8), pal.frame_light, 1.0, true)
	draw_rect(Rect2(-13.0, 3.0, 26.0, 2.5), pal.frame_dark)

	# 4. 底座正面嵌入关联符文凹槽
	if not badges.is_empty():
		var r := 3.2
		ThemeUtil.draw_badge_strip(self, Vector2(0.0, -1.0), badges, r, 8.8, false, _t)
	else:
		draw_circle(Vector2(0.0, -1.2), 2.2, pal.frame_dark)
		draw_circle(Vector2(0.0, -1.2), 1.2, pal.frame_light)
