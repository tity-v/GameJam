@tool
extends Node2D
## 光感应器视图。

const INK := Color("#232f2c")
const EDGE := Color("#6d8078")
const EMPTY := Color("#151d1b")
const HALF := Color("#83b3a9")
const FULL := Color("#efc47d")
const ThemeUtil = preload("res://graybox/view/theme.gd")
const Data = preload("res://graybox/db/light_components.gd")

var _t := 0.0
var _display_level := 0.0
var _trail_level := 0.0
var _prev_charge := -1
var _prev_active := false
var _pulse_flash := 0.0
var _ripple := 1.0
var _ripple_color := FULL


func _ready() -> void:
	if get_parent() != null:
		get_parent().set_meta(&"renders_own_badges", true)
	if not Engine.is_editor_hint():
		add_to_group("decorative_light")


## 电池的微光只用于表现，不进入机关光照判定；半径随平滑电量过渡。
func visual_glow() -> Vector4:
	var sensor := get_parent()
	var lvl := _display_level if not Engine.is_editor_hint() else float(sensor.charge) * 0.5
	# 断电即关闭黑幕照明，面板自身仍绘制电量回落和余晖。
	if sensor.charge == 0 or lvl <= 0.02:
		return Vector4.ZERO
	var center: Vector2 = sensor.to_global(sensor.detection_offset)
	var r_in := lerpf(12.0, 32.0, lvl) + _pulse_flash * 6.0
	var r_out := lerpf(28.0, 74.0, lvl) + _pulse_flash * 14.0
	return Vector4(center.x, center.y, r_in, r_out)


func _process(delta: float) -> void:
	_t += delta
	var sensor := get_parent()
	if sensor != null:
		var charge: int = sensor.charge
		var target := clampf(float(charge) * 0.5, 0.0, 1.0)
		if Engine.is_editor_hint():
			_display_level = target
			_trail_level = target
		else:
			if _prev_charge < 0:
				_prev_charge = charge
				_prev_active = sensor.active
				_display_level = target
				_trail_level = target
			else:
				if charge != _prev_charge:
					if charge > _prev_charge:
						_pulse_flash = 1.0
						_ripple = 0.0
						_ripple_color = FULL if charge >= Data.Strength.FULL else HALF
					else:
						_pulse_flash = maxf(_pulse_flash, 0.35)
					_prev_charge = charge
				if sensor.active and not _prev_active:
					_pulse_flash = 1.0
					_ripple = 0.0
					_ripple_color = FULL
				_prev_active = sensor.active

			var rate := 8.5 if target >= _display_level else 5.2
			_display_level = lerpf(_display_level, target, 1.0 - exp(-delta * rate))
			if absf(_display_level - target) < 0.004:
				_display_level = target

			if _trail_level < _display_level:
				_trail_level = _display_level
			else:
				_trail_level = lerpf(_trail_level, _display_level, 1.0 - exp(-delta * 2.4))

			_pulse_flash = maxf(0.0, _pulse_flash - delta * 2.8)
			if _ripple < 1.0:
				_ripple = minf(1.0, _ripple + delta * 2.4)
	queue_redraw()


func _draw() -> void:
	var sensor := get_parent()
	var charge: int = sensor.charge
	var center: Vector2 = sensor.detection_offset
	var panel := Rect2(center - Vector2(32, 11), Vector2(64, 22))
	var battery := Rect2(center - Vector2(17, 6), Vector2(32, 12))
	var fill := battery.grow(-2.0)

	var lvl := clampf(_display_level, 0.0, 1.0)
	var color := HALF.lerp(FULL, smoothstep(0.45, 0.92, lvl))
	var active_now: bool = sensor.active

	if lvl > 0.02:
		var pulse := 0.5 + 0.5 * sin(_t * lerpf(2.2, 3.4, lvl))
		var outer_r := lerpf(18.0, 42.0, lvl) + pulse * 2.5 + _pulse_flash * 5.0
		var mid_r := lerpf(12.0, 27.0, lvl) + pulse * 1.5
		var inner_r := lerpf(7.0, 15.0, lvl) + pulse * 0.8
		var a_scale := clampf(lvl * 1.15, 0.0, 1.0)
		draw_circle(center, outer_r, Color(color.r, color.g, color.b, 0.10 * a_scale))
		draw_circle(center, mid_r, Color(color.r, color.g, color.b, 0.16 * a_scale))
		draw_circle(center, inner_r, Color(color.r, color.g, color.b, 0.24 * a_scale))

	if _ripple < 0.99:
		var ease_r := 1.0 - pow(1.0 - _ripple, 2.4)
		var ring_rect := battery.grow(2.0 + ease_r * 13.0)
		draw_rect(ring_rect, Color(_ripple_color.r, _ripple_color.g, _ripple_color.b, (1.0 - _ripple) * 0.65), false, 1.5)

	draw_rect(panel, INK)
	var border_tint := EDGE.lerp(color, clampf(lvl * 0.55 + _pulse_flash * 0.45, 0.0, 1.0))
	draw_rect(panel, border_tint, false)
	for x in [-27.0, 27.0]:
		draw_circle(center + Vector2(x, 0), 1.7, EDGE)

	draw_rect(battery, EMPTY)
	draw_rect(battery, EDGE.lerp(color, _pulse_flash * 0.5), false)
	draw_rect(Rect2(battery.end.x, center.y - 3.0, 4, 6), EDGE.lerp(color, lvl * 0.6))

	if _trail_level > lvl + 0.015:
		var trail_rect := Rect2(fill.position, Vector2(fill.size.x * _trail_level, fill.size.y))
		draw_rect(trail_rect, Color(color.r, color.g, color.b, 0.28))

	if lvl > 0.01:
		var cur_w := fill.size.x * lvl
		var bar := Rect2(fill.position, Vector2(cur_w, fill.size.y))
		var alpha := lerpf(0.62, 0.88, lvl) + _pulse_flash * 0.12
		draw_rect(bar, Color(color.r, color.g, color.b, clampf(alpha, 0.0, 1.0)))
		draw_rect(Rect2(bar.position.x, bar.position.y, cur_w, 1.5), Color(1.0, 0.98, 0.90, 0.30 * lvl))
		if cur_w > 6.0:
			var sweep_x := fposmod(_t * 28.0, cur_w + 8.0) - 4.0
			var sx0 := clampf(sweep_x, 0.0, cur_w)
			var sx1 := clampf(sweep_x + 4.0, 0.0, cur_w)
			if sx1 > sx0 + 0.5:
				draw_rect(Rect2(bar.position.x + sx0, bar.position.y, sx1 - sx0, bar.size.y), Color(1.0, 0.97, 0.88, 0.24))
		var moving := absf(float(charge) * 0.5 - lvl) > 0.01
		if moving or _pulse_flash > 0.05:
			var edge_x := bar.end.x - 1.5
			draw_rect(Rect2(maxf(bar.position.x, edge_x), bar.position.y, 2.0, bar.size.y), Color(1.0, 0.98, 0.90, 0.78))
		draw_rect(battery.grow(1.5), Color(color.r, color.g, color.b, lerpf(0.14, 0.28, lvl) + _pulse_flash * 0.24), false, 1.5)

	var threshold_x: float = fill.position.x + 14.0 * sensor.trigger_at
	var tick := Vector2(threshold_x, battery.position.y - 2.0)
	var tick_col := FULL if active_now else EDGE
	draw_line(tick - Vector2(2.5, 0.0), tick + Vector2(2.5, 0.0), tick_col, 1.5 if active_now else 1.0)

	# 关联符文：左侧对外输出开关符文，右侧定向火盆输入符文
	var badges := ThemeUtil.get_badges(sensor, "switch")
	if not badges.is_empty():
		ThemeUtil.draw_badge_strip(self, center + Vector2(-24.0, 0.0), badges, 3.2, 8.5, true, _t)
	var in_badges := ThemeUtil.get_badges(sensor, "light_link")
	if not in_badges.is_empty():
		ThemeUtil.draw_badge_strip(self, center + Vector2(24.0, 0.0), in_badges, 3.0, 8.2, true, _t)
