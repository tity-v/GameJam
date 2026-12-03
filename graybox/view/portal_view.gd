@tool
extends Node2D
## 传送门本体的独立视觉与动效层（传送判定与开关逻辑仍在 portal.gd）。
## 外观：
## - 细长拱形金属石柱门框 + 《蔚蓝》风格的流体微光帷幕、缓旋能量环、上升光丝。
## - 抵消父节点非等比缩放（兼容货运小传送门如 Deposit），保证符文与弧线绝不压扁。
## - 传送瞬间爆发柔和环形涟漪。
## - 关联标识直接嵌在本体：顶部拱冠嵌「传送门配对符文」（与落点光阵同色同形），
##   若受开关控制则在底座嵌「开关关联符文凹槽」，两类关系彻底不混淆。

const ThemeUtil = preload("res://graybox/view/theme.gd")

var _t := 0.0
var _open_blend := 1.0
var _burst := 0.0
var _prev_occupied_count := 0
var _prev_enabled := true


func _ready() -> void:
	var parent := get_parent()
	if parent != null:
		parent.set_meta(&"renders_own_badges", true)
		if not Engine.is_editor_hint():
			var face := parent.get_node_or_null("Face") as CanvasItem
			if face != null:
				face.visible = false
			_prev_enabled = parent.get("enabled") == true


func _process(delta: float) -> void:
	_t += delta
	var parent := get_parent()
	if parent == null:
		return
	var is_open: bool = true if Engine.is_editor_hint() else (parent.get("recorded_open") == true)
	_open_blend = lerpf(_open_blend, 1.0 if is_open else 0.0, 1.0 - exp(-delta * 6.5))
	if not Engine.is_editor_hint():
		var occ: Dictionary = parent.get("occupied") if "occupied" in parent else {}
		var en: bool = parent.get("enabled") == true
		if occ.size() > _prev_occupied_count or (_prev_enabled and not en):
			_burst = 1.0
		_prev_occupied_count = occ.size()
		_prev_enabled = en
	if _burst > 0.0:
		_burst = maxf(0.0, _burst - delta * 2.4)
	queue_redraw()


func _draw() -> void:
	var parent := get_parent() as Node2D
	if parent == null:
		return
	var s := parent.scale
	var sx := absf(s.x) if absf(s.x) > 0.001 else 1.0
	var sy := absf(s.y) if absf(s.y) > 0.001 else 1.0
	var hw := 16.0 * sx
	var hh := 32.0 * sy
	var compact := hh < 18.0 or hw < 12.0

	# 在世界比例空间里绘制，避免缩小后的货运门产生挤压失真。
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0 / sx, 1.0 / sy))

	var pal := ThemeUtil.palette(parent)
	var portal_badges := ThemeUtil.get_badges(parent, "portal")
	var switch_badges := ThemeUtil.get_badges(parent, "switch")

	# 传送门能量色：若有配对符文色则以它为主，略微融合柔和天青/暮紫保持唯美统一。
	var base_tint := Color("#88d8f5")
	if not portal_badges.is_empty():
		base_tint = (portal_badges[0].color as Color).lerp(Color("#d9f2ff"), 0.16)
	var core_tint := base_tint.lightened(0.38)
	var deep_tint := base_tint.darkened(0.55)

	var lit := _open_blend
	var step_f := floorf(_t * 12.0)
	var step_t := step_f / 12.0
	var breath := 0.90 + 0.10 * sin(step_t * 2.8)
	var glow_px := 1 if (lit > 0.02 and sin(step_t * 2.8) > 0.0) else 0

	var vw := floorf(maxf(5.0, hw - 3.0))
	var vh := floorf(maxf(8.0, hh - 4.0))

	if lit > 0.02:
		ThemeUtil.draw_px_glow_box(self, Vector2.ZERO, int(hw) + 6 + glow_px, int(hh) + 5 + glow_px, Color(base_tint.r, base_tint.g, base_tint.b, 0.08 * lit))
		ThemeUtil.draw_px_glow_box(self, Vector2.ZERO, int(hw) + 2, int(hh) + 2, Color(base_tint.r, base_tint.g, base_tint.b, 0.13 * lit))

		var bg_col := Color(deep_tint.r, deep_tint.g, deep_tint.b, 0.86 * lit)
		ThemeUtil.draw_px_rect(self, -vw + 2.0, -vh, vw * 2.0 - 4.0, vh * 2.0, bg_col)
		ThemeUtil.draw_px_rect(self, -vw, -vh + 2.0, vw * 2.0, vh * 2.0 - 2.0, bg_col)

		var row_y := -vh + 2.0
		var row_idx := 0
		while row_y <= vh - 3.0:
			var y_norm := clampf(absf(row_y) / maxf(1.0, vh), 0.0, 1.0)
			var arch_trim := 2.0 if row_y < -vh + 5.0 else 0.0
			var wave := floorf(sin(float(row_idx) * 0.65 - step_f * 0.42) * 1.5)
			var half_band := maxf(2.0, vw * (1.0 - 0.18 * y_norm * y_norm) - arch_trim + wave)
			ThemeUtil.draw_px_rect(
				self,
				-half_band,
				row_y,
				half_band * 2.0,
				2.0,
				Color(base_tint.r, base_tint.g, base_tint.b, (0.34 + 0.14 * float(row_idx % 2)) * lit)
			)
			var core_half := maxf(1.0, floorf(half_band * 0.45) + (1.0 if ((row_idx + int(step_f)) % 4 == 0) else 0.0))
			ThemeUtil.draw_px_rect(
				self,
				-core_half,
				row_y,
				core_half * 2.0,
				2.0,
				Color(core_tint.r, core_tint.g, core_tint.b, 0.54 * lit * breath)
			)
			row_y += 2.0
			row_idx += 1

		for k in 2:
			var a0 := step_t * (1.7 + float(k) * 0.5) + float(k) * PI
			ThemeUtil.draw_px_arc_dots(self, Vector2.ZERO, vw * 0.70, vh * 0.64, a0, a0 + 1.85, Color(1.0, 0.99, 0.95, 0.44 * lit), 2)

		ThemeUtil.draw_px_rect(self, -vw, -vh + 2.0, 1.0, vh * 2.0 - 3.0, Color(core_tint.r, core_tint.g, core_tint.b, 0.35 * lit))
		ThemeUtil.draw_px_rect(self, vw - 1.0, -vh + 2.0, 1.0, vh * 2.0 - 3.0, Color(core_tint.r, core_tint.g, core_tint.b, 0.35 * lit))

		var mote_count := 2 if compact else 4
		for i in mote_count:
			var ph := fmod(step_t * 0.50 + float(i) / float(mote_count), 1.0)
			var mx := floorf(sin(ph * TAU + float(i) * 2.0) * maxf(2.0, vw - 3.0))
			var my := floorf(lerpf(vh - 4.0, -vh + 4.0, ph))
			var ma := sin(ph * PI) * 0.90 * lit
			if ma > 0.15:
				if i == 0 and int(step_f) % 6 < 3:
					ThemeUtil.draw_px_sparkle(self, Vector2(mx, my), 1, Color(base_tint.r, base_tint.g, base_tint.b, ma * 0.7), Color(1.0, 0.98, 0.94, ma))
				else:
					ThemeUtil.draw_px_rect(self, mx, my, 2.0, 2.0, Color(1.0, 0.98, 0.94, ma))

	var frame_c: Color = pal.frame_mid
	var dark_c: Color = pal.frame_dark
	var hi_c: Color = (pal.frame_light as Color).lerp(base_tint, 0.30 * lit)
	var pylon_w := 2.0 if compact else 3.0
	for side: float in [-1.0, 1.0]:
		var x: float = floorf(side * hw - (pylon_w if side > 0.0 else 0.0))
		ThemeUtil.draw_px_rect(self, x - 1.0, -hh + 3.0, pylon_w + 2.0, hh * 2.0 - 6.0, dark_c)
		ThemeUtil.draw_px_rect(self, x, -hh + 3.0, pylon_w, hh * 2.0 - 6.0, frame_c)
		var hi_x := x + (0.0 if side > 0.0 else pylon_w - 1.0)
		ThemeUtil.draw_px_rect(self, hi_x, -hh + 4.0, 1.0, hh * 2.0 - 8.0, hi_c)
	ThemeUtil.draw_px_rect(self, -hw + 2.0, -hh - 1.0, hw * 2.0 - 4.0, 2.0, dark_c)
	ThemeUtil.draw_px_rect(self, -hw - 1.0, -hh + 1.0, hw * 2.0 + 2.0, 3.0, dark_c)
	ThemeUtil.draw_px_rect(self, -hw, -hh + 1.0, hw * 2.0, 2.0, frame_c)
	ThemeUtil.draw_px_rect(self, -hw + 3.0, -hh, hw * 2.0 - 6.0, 1.0, hi_c)
	ThemeUtil.draw_px_rect(self, -hw - 2.0, hh - 4.0, hw * 2.0 + 4.0, 4.0, dark_c)
	ThemeUtil.draw_px_rect(self, -hw - 1.0, hh - 3.0, hw * 2.0 + 2.0, 2.0, frame_c)
	ThemeUtil.draw_px_rect(self, -hw - 1.0, hh - 3.0, hw * 2.0 + 2.0, 1.0, hi_c)

	if not portal_badges.is_empty():
		var crown_y := -hh - (4.0 if compact else 6.0)
		var r := 3.6 if compact else 4.2
		if portal_badges.size() == 1:
			ThemeUtil.draw_rune_socket(self, Vector2(0.0, crown_y), portal_badges[0], r, _t, true)
		else:
			ThemeUtil.draw_badge_strip(self, Vector2(0.0, crown_y), portal_badges, r * 0.88, r * 2.4, false, _t)

	if not switch_badges.is_empty():
		var base_r := 3.0 if compact else 3.6
		ThemeUtil.draw_badge_strip(self, Vector2(0.0, hh - 1.0), switch_badges, base_r, base_r * 2.4, false, _t)

	if _burst > 0.0:
		var prog := 1.0 - _burst
		var r_burst := int(lerpf(minf(hw, hh) * 0.5, maxf(hw, hh) * 1.25, prog))
		ThemeUtil.draw_px_ring(self, Vector2.ZERO, r_burst, Color(1.0, 0.99, 0.94, _burst * 0.88), 2)
		for d_vec in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			var sp := ThemeUtil.snap(d_vec * float(r_burst) * 0.78)
			ThemeUtil.draw_px_rect(self, sp.x, sp.y, 2.0, 2.0, Color(core_tint.r, core_tint.g, core_tint.b, _burst))
