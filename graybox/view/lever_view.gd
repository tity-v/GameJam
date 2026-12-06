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

	var step_t := floorf(_t * 12.0) / 12.0
	var breath := 0.88 + 0.12 * sin(step_t * 3.1)

	# 像素点阵刻度弧与止挡块
	ThemeUtil.draw_px_arc_dots(self, Vector2(0.0, -1.0), 16.0, 16.0, -PI * 0.82, -PI * 0.18, Color(pal.frame_light.r, pal.frame_light.g, pal.frame_light.b, 0.36), 2)
	for side: float in [-1.0, 1.0]:
		var stop_pt := ThemeUtil.snap(Vector2(sin(side * PI * 0.25), -cos(side * PI * 0.25)) * 16.0 + Vector2(0.0, -1.0))
		ThemeUtil.draw_px_rect(self, stop_pt.x - 1.0, stop_pt.y - 1.0, 3.0, 3.0, pal.frame_light)
	if parent.get("latch_active") == false:
		var arrow_col := Color(knob_col.r, knob_col.g, knob_col.b, 0.82)
		for side: float in [-1.0, 1.0]:
			var ax := floorf(side * 15.0)
			var ay := -16.0
			ThemeUtil.draw_px_rect(self, ax - (2.0 if side > 0.0 else 0.0), ay - 2.0, 2.0, 1.0, arrow_col)
			ThemeUtil.draw_px_rect(self, ax - (1.0 if side > 0.0 else 1.0), ay - 1.0, 2.0, 2.0, arrow_col)
			ThemeUtil.draw_px_rect(self, ax - (2.0 if side > 0.0 else 0.0), ay + 1.0, 2.0, 1.0, arrow_col)

	var dir := Vector2(sin(angle), -cos(angle))
	var tip := dir * 25.0
	draw_set_transform(Vector2.ZERO, angle)
	ThemeUtil.draw_px_rect(self, -2.0, -25.0, 4.0, 25.0, pal.frame_dark)
	ThemeUtil.draw_px_rect(self, -1.0, -24.0, 2.0, 23.0, pal.frame_mid)
	ThemeUtil.draw_px_rect(self, -1.0, -24.0, 1.0, 22.0, pal.panel_hi)
	draw_set_transform(Vector2.ZERO)

	# 保留球头的像素轮廓，让它作为整体跟随手柄旋转。
	draw_set_transform(tip)
	ThemeUtil.draw_px_rect(self, -3.0, -4.0, 6.0, 8.0, pal.frame_dark)
	ThemeUtil.draw_px_rect(self, -4.0, -3.0, 8.0, 6.0, pal.frame_dark)
	ThemeUtil.draw_px_rect(self, -2.0, -3.0, 4.0, 6.0, knob_col)
	ThemeUtil.draw_px_rect(self, -3.0, -2.0, 6.0, 4.0, knob_col)
	ThemeUtil.draw_px_rect(self, -2.0, -2.0, 2.0, 2.0, Color(1.0, 0.98, 0.94, 0.88 if is_on else 0.45))
	draw_set_transform(Vector2.ZERO)

	if _spark > 0.0:
		var prog := 1.0 - _spark
		var spark_arm := int(roundf(lerpf(2.0, 6.0, _spark)))
		ThemeUtil.draw_px_sparkle(self, tip, spark_arm, Color(knob_col.r, knob_col.g, knob_col.b, _spark * 0.85), Color(1.0, 0.98, 0.92, _spark))
		for k in 3:
			var sa := -PI * 0.5 + (float(k) - 1.0) * 0.9
			var sp := ThemeUtil.snap(tip + Vector2(cos(sa), sin(sa)) * lerpf(3.0, 11.0, prog))
			ThemeUtil.draw_px_rect(self, sp.x, sp.y, 2.0, 2.0, Color(1.0, 0.97, 0.90, _spark))

	# 4 层像素阶梯铸铁半圆底座（取代平滑斜多边形）
	ThemeUtil.draw_px_rect(self, -7.0, -7.0, 14.0, 1.0, pal.frame_dark)
	ThemeUtil.draw_px_rect(self, -10.0, -6.0, 20.0, 2.0, pal.frame_dark)
	ThemeUtil.draw_px_rect(self, -12.0, -4.0, 24.0, 3.0, pal.frame_dark)
	ThemeUtil.draw_px_rect(self, -13.0, -1.0, 26.0, 4.0, pal.frame_dark)
	ThemeUtil.draw_px_rect(self, -6.0, -6.0, 12.0, 1.0, pal.frame_light)
	ThemeUtil.draw_px_rect(self, -9.0, -5.0, 18.0, 2.0, pal.frame_mid)
	ThemeUtil.draw_px_rect(self, -11.0, -3.0, 22.0, 6.0, pal.frame_mid)
	ThemeUtil.draw_px_rect(self, -13.0, 3.0, 26.0, 3.0, pal.frame_dark)
	var _keep_breath := breath

	if not badges.is_empty():
		var r := 3.2
		ThemeUtil.draw_badge_strip(self, Vector2(0.0, -1.0), badges, r, 8.8, false, _t)
	else:
		ThemeUtil.draw_px_rect(self, -2.0, -3.0, 4.0, 4.0, pal.frame_dark)
		ThemeUtil.draw_px_rect(self, -1.0, -2.0, 2.0, 2.0, pal.frame_light)
