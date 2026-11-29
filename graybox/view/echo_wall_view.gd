@tool
extends Node2D
## 虚影墙（仅阻挡实体、允许虚影穿过）的独立视觉与动效层（碰撞逻辑仍在 echo_wall.gd）。
## 外观：半透明紫晶琉璃砌块 + 缓慢斜掠的微光流波 + 淡紫灰缝 + 边沿浮光微尘，
## 一眼读出「幽灵/虚影可通行」的空灵质感。

var _t := 0.0


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_t += delta
	queue_redraw()


func _draw() -> void:
	var parent := get_parent() as Node2D
	if parent == null or not "cells" in parent:
		return
	var cells: Vector2i = parent.cells
	var width := cells.x * 32.0
	var height := cells.y * 32.0
	var breath := 0.86 + 0.14 * sin(_t * 2.1)

	# 1. 柔和外泛光底影
	draw_rect(Rect2(-2.0, -2.0, width + 4.0, height + 4.0), Color(0.56, 0.42, 0.88, 0.11 * breath))

	# 2. 半透明紫晶错缝砌块 + 斜向流动波纹
	for row in range(cells.y * 2):
		for x in range(-16 * (row % 2), int(width), 32):
			var left := maxi(0, x)
			var right := mini(x + 32, int(width))
			var bw := float(right - left) - 2.0
			if bw <= 0.0:
				continue
			var brick := Rect2(float(left) + 1.0, float(row) * 16.0 + 1.0, bw, 14.0)
			var wave := 0.5 + 0.5 * sin((brick.position.x + brick.position.y) * 0.045 - _t * 2.0)
			var shimmer := pow(wave, 3.0)
			var fill := Color(0.46, 0.34, 0.78, 0.40 + 0.18 * shimmer)
			draw_rect(brick, fill)
			# 砌块顶部晶面高光
			draw_line(
				brick.position + Vector2(1.0, 0.6),
				brick.position + Vector2(brick.size.x - 1.0, 0.6),
				Color(0.84, 0.72, 1.0, 0.42 + 0.36 * shimmer),
				1.3
			)
			# 左侧淡淡折射细线
			draw_line(
				brick.position + Vector2(0.6, 1.0),
				brick.position + Vector2(0.6, brick.size.y - 1.0),
				Color(0.74, 0.64, 0.96, 0.25),
				1.0
			)

	# 3. 精致微光外框
	draw_rect(Rect2(0.5, 0.5, width - 1.0, height - 1.0), Color(0.86, 0.76, 1.0, 0.55 * breath), false, 1.2)

	# 4. 沿墙面缓缓漂移的空灵微尘
	var count := clampi(cells.x * cells.y, 2, 10)
	for i in count:
		var ph := fmod(_t * 0.32 + float(i) * 0.29, 1.0)
		var mx := fmod(float(i) * 23.7 + sin(_t + i) * 4.0, maxf(4.0, width - 4.0)) + 2.0
		var my := lerpf(height - 4.0, 4.0, ph)
		draw_circle(Vector2(mx, my), 1.3, Color(0.92, 0.85, 1.0, sin(ph * PI) * 0.75))
