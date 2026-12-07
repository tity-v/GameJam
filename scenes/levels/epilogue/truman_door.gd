@tool
extends Node2D
## 终章蓝天尽头的像素黑门（严格 2px 像素网格式石材/蓝灰门套 + 深黑矩形门洞），触碰即完成游戏。

const Bounds = preload("res://scripts/actor_bounds.gd")

@export var door_size := Vector2(72.0, 140.0):
	set(value):
		door_size = value
		queue_redraw()

var _triggered := false


func _ready() -> void:
	z_index = 2
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	queue_redraw()


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint() or _triggered:
		return
	var area := Rect2(global_position + Vector2(-door_size.x * 0.5, -door_size.y), door_size)
	for actor in get_tree().get_nodes_in_group("player"):
		if Bounds.available(actor) and area.intersects(Bounds.rect(actor)):
			_triggered = true
			var music := get_node_or_null("/root/GameMusic")
			if music != null and music.has_method("finish_final_stairs"):
				music.finish_final_stairs()
			var level := get_tree().current_scene
			if level != null and level.has_method("complete"):
				level.complete()
			break


func _p2(x: float, y: float, w: float, h: float, col: Color) -> void:
	draw_rect(Rect2(floorf(x * 0.5) * 2.0, floorf(y * 0.5) * 2.0, maxf(2.0, floorf(w * 0.5) * 2.0), maxf(2.0, floorf(h * 0.5) * 2.0)), col)


func _draw() -> void:
	# 原点在门底中心，直接稳稳坐落在顶层 10 格宽实心像素砖台面上
	var dw := floorf(door_size.x * 0.5) * 2.0
	var dh := floorf(door_size.y * 0.5) * 2.0
	var x0 := floorf(-dw * 0.5 * 0.5) * 2.0
	var y0 := -dh

	# 与高位蓝天像素砖套统一的门框色板
	var c_out := Color("#233b4d")
	var c_frame := Color("#7495aa")
	var c_hi := Color("#b8d7e6")
	var c_side := Color("#8da4b3")
	var c_side_sh := Color("#5c7485")
	var c_void := Color("#0f131a")
	var c_void_deep := Color("#07090d")

	# 1. 门框像素石阶底座（稳贴砖台面）
	_p2(x0 - 8.0, -4.0, dw + 22.0, 4.0, c_out)
	_p2(x0 - 6.0, -4.0, dw + 18.0, 2.0, c_hi)

	# 2. 像素门套外框（4px 左/顶框 + 6px 右侧立体门框厚度，呼应参考图斜侧深度）
	_p2(x0 - 6.0, y0 - 6.0, dw + 18.0, dh + 4.0, c_out)
	_p2(x0 - 4.0, y0 - 4.0, dw + 14.0, dh + 2.0, c_frame)
	_p2(x0 - 4.0, y0 - 4.0, dw + 14.0, 2.0, c_hi)
	_p2(x0 - 4.0, y0 - 4.0, 2.0, dh + 2.0, c_hi)

	# 右侧 6px 浅灰蓝立体门套侧厚面
	_p2(x0 + dw + 2.0, y0 - 2.0, 6.0, dh, c_side)
	_p2(x0 + dw + 6.0, y0 - 2.0, 2.0, dh, c_side_sh)
	# 门框上额 2x2 像素分段缝
	for sx in [x0 + 8.0, x0 + dw - 10.0]:
		_p2(sx, y0 - 4.0, 2.0, 4.0, c_side_sh)

	# 3. 深邃纯粹的像素黑门洞（无玻璃方台，干净矗立于蓝天尽头）
	_p2(x0, y0, dw, dh - 2.0, c_void)
	_p2(x0, y0, 4.0, dh - 2.0, c_void_deep)
	_p2(x0, y0, dw, 4.0, c_void_deep)
