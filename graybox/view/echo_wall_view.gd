@tool
extends Node2D
## 虚影墙（仅阻挡实体、允许虚影穿过）的独立视觉与动效层（碰撞逻辑仍在 echo_wall.gd）。
## 外观：半透明紫晶琉璃砌块 + 缓慢斜掠的微光流波 + 淡紫灰缝 + 边沿浮光微尘，
## 一眼读出「幽灵/虚影可通行」的空灵质感。

const ThemeUtil = preload("res://graybox/view/theme.gd")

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
	var width := float(cells.x * 32)
	var height := float(cells.y * 32)
	var step_f := floorf(_t * 12.0)
	var step_t := step_f / 12.0
	var breath := 0.86 + 0.14 * sin(step_t * 2.1)

	# 1. 像素外泛光底影
	ThemeUtil.draw_px_rect(self, -2.0, -2.0, width + 4.0, height + 4.0, Color(0.56, 0.42, 0.88, 0.11 * breath))

	# 2. 半透明紫晶错缝像素砖 + 斜向流动波纹
	for row in range(cells.y * 2):
		for x in range(-16 * (row % 2), int(width), 32):
			var left := maxi(0, x)
			var right := mini(x + 32, int(width))
			var bw := float(right - left) - 2.0
			if bw < 2.0:
				continue
			var bx := float(left) + 1.0
			var by := float(row * 16 + 1)
			var bh := 14.0
			var wave := 0.5 + 0.5 * sin((bx + by) * 0.045 - step_t * 2.0)
			var shimmer := pow(wave, 3.0)
			var fill := Color(0.46, 0.34, 0.78, 0.42 + 0.18 * shimmer)
			ThemeUtil.draw_px_rect(self, bx, by, bw, bh, fill)
			# 砌块顶部 2px 晶面高光
			ThemeUtil.draw_px_rect(self, bx, by, bw, 2.0, Color(0.84, 0.72, 1.0, 0.38 + 0.34 * shimmer))
			# 左侧 1px 折射细棱与底 1px 暗影
			ThemeUtil.draw_px_rect(self, bx, by + 2.0, 1.0, bh - 3.0, Color(0.74, 0.64, 0.96, 0.28))
			ThemeUtil.draw_px_rect(self, bx, by + bh - 1.0, bw, 1.0, Color(0.24, 0.16, 0.48, 0.36))

	# 3. 1px 整数像素微光外框
	var border_col := Color(0.86, 0.76, 1.0, 0.58 * breath)
	ThemeUtil.draw_px_rect(self, 0.0, 0.0, width, 1.0, border_col)
	ThemeUtil.draw_px_rect(self, 0.0, height - 1.0, width, 1.0, border_col)
	ThemeUtil.draw_px_rect(self, 0.0, 0.0, 1.0, height, border_col)
	ThemeUtil.draw_px_rect(self, width - 1.0, 0.0, 1.0, height, border_col)

	# 4. 沿墙面缓缓漂移的 2x2 像素晶尘与偶发星芒
	var count := clampi(cells.x * cells.y, 2, 10)
	for i in count:
		var ph := fmod(step_t * 0.32 + float(i) * 0.29, 1.0)
		var mx := floorf(fmod(float(i) * 23.7 + sin(step_t + float(i)) * 4.0, maxf(4.0, width - 4.0)) + 2.0)
		var my := floorf(lerpf(height - 4.0, 4.0, ph))
		var ma := sin(ph * PI) * 0.80
		if ma > 0.12:
			if i % 3 == 0 and int(step_f + i) % 8 < 2:
				ThemeUtil.draw_px_sparkle(self, Vector2(mx, my), 1, Color(0.84, 0.74, 1.0, ma * 0.7), Color(0.96, 0.92, 1.0, ma))
			else:
				ThemeUtil.draw_px_rect(self, mx, my, 2.0, 2.0, Color(0.92, 0.85, 1.0, ma))
