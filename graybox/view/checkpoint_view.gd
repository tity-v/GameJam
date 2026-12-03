@tool
extends Node2D
## 存档点/检查点旗帜的独立视觉与动效层（触发逻辑仍在 checkpoint.gd）。
## 外观：细铁灯柱 + 随微风轻摆的燕尾旗布 + 柱顶玻璃微光灯；
## 未点亮时呈温润琥珀金，点亮后化作清澈薄荷翡翠光并绽放柔和涟漪与缓升火星。

const ThemeUtil = preload("res://graybox/view/theme.gd")

const UNLIT_COLOR := Color("#f0b865")
const LIT_COLOR := Color("#7ee8b4")

var _t := 0.0
var _lit_blend := 0.0
var _burst := 0.0
var _was_lit := false


func _ready() -> void:
	if not Engine.is_editor_hint():
		for n in ["Pole", "Flag"]:
			var child := get_parent().get_node_or_null(n) as CanvasItem
			if child != null:
				child.visible = false


func _is_lit() -> bool:
	var flag := get_parent().get_node_or_null("Flag") as Polygon2D
	if flag == null:
		return false
	# checkpoint.gd 的 set_lit(true) 将 Flag.color 设为 #72e5b0（绿通道明显大于红通道）。
	return flag.color.g > flag.color.r + 0.15


func _process(delta: float) -> void:
	_t += delta
	var lit := false if Engine.is_editor_hint() else _is_lit()
	if lit and not _was_lit:
		_burst = 1.0
	_was_lit = lit
	_lit_blend = lerpf(_lit_blend, 1.0 if lit else 0.0, 1.0 - exp(-delta * 6.0))
	if _burst > 0.0:
		_burst = maxf(0.0, _burst - delta * 2.2)
	queue_redraw()


func _draw() -> void:
	var parent := get_parent()
	var pal := ThemeUtil.palette(parent)
	var badges := ThemeUtil.get_badges(parent, "switch")
	var powered := true
	if not badges.is_empty():
		if parent != null and not parent.get_meta(&"renders_own_badges", false):
			parent.set_meta(&"renders_own_badges", true)
		for b in badges:
			if not ThemeUtil.is_badge_lit(b):
				powered = false
				break
	var base_unlit := UNLIT_COLOR if powered else Color("#7d8594")
	var col := base_unlit.lerp(LIT_COLOR, _lit_blend)
	var hi := col.lightened(0.32)
	var breath := 0.88 + 0.12 * sin(_t * 3.0)

	var step_t := floorf(_t * 12.0) / 12.0
	var f_dark: Color = pal.frame_dark

	ThemeUtil.draw_px_rect(self, -10.0, 12.0, 11.0, 3.0, f_dark)
	ThemeUtil.draw_px_rect(self, -8.0, 10.0, 7.0, 2.0, pal.frame_mid)
	ThemeUtil.draw_px_rect(self, -6.0, -16.0, 3.0, 28.0, pal.frame_mid)
	ThemeUtil.draw_px_rect(self, -6.0, -16.0, 1.0, 28.0, pal.frame_light)

	var rim_col := Color(f_dark.r, f_dark.g, f_dark.b, 0.78)
	var hi_col := Color(hi.r, hi.g, hi.b, 0.90)
	for c_idx in 17:
		var px := -3.0 + float(c_idx)
		var frac := float(c_idx) / 16.0
		var dy := roundf(sin(step_t * 4.4 - frac * 2.4) * (1.8 * frac))
		var ty := -15.0 + dy
		if c_idx < 12:
			ThemeUtil.draw_px_rect(self, px, ty, 1.0, 11.0, rim_col)
			ThemeUtil.draw_px_rect(self, px, ty + 1.0, 1.0, 9.0, col)
			ThemeUtil.draw_px_rect(self, px, ty + 1.0, 1.0, 1.0, hi_col)
		else:
			var notch := 1.0 if c_idx <= 13 else (2.0 if c_idx <= 15 else 3.0)
			var up_h := 5.0 - notch
			var dn_top := ty + 5.0 + notch + 1.0
			var dn_h := (ty + 11.0) - dn_top
			if up_h >= 2.0:
				ThemeUtil.draw_px_rect(self, px, ty, 1.0, up_h + 1.0, rim_col)
				if up_h >= 3.0:
					ThemeUtil.draw_px_rect(self, px, ty + 1.0, 1.0, up_h - 1.0, col)
					ThemeUtil.draw_px_rect(self, px, ty + 1.0, 1.0, 1.0, hi_col)
			if dn_h >= 2.0:
				ThemeUtil.draw_px_rect(self, px, dn_top - 1.0, 1.0, dn_h + 1.0, rim_col)
				if dn_h >= 3.0:
					ThemeUtil.draw_px_rect(self, px, dn_top, 1.0, dn_h - 1.0, col)

	var finial := Vector2(-5.0, -18.0)
	ThemeUtil.draw_px_glow_box(self, finial, 7, 7, Color(col.r, col.g, col.b, lerpf(0.07, 0.16, _lit_blend)))
	ThemeUtil.draw_px_rect(self, finial.x - 3.0, finial.y - 3.0, 7.0, 7.0, f_dark)
	ThemeUtil.draw_px_rect(self, finial.x - 2.0, finial.y - 2.0, 5.0, 5.0, col)
	ThemeUtil.draw_px_rect(self, finial.x - 1.0, finial.y - 1.0, 2.0, 2.0, Color(1.0, 0.99, 0.94, 0.92))
	if _lit_blend > 0.35 and int(floorf(_t * 12.0)) % 6 < 2:
		ThemeUtil.draw_px_sparkle(self, finial, 4, Color(hi.r, hi.g, hi.b, 0.55 * _lit_blend))

	if _lit_blend > 0.2:
		for i in 3:
			var ph := fmod(step_t * 0.45 + float(i) * 0.33, 1.0)
			var mp := ThemeUtil.snap(Vector2(-5.0 + sin(ph * 7.0 + float(i)) * 5.0, -19.0 - ph * 16.0))
			var ma := sin(ph * PI) * 0.85 * _lit_blend
			if ma > 0.15:
				ThemeUtil.draw_px_rect(self, mp.x, mp.y, 2.0, 2.0, Color(hi.r, hi.g, hi.b, ma))

	if _burst > 0.0:
		var prog := 1.0 - _burst
		ThemeUtil.draw_px_ring(self, finial, int(lerpf(5.0, 20.0, prog)), Color(1.0, 0.99, 0.94, _burst * 0.88), 2)

	if not badges.is_empty():
		var spacing := 8.8
		var bw := badges.size() * spacing + 4.5
		draw_rect(Rect2(-4.0 - bw * 0.5, 2.0, bw, 10.0), Color(pal.frame_dark.r, pal.frame_dark.g, pal.frame_dark.b, 0.92))
		ThemeUtil.draw_badge_strip(self, Vector2(-4.0, 7.0), badges, 3.0, spacing, false, _t)
