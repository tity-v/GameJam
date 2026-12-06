@tool
extends Node2D

const ThemeUtil = preload("res://graybox/view/theme.gd")
const IRON := Color("#3b4a46")
const EDGE := Color("#6d8078")
const CABLE := Color("#243130")
const COLD := Color("#5f8f92")
const WARM := Color("#f2c785")
@export var rail_x := 48.0
var _t := 0.0

func _ready() -> void:
	if get_parent() != null:
		get_parent().set_meta(&"renders_own_badges", true)

func _process(delta: float) -> void:
	_t += delta
	queue_redraw()

func _draw() -> void:
	var collision := get_parent().get_node("Collision") as CollisionShape2D
	var size := (collision.shape as RectangleShape2D).size
	var half_width := size.x * 0.5
	var thickness := size.y
	var top := collision.position.y - thickness * 0.5
	draw_set_transform(Vector2(0, top))
	# 像素双股缆绳 + 带滑轮吊耳 + 防滑纹像素钢踏板 + 底部轻桁架底梁
	var iron_dark := Color("#161f1d")
	var ceiling := floorf(-global_position.y - top)
	for side in [-1.0, 1.0]:
		var cx := floorf(side * 30.0)
		ThemeUtil.draw_px_rect(self, cx - 1.0, ceiling, 2.0, -ceiling, CABLE)
		ThemeUtil.draw_px_rect(self, cx, ceiling, 1.0, -ceiling, Color("#3a4b49"))

	var hw_px := floorf(half_width)
	var th_px := floorf(thickness)
	ThemeUtil.draw_px_rect(self, -hw_px, 0.0, hw_px * 2.0, th_px, iron_dark)
	ThemeUtil.draw_px_rect(self, -hw_px + 1.0, 1.0, hw_px * 2.0 - 2.0, th_px - 2.0, IRON)
	ThemeUtil.draw_px_rect(self, -hw_px, 0.0, hw_px * 2.0, 3.0, EDGE)
	ThemeUtil.draw_px_rect(self, -hw_px + 1.0, 0.0, hw_px * 2.0 - 2.0, 1.0, Color("#8fa39a"))
	ThemeUtil.draw_px_rect(self, -hw_px + 2.0, th_px - 3.0, hw_px * 2.0 - 4.0, 2.0, Color("#24302e"))
	for i in range(-int(hw_px) + 6, int(hw_px) - 8, 12):
		ThemeUtil.draw_px_rect(self, float(i), 5.0, 6.0, 2.0, Color(EDGE.r, EDGE.g, EDGE.b, 0.55))
	# 两端滑轮吊耳
	for side in [-1.0, 1.0]:
		var cx := floorf(side * 30.0)
		ThemeUtil.draw_px_rect(self, cx - 5.0, -6.0, 10.0, 7.0, iron_dark)
		ThemeUtil.draw_px_rect(self, cx - 4.0, -5.0, 8.0, 5.0, EDGE)
		ThemeUtil.draw_px_rect(self, cx - 1.0, -4.0, 2.0, 2.0, iron_dark)
	# 滑块指示灯匣
	var powered: bool = get_parent().get("powered") == true
	var glow := WARM if powered else COLD
	var sx := floorf(rail_x - 6.0)
	ThemeUtil.draw_px_rect(self, sx, 2.0, 10.0, 10.0, iron_dark)
	ThemeUtil.draw_px_rect(self, sx + 1.0, 3.0, 8.0, 8.0, EDGE)
	ThemeUtil.draw_px_rect(self, sx + 2.0, 4.0, 6.0, 6.0, Color("#18211f"))
	ThemeUtil.draw_px_rect(self, sx + 3.0, 6.0, 4.0, 3.0, Color(glow.r, glow.g, glow.b, 0.65 if not powered else 1.0))
	if powered:
		ThemeUtil.draw_px_glow_box(self, Vector2(sx + 5.0, 7.0), 4, 4, Color(glow.r, glow.g, glow.b, 0.24))
	# 关联符文直接嵌在载台中央正面
	var badges := ThemeUtil.get_badges(get_parent(), "switch")
	if not badges.is_empty():
		ThemeUtil.draw_badge_strip(self, Vector2(0.0, thickness * 0.5 + 1.0), badges, 3.4, 9.5, false, _t)
