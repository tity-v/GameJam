@tool
extends Node2D

const INK := Color("#232f2c")
const EDGE := Color("#6d8078")
const EMPTY := Color("#151d1b")
const HALF := Color("#83b3a9")
const FULL := Color("#efc47d")
const ThemeUtil = preload("res://graybox/view/theme.gd")
const Data = preload("res://graybox/db/light_components.gd")
var _t := 0.0

func _ready() -> void:
	if get_parent() != null:
		get_parent().set_meta(&"renders_own_badges", true)
	if not Engine.is_editor_hint():
		add_to_group("decorative_light")

## 电池的微光只用于表现，不进入机关光照判定。
func visual_glow() -> Vector4:
	var sensor := get_parent()
	if sensor.charge == Data.Strength.NONE:
		return Vector4.ZERO
	var center: Vector2 = sensor.to_global(sensor.detection_offset)
	var half: bool = sensor.charge == Data.Strength.HALF
	return Vector4(center.x, center.y, 3.0 if half else 4.0, 13.0 if half else 18.0)

func _process(delta: float) -> void:
	_t += delta
	queue_redraw()

func _draw() -> void:
	var sensor := get_parent()
	var charge: int = sensor.charge
	var center: Vector2 = sensor.detection_offset
	var panel := Rect2(center - Vector2(32, 11), Vector2(64, 22))
	var battery := Rect2(center - Vector2(17, 6), Vector2(32, 12))
	var fill := battery.grow(-2.0)
	var half := charge == Data.Strength.HALF
	var color := HALF if half else FULL

	draw_rect(panel, INK)
	draw_rect(panel, EDGE, false)
	for x in [-27.0, 27.0]:
		draw_circle(center + Vector2(x, 0), 1.7, EDGE)

	draw_rect(battery, EMPTY)
	draw_rect(battery, EDGE, false)
	draw_rect(Rect2(battery.end.x, center.y - 3.0, 4, 6), EDGE)
	if charge > Data.Strength.NONE:
		if half:
			fill.size.x *= 0.5
		draw_rect(fill, Color(color, 0.58 if half else 0.66))

	# 电池上方的短刻度表示触发门槛，待机也能辨认关卡配置。
	var threshold_x: float = fill.position.x + 14.0 * sensor.trigger_at
	var tick := Vector2(threshold_x, battery.position.y - 2.0)
	draw_line(tick - Vector2(2.0, 0.0), tick + Vector2(2.0, 0.0), EDGE, 1.0)
	# 关联符文直接嵌在面板左侧铆钉位置下方
	var badges := ThemeUtil.get_badges(sensor, "switch")
	if not badges.is_empty():
		ThemeUtil.draw_badge_strip(self, center + Vector2(-24.0, 0.0), badges, 3.2, 8.5, true, _t)
