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
	# 缆绳：从台板两端一直拉到天花板（本地 y = -position.y 就是世界 y=0）。
	var ceiling := -global_position.y - top
	for side in [-1.0, 1.0]:
		draw_line(Vector2(side * 30.0, 0.0), Vector2(side * 30.0, ceiling), CABLE, 1.0)
	# 台板：顶面亮边 + 底框 + 两条防滑纹
	draw_rect(Rect2(-half_width, 0.0, half_width * 2.0, thickness), IRON)
	draw_rect(Rect2(-half_width, 0.0, half_width * 2.0, 3.0), EDGE)
	draw_rect(Rect2(-half_width, thickness - 2.0, half_width * 2.0, 2.0), Color(0.1, 0.13, 0.13))
	for i in 3:
		var x := -26.0 + i * 26.0
		draw_rect(Rect2(x, 6.0, 14.0, 2.0), Color(EDGE.r, EDGE.g, EDGE.b, 0.45))
	# 两端的吊耳
	for side in [-1.0, 1.0]:
		draw_rect(Rect2(side * 30.0 - 4.0, -4.0, 8.0, 5.0), EDGE)
	# 滑块的指示灯跟随所有触发源的合成状态。
	var powered: bool = get_parent().get("powered") == true
	var glow := WARM if powered else COLD
	var slide := Rect2(rail_x - 6.0, 2.0, 10.0, 10.0)
	draw_rect(slide, EDGE)
	draw_rect(Rect2(slide.position + Vector2(2.0, 1.0), Vector2(6.0, 3.0)), Color(0.10, 0.14, 0.13))
	draw_circle(Vector2(rail_x - 1.0, 8.0), 3.6, Color(glow.r, glow.g, glow.b, 0.16 if not powered else 0.30))
	draw_circle(Vector2(rail_x - 1.0, 8.0), 1.8, Color(glow.r, glow.g, glow.b, 0.45 if not powered else 1.0))
	# 关联符文直接嵌在载台中央正面
	var badges := ThemeUtil.get_badges(get_parent(), "switch")
	if not badges.is_empty():
		ThemeUtil.draw_badge_strip(self, Vector2(0.0, thickness * 0.5 + 1.0), badges, 3.4, 9.5, false, _t)
