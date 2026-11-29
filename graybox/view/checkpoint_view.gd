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
	var pal := ThemeUtil.palette(get_parent())
	var col := UNLIT_COLOR.lerp(LIT_COLOR, _lit_blend)
	var hi := col.lightened(0.32)
	var breath := 0.88 + 0.12 * sin(_t * 3.0)

	# 1. 柔光光晕（点亮后显著增强，像黑暗中的小风灯）
	var halo_r := lerpf(11.0, 22.0, _lit_blend) * breath
	var halo_a := lerpf(0.08, 0.18, _lit_blend)
	draw_circle(Vector2(-4.5, -16.0), halo_r, Color(col.r, col.g, col.b, halo_a))
	draw_circle(Vector2(-4.5, -16.0), halo_r * 0.52, Color(hi.r, hi.g, hi.b, halo_a * 1.4))

	# 2. 底座与细铁柱
	draw_rect(Rect2(-9.5, 12.5, 10.0, 3.0), pal.frame_dark)
	draw_rect(Rect2(-8.0, 11.0, 7.0, 2.0), pal.frame_mid)
	draw_rect(Rect2(-5.8, -16.0, 2.6, 28.0), pal.frame_mid)
	draw_line(Vector2(-5.2, -16.0), Vector2(-5.2, 12.0), pal.frame_light, 1.0)

	# 3. 随微风轻摆的燕尾旗布（分段正弦波动）
	var w1 := sin(_t * 3.4) * 1.1
	var w2 := sin(_t * 3.4 - 1.1) * 1.9
	var flag_pts := PackedVector2Array([
		Vector2(-3.2, -14.5),
		Vector2(4.0, -14.2 + w1 * 0.7),
		Vector2(13.5, -13.5 + w2),
		Vector2(9.2, -9.5 + w2 * 0.75),
		Vector2(13.0, -5.2 + w2),
		Vector2(4.0, -5.4 + w1 * 0.7),
		Vector2(-3.2, -5.0),
	])
	draw_colored_polygon(flag_pts, col)
	# 旗面上沿柔和亮边
	draw_polyline(PackedVector2Array([
		Vector2(-3.2, -14.2), Vector2(4.0, -13.9 + w1 * 0.7), Vector2(13.2, -13.3 + w2),
	]), Color(hi.r, hi.g, hi.b, 0.8), 1.1, true)
	draw_polyline(PackedVector2Array([
		Vector2(-3.2, -14.5), Vector2(13.5, -13.5 + w2), Vector2(9.2, -9.5 + w2 * 0.75),
		Vector2(13.0, -5.2 + w2), Vector2(-3.2, -5.0),
	]), Color(pal.frame_dark.r, pal.frame_dark.g, pal.frame_dark.b, 0.55), 1.0, true)

	# 4. 柱顶玻璃微光灯头
	var finial := Vector2(-4.5, -17.5)
	draw_circle(finial, 3.4, pal.frame_dark)
	draw_circle(finial, 2.3, col)
	draw_circle(finial + Vector2(-0.6, -0.6), 1.0, Color(1.0, 0.99, 0.94, 0.9))

	# 5. 点亮后的缓升小光点 + 激活瞬间扩散环
	if _lit_blend > 0.2:
		for i in 3:
			var ph := fmod(_t * 0.45 + i * 0.33, 1.0)
			var mp := Vector2(-4.5 + sin(ph * 7.0 + i) * 6.0, -16.0 - ph * 18.0)
			draw_circle(mp, 1.25 * (1.0 - ph * 0.5), Color(hi.r, hi.g, hi.b, sin(ph * PI) * 0.8 * _lit_blend))

	if _burst > 0.0:
		var prog := 1.0 - _burst
		draw_arc(finial, lerpf(4.0, 24.0, prog), 0.0, TAU, 22, Color(1.0, 0.99, 0.94, _burst * 0.85), 1.8 * _burst, true)
