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
	var w := floorf(sz.x)
	var h := floorf(sz.y)
	var hx := floorf(w * 0.5)
	var hy := floorf(h * 0.5)
	var pal := ThemeUtil.palette(parent)
	var border := clampf(floorf(minf(w, h) * 0.14), 3.0, 5.0)
	var ix := -hx + border
	var iy := -hy + border
	var iw := maxf(4.0, w - border * 2.0)
	var ih := maxf(4.0, h - border * 2.0)
	var step_t := floorf(_t * 12.0) / 12.0

	# 1. 像素木板内芯（整像素水平拼板 + 明暗层次）
	ThemeUtil.draw_px_rect(self, -hx, -hy, w, h, pal.wood_mid)
	ThemeUtil.draw_px_rect(self, ix, iy, iw, ih, pal.wood_dark.lerp(pal.wood_mid, 0.65))
	var planks := maxi(2, int(round(ih / 10.0)))
	for i in range(1, planks):
		var py := floorf(iy + ih * float(i) / float(planks))
		ThemeUtil.draw_px_rect(self, ix, py, iw, 1.0, Color(pal.wood_dark.r, pal.wood_dark.g, pal.wood_dark.b, 0.72))
		ThemeUtil.draw_px_rect(self, ix, py + 1.0, iw, 1.0, Color(pal.wood_hi.r, pal.wood_hi.g, pal.wood_hi.b, 0.28))

	# 2. 阶梯像素斜向加固木撑（取代平滑抗锯齿斜线）
	if minf(w, h) >= 22.0 and iw > 6.0 and ih > 6.0:
		var steps := int(maxf(iw, ih) / 2.0)
		for si in steps:
			var frac := float(si) / float(maxi(1, steps - 1))
			var bx := floorf(lerpf(ix + 1.0, ix + iw - 4.0, frac))
			var by := floorf(lerpf(iy + 1.0, iy + ih - 4.0, frac))
			ThemeUtil.draw_px_rect(self, bx, by, 3.0, 3.0, Color(pal.wood_dark.r, pal.wood_dark.g, pal.wood_dark.b, 0.62))
			ThemeUtil.draw_px_rect(self, bx, by, 2.0, 2.0, pal.wood_mid)
			ThemeUtil.draw_px_rect(self, bx, by, 1.0, 1.0, Color(pal.wood_hi.r, pal.wood_hi.g, pal.wood_hi.b, 0.42))

	# 3. 暗铁像素外框 + 四角包铁与 2x2 像素铆钉
	ThemeUtil.draw_px_rect(self, -hx, -hy, w, border, pal.frame_mid)
	ThemeUtil.draw_px_rect(self, -hx, hy - border, w, border, pal.frame_mid)
	ThemeUtil.draw_px_rect(self, -hx, -hy, border, h, pal.frame_mid)
	ThemeUtil.draw_px_rect(self, hx - border, -hy, border, h, pal.frame_mid)
	ThemeUtil.draw_px_rect(self, -hx, -hy, w, 1.0, pal.frame_dark)
	ThemeUtil.draw_px_rect(self, -hx, hy - 1.0, w, 1.0, pal.frame_dark)
	ThemeUtil.draw_px_rect(self, -hx, -hy, 1.0, h, pal.frame_dark)
	ThemeUtil.draw_px_rect(self, hx - 1.0, -hy, 1.0, h, pal.frame_dark)
	# 顶部 2px 受光亮边（呼应游戏内可站立平台的一致像素视觉语言）
	ThemeUtil.draw_px_rect(self, -hx + 1.0, -hy + 1.0, w - 2.0, 2.0, pal.panel_hi)

	var corner := clampf(floorf(minf(w, h) * 0.22), 5.0, 7.0)
	for cx in [-hx, hx - corner]:
		for cy in [-hy, hy - corner]:
			ThemeUtil.draw_px_rect(self, cx, cy, corner, corner, pal.frame_dark)
			ThemeUtil.draw_px_rect(self, cx + 1.0, cy + 1.0, corner - 2.0, corner - 2.0, pal.frame_mid)
			ThemeUtil.draw_px_rect(self, cx + floorf(corner * 0.5) - 1.0, cy + floorf(corner * 0.5) - 1.0, 2.0, 2.0, pal.frame_light)

	# 4. 推动时底角飘起的 2x2 像素微尘（12fps 步进）
	var push_dir: float = float(parent.get("push_action")) if "push_action" in parent else 0.0
	if absf(push_dir) > 0.01:
		var trail_x := -push_dir * (hx + 2.0)
		var dust_step := floorf(_dust_phase * 2.0) * 0.5
		for i in 3:
			var ph := fmod(dust_step * 0.35 + float(i) * 0.33, 1.0)
			var dpos := ThemeUtil.snap(Vector2(trail_x - push_dir * ph * 10.0, hy - 2.0 - ph * 7.0))
			var dsz := 3.0 if ph < 0.45 else 2.0
			ThemeUtil.draw_px_rect(self, dpos.x, dpos.y, dsz, dsz, Color(pal.panel_hi.r, pal.panel_hi.g, pal.panel_hi.b, (1.0 - ph) * 0.55))
			var _keep_step := step_t
