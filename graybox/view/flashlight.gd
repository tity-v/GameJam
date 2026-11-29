@tool
extends Node2D

var _t := 0.0

func _process(delta: float) -> void:
	_t += delta
	z_index = 2 if is_instance_valid(get_parent().carrier) else 0
	queue_redraw()

func _draw() -> void:
	var carrier: Node2D = get_parent().carrier
	if is_instance_valid(carrier):
		var portrait := carrier.get_node_or_null("Sprite") as Sprite2D
		var side := -1.0 if portrait != null and portrait.flip_h else 1.0
		draw_set_transform(Vector2(side * 7.0, 8.0), 0.0, Vector2(side, 1.0))
	# 光晕：呼吸一下，让它在黑里像「有东西在发光」而不是一块贴图
	var pulse := 0.5 + 0.5 * sin(_t * 2.2)
	draw_circle(Vector2(0.0, -4.0), 13.0 + pulse * 2.0, Color(0.95, 0.82, 0.55, 0.10))
	draw_circle(Vector2(0.0, -4.0), 6.0 + pulse * 1.0, Color(1.0, 0.88, 0.62, 0.18))

	# 筒身（躺在地上，斜一点）
	var body := PackedVector2Array([
		Vector2(-11.0, -2.0), Vector2(5.0, -2.0),
		Vector2(5.0, 5.0), Vector2(-11.0, 5.0),
	])
	draw_colored_polygon(body, Color("#3b4a46"))
	# 灯头
	draw_colored_polygon(PackedVector2Array([
		Vector2(5.0, -4.0), Vector2(12.0, -6.0),
		Vector2(12.0, 8.0), Vector2(5.0, 6.0),
	]), Color("#6d8078"))
	# 灯口的一点亮
	draw_rect(Rect2(11.0, -5.0, 3.0, 12.0), Color(1.0, 0.92, 0.72, 0.85))
	# 握把防滑纹
	for i in 3:
		draw_rect(Rect2(-9.0 + i * 4.0, -1.0, 2.0, 3.0), Color(0.16, 0.22, 0.20))
