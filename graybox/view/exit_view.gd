@tool
extends Node2D
## 出口（exit / open_exit）的独立视觉与动效层（通关触发逻辑仍在 open_exit.gd / level_exit.gd）。
## 外观：呼应通关门插画（ui_result_door）的拱顶石板门框；
## 未开启时呈深沉百叶暗门，开启后溢散出温润奶白薄荷/微金色柔光、地面斜向光影与缓升光尘。

const ThemeUtil = preload("res://graybox/view/theme.gd")

var _t := 0.0
var _open_blend := 0.0


func _ready() -> void:
	var parent := get_parent()
	if parent != null:
		parent.set_meta(&"renders_own_badges", true)
		_open_blend = 1.0 if parent.get("active") == true else 0.0
		if not Engine.is_editor_hint():
			var patch := parent.get_node_or_null("Patch") as CanvasItem
			if patch != null:
				patch.visible = false


func _process(delta: float) -> void:
	_t += delta
	var parent := get_parent()
	var is_open: bool = true if Engine.is_editor_hint() else (parent != null and parent.get("active") == true)
	_open_blend = move_toward(_open_blend, 1.0 if is_open else 0.0, delta * 3.2)
	queue_redraw()


func _draw() -> void:
	var parent := get_parent() as Node2D
	if parent == null or not "block_size" in parent:
		return
	var sz: Vector2 = parent.block_size
	var w := floorf(sz.x)
	var h := floorf(sz.y)
	var cx := floorf(w * 0.5)
	var pal := ThemeUtil.palette(parent)
	var step_f := floorf(_t * 12.0)
	var step_t := step_f / 12.0
	var breath := 0.90 + 0.10 * sin(step_t * 2.4)
	var glow_px := 1 if sin(step_t * 2.4) > 0.0 else 0
	var lit := _open_blend

	var f_dark: Color = pal.frame_dark
	var f_mid: Color = pal.frame_mid
	var f_light: Color = pal.frame_light
	var p_base: Color = pal.panel_base
	var p_hi: Color = pal.panel_hi
	var accent_c: Color = pal.accent
	var warm_c: Color = pal.warm

	if lit > 0.02:
		var glow_col: Color = accent_c.lerp(Color("#fff2cf"), 0.52)
		ThemeUtil.draw_px_glow_box(self, Vector2(cx, floorf(h * 0.5)), int(w * 0.5) + 8 + glow_px, int(h * 0.5) + 6 + glow_px, Color(glow_col.r, glow_col.g, glow_col.b, 0.08 * lit))
		ThemeUtil.draw_px_glow_box(self, Vector2(cx, floorf(h * 0.5)), int(w * 0.5) + 3, int(h * 0.5) + 3, Color(glow_col.r, glow_col.g, glow_col.b, 0.13 * lit))
		ThemeUtil.draw_px_rect(self, 2.0, h, w - 4.0, 2.0, Color(glow_col.r, glow_col.g, glow_col.b, 0.24 * lit * breath))
		ThemeUtil.draw_px_rect(self, -3.0, h + 2.0, w + 6.0, 2.0, Color(glow_col.r, glow_col.g, glow_col.b, 0.16 * lit * breath))
		ThemeUtil.draw_px_rect(self, -7.0, h + 4.0, w + 14.0, 2.0, Color(glow_col.r, glow_col.g, glow_col.b, 0.09 * lit * breath))

	ThemeUtil.draw_px_rect(self, -3.0, -4.0, w + 6.0, h + 4.0, f_dark)
	ThemeUtil.draw_px_rect(self, -2.0, -3.0, w + 4.0, h + 3.0, f_mid)
	ThemeUtil.draw_px_rect(self, -5.0, -6.0, w + 10.0, 4.0, f_dark)
	ThemeUtil.draw_px_rect(self, -4.0, -5.0, w + 8.0, 3.0, f_light)
	ThemeUtil.draw_px_rect(self, -4.0, -5.0, w + 8.0, 1.0, Color(p_hi.r, p_hi.g, p_hi.b, 0.85))
	ThemeUtil.draw_px_rect(self, -4.0, h - 5.0, 6.0, 5.0, f_dark)
	ThemeUtil.draw_px_rect(self, w - 2.0, h - 5.0, 6.0, 5.0, f_dark)

	var in_x := 4.0
	var in_y := 4.0
	var in_w := maxf(6.0, w - 8.0)
	var in_h := maxf(8.0, h - 4.0)
	var dark_in: Color = f_dark.darkened(0.25)
	ThemeUtil.draw_px_rect(self, in_x, in_y, in_w, in_h, dark_in)

	if lit < 0.99:
		var shut_a := 1.0 - lit
		var door_col := Color(p_base.r, p_base.g, p_base.b, 0.65 * shut_a)
		var trim_dark := Color(dark_in.r, dark_in.g, dark_in.b, 0.85 * shut_a)
		var rim_hi := Color(f_light.r, f_light.g, f_light.b, 0.35 * shut_a)
		ThemeUtil.draw_px_rect(self, in_x + 1.0, in_y + 1.0, in_w - 2.0, in_h - 2.0, door_col)
		ThemeUtil.draw_px_rect(self, cx, in_y + 1.0, 1.0, in_h - 2.0, trim_dark)
		for side: float in [-1.0, 1.0]:
			var px0 := in_x + 3.0 if side < 0.0 else cx + 2.0
			var pw := maxf(3.0, floorf(in_w * 0.5) - 4.0)
			if pw >= 3.0 and in_h >= 24.0:
				draw_rect(Rect2(px0, in_y + 4.0, pw, floorf(in_h * 0.36)), trim_dark, false, 1.0)
				draw_rect(Rect2(px0, in_y + floorf(in_h * 0.52), pw, floorf(in_h * 0.36)), trim_dark, false, 1.0)
				ThemeUtil.draw_px_rect(self, px0, in_y + 4.0, pw, 1.0, rim_hi)
		var ring_y := in_y + floorf(in_h * 0.46)
		ThemeUtil.draw_px_rect(self, cx - 3.0, ring_y, 2.0, 2.0, Color(warm_c.r, warm_c.g, warm_c.b, 0.72 * shut_a))
		ThemeUtil.draw_px_rect(self, cx + 2.0, ring_y, 2.0, 2.0, Color(warm_c.r, warm_c.g, warm_c.b, 0.72 * shut_a))

	if lit > 0.02:
		var top_col: Color = accent_c.lerp(Color("#d9ece6"), 0.38)
		var bot_col: Color = Color("#f6e7c4").lerp(warm_c, 0.25)
		var row_y := in_y + 1.0
		var bot_lim := in_y + in_h - 1.0
		var bands := maxi(1, int(ceilf((in_h - 2.0) / 4.0)))
		var band_i := 0
		while row_y < bot_lim:
			var t0 := float(band_i) / float(bands)
			var col := top_col.lerp(bot_col, t0)
			var rh := minf(4.0, bot_lim - row_y)
			ThemeUtil.draw_px_rect(self, in_x + 1.0, row_y, in_w - 2.0, rh, Color(col.r, col.g, col.b, (0.64 + 0.18 * breath) * lit))
			row_y += 4.0
			band_i += 1
		var core_w := maxf(4.0, floorf(in_w * 0.44)) + (2.0 if glow_px == 1 else 0.0)
		ThemeUtil.draw_px_rect(self, cx - floorf(core_w * 0.5), in_y + 5.0, core_w, in_h - 5.0, Color(1.0, 0.98, 0.92, 0.30 * lit * breath))
		for wi in 2:
			var wph := fmod(step_t * 0.32 + float(wi) * 0.5, 1.0)
			var wy := floorf(lerpf(in_y + in_h - 3.0, in_y + 5.0, wph))
			ThemeUtil.draw_px_rect(self, in_x + 2.0, wy, in_w - 4.0, 2.0, Color(1.0, 0.98, 0.92, sin(wph * PI) * 0.22 * lit))
		for i in 4:
			var ph := fmod(step_t * 0.38 + float(i) * 0.27, 1.0)
			var mx := floorf(cx + sin(step_t * 1.4 + float(i) * 2.1) * (in_w * 0.28))
			var my := floorf(lerpf(in_y + in_h - 4.0, in_y + 6.0, ph))
			var ma := sin(ph * PI) * 0.88 * lit
			if ma > 0.14:
				if i == 0 and int(step_f) % 6 < 3:
					ThemeUtil.draw_px_sparkle(self, Vector2(mx, my), 1, Color(glow_col_or_white(accent_c).r, glow_col_or_white(accent_c).g, glow_col_or_white(accent_c).b, ma * 0.7), Color(1.0, 0.99, 0.92, ma))
				else:
					ThemeUtil.draw_px_rect(self, mx, my, 2.0, 2.0, Color(1.0, 0.99, 0.92, ma))

	var crest := Vector2(cx, -1.0)
	ThemeUtil.draw_px_rect(self, crest.x - 3.0, crest.y - 4.0, 6.0, 8.0, f_dark)
	ThemeUtil.draw_px_rect(self, crest.x - 4.0, crest.y - 3.0, 8.0, 6.0, f_dark)
	var crest_col: Color = f_light.lerp(Color("#fff3d1"), lit)
	if lit > 0.1:
		ThemeUtil.draw_px_glow_box(self, crest, 6 + glow_px, 6 + glow_px, Color(crest_col.r, crest_col.g, crest_col.b, 0.20 * lit))
	ThemeUtil.draw_rune_glyph(self, crest, ThemeUtil.RuneShape.STAR, 3.0, crest_col, lit > 0.5)

	ThemeUtil.draw_px_rect(self, 2.0, h - 1.0, w - 4.0, 2.0, p_hi.lerp(Color("#fff7df"), lit))


func glow_col_or_white(accent_c: Color) -> Color:
	return accent_c.lerp(Color("#fff2cf"), 0.5)
