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
		var step_t := floorf(_t * 12.0) / 12.0
		var pulse_px := 2 if sin(step_t * lerpf(2.2, 3.4, lvl)) > 0.0 else 0
		var flash_px := int(roundf(_pulse_flash * 5.0))
		var outer_rx := int(roundf(lerpf(18.0, 40.0, lvl))) + pulse_px + flash_px
		var outer_ry := int(roundf(lerpf(11.0, 22.0, lvl))) + pulse_px + flash_px
		var mid_rx := int(roundf(lerpf(12.0, 26.0, lvl))) + int(pulse_px / 2)
		var mid_ry := int(roundf(lerpf(8.0, 15.0, lvl))) + int(pulse_px / 2)
		var inner_rx := int(roundf(lerpf(7.0, 15.0, lvl)))
		var inner_ry := int(roundf(lerpf(5.0, 10.0, lvl)))
		var a_scale := clampf(lvl * 1.15, 0.0, 1.0)
		var sc := ThemeUtil.snap(center)
		ThemeUtil.draw_px_glow_box(self, sc, outer_rx, outer_ry, Color(color.r, color.g, color.b, 0.10 * a_scale))
		ThemeUtil.draw_px_glow_box(self, sc, mid_rx, mid_ry, Color(color.r, color.g, color.b, 0.16 * a_scale))
		ThemeUtil.draw_px_glow_box(self, sc, inner_rx, inner_ry, Color(color.r, color.g, color.b, 0.24 * a_scale))

	if _ripple < 0.99:
		var ease_r := 1.0 - pow(1.0 - _ripple, 2.4)
		var pad := floorf(2.0 + ease_r * 13.0)
		var rx0 := floorf(battery.position.x - pad)
		var ry0 := floorf(battery.position.y - pad)
		var rw := floorf(battery.size.x + pad * 2.0)
		var rh := floorf(battery.size.y + pad * 2.0)
		var rcol := Color(_ripple_color.r, _ripple_color.g, _ripple_color.b, (1.0 - _ripple) * 0.65)
		ThemeUtil.draw_px_rect(self, rx0, ry0, rw, 1.0, rcol)
		ThemeUtil.draw_px_rect(self, rx0, ry0 + rh - 1.0, rw, 1.0, rcol)
		ThemeUtil.draw_px_rect(self, rx0, ry0, 1.0, rh, rcol)
		ThemeUtil.draw_px_rect(self, rx0 + rw - 1.0, ry0, 1.0, rh, rcol)

	# 像素风切角锻铁+铜端子光感应器底座
	var px0 := floorf(panel.position.x)
	var py0 := floorf(panel.position.y)
	var pw := floorf(panel.size.x)
	var ph := floorf(panel.size.y)
	var border_tint := EDGE.lerp(color, clampf(lvl * 0.55 + _pulse_flash * 0.45, 0.0, 1.0))
	var iron_dark := Color("#161f1d")
	var iron_mid := Color("#2a3734")
	var brass_c := Color("#8c6b39").lerp(color, lvl * 0.4)

	ThemeUtil.draw_px_rect(self, px0 + 1.0, py0, pw - 2.0, ph, iron_dark)
	ThemeUtil.draw_px_rect(self, px0, py0 + 1.0, pw, ph - 2.0, iron_dark)
	ThemeUtil.draw_px_rect(self, px0 + 2.0, py0 + 2.0, pw - 4.0, ph - 4.0, INK)
	ThemeUtil.draw_px_rect(self, px0 + 2.0, py0 + 1.0, pw - 4.0, 1.0, border_tint)
	ThemeUtil.draw_px_rect(self, px0 + 2.0, py0 + ph - 2.0, pw - 4.0, 1.0, iron_mid)
	for rx in [px0 + 4.0, px0 + pw - 6.0]:
		for ry in [py0 + 4.0, py0 + ph - 6.0]:
			ThemeUtil.draw_px_rect(self, rx, ry, 2.0, 2.0, EDGE)

	# 像素风集光能量玻璃窗（取代平滑矩形扁平条）
	var bx0 := floorf(battery.position.x)
	var by0 := floorf(battery.position.y)
	var bw := floorf(battery.size.x)
	var bh := floorf(battery.size.y)
	ThemeUtil.draw_px_rect(self, bx0 - 1.0, by0 - 1.0, bw + 2.0, bh + 2.0, iron_dark)
	ThemeUtil.draw_px_rect(self, bx0, by0, bw, bh, EMPTY)
	ThemeUtil.draw_px_rect(self, bx0, by0, bw, 1.0, EDGE.lerp(color, _pulse_flash * 0.5))
	ThemeUtil.draw_px_rect(self, bx0, by0 + bh - 1.0, bw, 1.0, iron_mid)
	ThemeUtil.draw_px_rect(self, bx0, by0, 1.0, bh, iron_mid)
	# 右侧铜质集光端子
	ThemeUtil.draw_px_rect(self, bx0 + bw, floorf(center.y) - 3.0, 4.0, 6.0, iron_dark)
	ThemeUtil.draw_px_rect(self, bx0 + bw, floorf(center.y) - 2.0, 3.0, 4.0, brass_c)

	if _trail_level > lvl + 0.015:
		var trail_rect := Rect2(floorf(fill.position.x), floorf(fill.position.y), floorf(fill.size.x * _trail_level), floorf(fill.size.y))
		draw_rect(trail_rect, Color(color.r, color.g, color.b, 0.26))

	if lvl > 0.01:
		var cur_w := floorf(fill.size.x * lvl)
		var bar := Rect2(floorf(fill.position.x), floorf(fill.position.y), cur_w, floorf(fill.size.y))
		var alpha := lerpf(0.65, 0.90, lvl) + _pulse_flash * 0.10
		draw_rect(bar, Color(color.r, color.g, color.b, clampf(alpha, 0.0, 1.0)))
		# 玻璃内部晶格分节竖暗缝
		for seg_x in range(4, int(cur_w), 4):
			ThemeUtil.draw_px_rect(self, bar.position.x + float(seg_x), bar.position.y, 1.0, bar.size.y, Color(EMPTY.r, EMPTY.g, EMPTY.b, 0.45))
		ThemeUtil.draw_px_rect(self, bar.position.x, bar.position.y, cur_w, 1.0, Color(1.0, 0.98, 0.90, 0.34 * lvl))
		if cur_w > 6.0:
			var sweep_x := floorf(fposmod(_t * 28.0, cur_w + 8.0) - 4.0)
			var sx0 := clampf(sweep_x, 0.0, cur_w)
			var sx1 := clampf(sweep_x + 4.0, 0.0, cur_w)
			if sx1 > sx0 + 0.5:
				ThemeUtil.draw_px_rect(self, bar.position.x + sx0, bar.position.y, sx1 - sx0, bar.size.y, Color(1.0, 0.97, 0.88, 0.24))
		var moving := absf(float(charge) * 0.5 - lvl) > 0.01
		if moving or _pulse_flash > 0.05:
			var edge_x := bar.end.x - 2.0
			ThemeUtil.draw_px_rect(self, maxf(bar.position.x, edge_x), bar.position.y, 2.0, bar.size.y, Color(1.0, 0.98, 0.90, 0.82))
		ThemeUtil.draw_px_glow_box(self, center, int(bw * 0.5) + 2, int(bh * 0.5) + 2, Color(color.r, color.g, color.b, lerpf(0.10, 0.22, lvl) + _pulse_flash * 0.18))

	var threshold_x := floorf(fill.position.x + 14.0 * sensor.trigger_at)
	var tick_col := FULL if active_now else EDGE
	ThemeUtil.draw_px_rect(self, threshold_x - 2.0, by0 - 3.0, 5.0, 2.0, tick_col)
	ThemeUtil.draw_px_rect(self, threshold_x, by0 - 1.0, 1.0, 2.0, tick_col)

	# 关联符文：左侧对外输出开关符文，右侧定向火盆输入符文
	var badges := ThemeUtil.get_badges(sensor, "switch")
	if not badges.is_empty():
		ThemeUtil.draw_badge_strip(self, center + Vector2(-24.0, 0.0), badges, 3.2, 8.5, true, _t)
	var in_badges := ThemeUtil.get_badges(sensor, "light_link")
	if not in_badges.is_empty():
		ThemeUtil.draw_badge_strip(self, center + Vector2(24.0, 0.0), in_badges, 3.0, 8.2, true, _t)
