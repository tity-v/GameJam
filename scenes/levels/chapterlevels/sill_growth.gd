@tool
extends Node2D
## 从背光窗台裂缝长出的矿晶和垂苔，锚点对齐背景砖边缘。

func facet(tip: Vector2, foot: Vector2, width: float, lit: Color) -> void:
	var ridge := tip.lerp(foot, 0.24).round() - Vector2(width, 0)
	draw_colored_polygon(PackedVector2Array([foot - Vector2(width, 0), ridge, tip, foot]), lit)
	draw_colored_polygon(PackedVector2Array([foot, tip, tip.lerp(foot, 0.24).round() + Vector2(width, 0), foot + Vector2(width, 0)]), Color("#493f60"))

func _draw() -> void:
	# 矿脉嵌在窗台上；离开主晶体后只剩零星的冷色像素。
	facet(Vector2(-9,-14), Vector2(-3,1), 3, Color("#746986"))
	facet(Vector2(7,-25), Vector2(2,2), 4, Color("#99859e"))
	facet(Vector2(15,-11), Vector2(9,1), 3, Color("#776682"))
	draw_rect(Rect2(-13,0,33,3), Color("#34494b"))
	draw_rect(Rect2(-17,2,13,2), Color("#586563"))
	for j in 3:
		var offset := Vector2(-11 + j*9, 3)
		for k in (6 - j):
			var x := floori(k/2.0) * (1 if j == 1 else -1)
			var pos := offset + Vector2(x*2, k*3)
			draw_rect(Rect2(pos, Vector2(2,4)), Color("#3d5554"))
			if k%2 == 1:
				draw_rect(Rect2(pos-Vector2(3,0),Vector2(4,2)), Color("#526c64"))

