@tool
extends Node2D

const IRON := Color("#3b4a46")
const EDGE := Color("#6d8078")
const COAL := Color("#5a2a1e")
const SPARK := Color("#ffd9a0")
const WARM := Color("#f2c785")
const FLAME := Color("#ff9a3c")
const ThemeUtil = preload("res://graybox/view/theme.gd")
var _t := 0.0
var _fade := 0.0
var _can_power := false
var _burn_remaining := 0.0

func _process(delta: float) -> void:
	_t += delta
	_fade = get_parent().flame
	_can_power = bool(get_parent().get("can_power"))
	_burn_remaining = get_parent().burn_time_fraction()
	queue_redraw()

func _draw() -> void:
	var iron_dark := Color("#161f1d")
	for side: float in [-1.0, 0.0, 1.0]:
		var tx := floorf(side * 10.0)
		ThemeUtil.draw_px_rect(self, tx - 2.0, -7.0, 4.0, 5.0, iron_dark)
		ThemeUtil.draw_px_rect(self, tx - 1.0, -7.0, 2.0, 5.0, IRON)
		ThemeUtil.draw_px_rect(self, tx - 2.0 + side * 2.0, -2.0, 4.0, 2.0, iron_dark)
		ThemeUtil.draw_px_rect(self, tx - 1.0 + side * 2.0, -2.0, 2.0, 2.0, EDGE)

	# 雕边像素锻铁火盆盆体 + 四点铆钉 + 深炭盆口
	ThemeUtil.draw_px_rect(self, -15.0, -20.0, 30.0, 5.0, iron_dark)
	ThemeUtil.draw_px_rect(self, -14.0, -19.0, 28.0, 3.0, EDGE)
	ThemeUtil.draw_px_rect(self, -13.0, -15.0, 26.0, 5.0, IRON)
	ThemeUtil.draw_px_rect(self, -11.0, -10.0, 22.0, 4.0, IRON)
	ThemeUtil.draw_px_rect(self, -9.0, -6.0, 18.0, 2.0, iron_dark)
	ThemeUtil.draw_px_rect(self, -12.0, -18.0, 24.0, 2.0, COAL)
	for rx in [-10.0, 0.0, 10.0]:
		ThemeUtil.draw_px_rect(self, rx - 1.0, -14.0, 2.0, 2.0, iron_dark)

	var ember := COAL.lerp(FLAME, _fade * 0.65)
	for i in 4:
		ThemeUtil.draw_px_rect(self, -10.0 + float(i) * 6.0, -20.0, 3.0, 2.0, ember)

	var parent := get_parent()
	var badges := ThemeUtil.get_badges(parent, "light_link")
	if not badges.is_empty():
		if parent != null and not parent.get_meta(&"renders_own_badges", false):
			parent.set_meta(&"renders_own_badges", true)
		ThemeUtil.draw_badge_strip(self, Vector2(0.0, -10.0), badges, 3.0, 8.2, false, _t)

	if _fade <= 0.001:
		ThemeUtil.draw_px_rect(self, -2.0, -19.0, 4.0, 2.0, Color(COAL.r, COAL.g, COAL.b, 0.72))
		return

	var step_f := floorf(_t * 12.0)
	var step_t := step_f / 12.0
	if _can_power:
		ThemeUtil.draw_px_glow_box(self, Vector2(0.0, -21.0), int(14.0 * _fade), int(12.0 * _fade), Color(WARM.r, WARM.g, WARM.b, 0.14 * _fade))
		ThemeUtil.draw_px_ring(self, Vector2(0.0, -22.0), int(roundf(13.0 + sin(step_t * 6.0))), Color(SPARK.r, SPARK.g, SPARK.b, 0.45), 2)
	else:
		ThemeUtil.draw_px_glow_box(self, Vector2(0.0, -21.0), int(10.0 * _fade), int(9.0 * _fade), Color(FLAME.r, FLAME.g, FLAME.b, 0.28 * _fade))
	var fh := floorf(22.0 * _fade)
	var fw := floorf(10.0 * _fade)
	var sw0 := floorf(sin(step_t * 7.0) * 2.0)
	var sw1 := floorf(sin(step_t * 9.5 + 1.1) * 2.0)
	var sw2 := floorf(sin(step_t * 12.0 + 2.3) * 2.0)
	ThemeUtil.draw_px_rect(self, -fw + sw0 * 0.5, -18.0 - fh * 0.42, fw * 2.0, fh * 0.42, Color(FLAME.r, FLAME.g, FLAME.b, 0.85))
	ThemeUtil.draw_px_rect(self, -fw * 0.65 + sw1, -18.0 - fh * 0.78, fw * 1.3, fh * 0.42, Color(FLAME.r, FLAME.g, FLAME.b, 0.78))
	ThemeUtil.draw_px_rect(self, -2.0 + sw2, -18.0 - fh, 4.0, maxf(3.0, fh * 0.28), Color(WARM.r, WARM.g, WARM.b, 0.88))
	var mw := maxf(3.0, floorf(fw * 0.62))
	ThemeUtil.draw_px_rect(self, -mw + sw1 * 0.5, -18.0 - fh * 0.54, mw * 2.0, fh * 0.54, Color(WARM.r, WARM.g, WARM.b, 0.92))
	var cw := maxf(2.0, floorf(fw * 0.35))
	ThemeUtil.draw_px_rect(self, -cw, -18.0 - fh * 0.28, cw * 2.0, maxf(2.0, fh * 0.28), SPARK)

	for i in 3:
		var ph := fmod(step_t * 0.8 + float(i) * 0.33, 1.0)
		var pos := ThemeUtil.snap(Vector2(sin(ph * 9.0 + float(i)) * 5.0, -21.0 - ph * 19.0))
		var sa := (1.0 - ph) * 0.9 * _fade
		if sa > 0.12:
			ThemeUtil.draw_px_rect(self, pos.x, pos.y, 2.0, 2.0, Color(SPARK.r, SPARK.g, SPARK.b, sa))

	if _burn_remaining > 0.0:
		var center := Vector2(17.0, -12.0)
		var start := -PI * 0.5
		ThemeUtil.draw_px_rect(self, center.x - 4.0, center.y - 5.0, 8.0, 10.0, IRON)
		ThemeUtil.draw_px_rect(self, center.x - 5.0, center.y - 4.0, 10.0, 8.0, IRON)
		draw_arc(center, 3.5, start, start + TAU, 12, EDGE, 1.0, false)
		draw_arc(center, 3.5, start, start + TAU * _burn_remaining, 12, WARM, 1.5, false)
