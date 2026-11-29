@tool
extends Node2D
## 箱子的独立视觉与动效层（推力与刚体物理仍在 box.gd）。
## 外观：与大楼混凝土砖墙协调的做旧木铁工坊箱（板条纹理 + 斜撑 + 暗铁包角与铆钉 + 顶面亮边），
## 推动时在底角溅起极轻的微尘。

const ThemeUtil = preload("res://graybox/view/theme.gd")

var _t := 0.0
var _dust_phase := 0.0


func _ready() -> void:
	if not Engine.is_editor_hint():
		var face := get_parent().get_node_or_null("Face") as CanvasItem
		if face != null:
			face.visible = false


func _process(delta: float) -> void:
	_t += delta
	var parent := get_parent()
	if parent != null and not Engine.is_editor_hint() and absf(float(parent.get("push_action"))) > 0.01:
		_dust_phase += delta * 6.0
	queue_redraw()


func _draw() -> void:
	var parent := get_parent() as Node2D
	if parent == null or not "box_size" in parent:
		return
	var sz: Vector2 = parent.box_size
	var half := sz * 0.5
	var rect := Rect2(-half, sz)
	var pal := ThemeUtil.palette(parent)
	var border := clampf(minf(sz.x, sz.y) * 0.14, 3.0, 5.0)
	var inner := rect.grow(-border)

	# 1. 木板内芯（水平拼板 + 微妙明暗层次）
	draw_rect(rect, pal.wood_mid)
	draw_rect(inner, pal.wood_dark.lerp(pal.wood_mid, 0.65))
	var planks := maxi(2, int(round(inner.size.y / 10.0)))
	for i in range(1, planks):
		var y := inner.position.y + inner.size.y * float(i) / float(planks)
		draw_line(Vector2(inner.position.x, y), Vector2(inner.end.x, y), Color(pal.wood_dark, 0.65), 1.0)
		draw_line(Vector2(inner.position.x, y + 1.0), Vector2(inner.end.x, y + 1.0), Color(pal.wood_hi, 0.25), 1.0)

	# 2. 斜向加固木撑
	if minf(sz.x, sz.y) >= 22.0:
		draw_line(inner.position + Vector2(2, 2), inner.end - Vector2(2, 2), Color(pal.wood_dark, 0.55), 3.6)
		draw_line(inner.position + Vector2(2, 2), inner.end - Vector2(2, 2), pal.wood_mid, 2.2)
		draw_line(inner.position + Vector2(2, 1), inner.end - Vector2(2, 3), Color(pal.wood_hi, 0.35), 1.0)

	# 3. 暗铁外框 + 四角包铁与微铆钉
	draw_rect(rect, pal.frame_mid, false, border)
	draw_rect(rect, pal.frame_dark, false, 1.2)
	# 顶部亮边（呼应游戏内可站立平台的一致视觉语言）
	draw_line(Vector2(-half.x + 1.0, -half.y + 1.0), Vector2(half.x - 1.0, -half.y + 1.0), pal.panel_hi, 1.6)

	var corner := clampf(minf(sz.x, sz.y) * 0.22, 4.5, 8.0)
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			var cx: float = sx * (half.x - corner * 0.5)
			var cy: float = sy * (half.y - corner * 0.5)
			draw_rect(Rect2(cx - corner * 0.5, cy - corner * 0.5, corner, corner), pal.frame_dark)
			draw_circle(Vector2(cx, cy), 1.1, pal.frame_light)

	# 4. 推动时底角飘起的小微尘
	var push_dir: float = float(parent.get("push_action")) if "push_action" in parent else 0.0
	if absf(push_dir) > 0.01:
		var trail_x := -push_dir * (half.x + 2.0)
		for i in 3:
			var ph := fmod(_dust_phase * 0.35 + i * 0.33, 1.0)
			var pos := Vector2(trail_x - push_dir * ph * 10.0, half.y - 1.5 - ph * 7.0)
			draw_circle(pos, lerpf(2.2, 0.8, ph), Color(pal.panel_hi.r, pal.panel_hi.g, pal.panel_hi.b, (1.0 - ph) * 0.45))
