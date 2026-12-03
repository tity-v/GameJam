@tool
extends Node2D
## 窗光束视图。

const ThemeUtil = preload("res://graybox/view/theme.gd")
const Bounds = preload("res://scripts/actor_bounds.gd")

const SILL_DARK := Color("#2a2033")
const SILL_MID := Color("#54425c")
const SILL_HI := Color("#8a7188")
const GLASS_TINT := Color("#ffd7a0")
const DUSK_OUTER := Color("#ff9866")
const DUSK_INNER := Color("#ffda99")
const DUSK_MOTE := Color("#fff3d6")
const CURTAIN_DARK := Color("#2e2130")
const CURTAIN_MID := Color("#4e3a4c")
const CURTAIN_HI := Color("#72596c")
const CURTAIN_TRIM := Color("#b8916a")

var _t := 0.0

func _ready() -> void:
	z_index = 4

func _process(delta: float) -> void:
	_t += delta
	queue_redraw()

func _draw() -> void:
	var host := get_parent()
	if host == null:
		return
	var target: Vector2 = host.get("target_offset")
	var seg_len: float = target.length()
	if seg_len < 4.0:
		return

	var dir: Vector2 = target / seg_len
	var perp: Vector2 = Vector2(-dir.y, dir.x)
	var win_sz: Vector2 = host.get("window_size")
	var width: float = float(host.get("beam_width"))
	var is_open: bool = true if Engine.is_editor_hint() else bool(host.get("opened"))
	var frac: float = 1.0 if Engine.is_editor_hint() else float(host.get("hit_fraction"))
	var is_blocked: bool = not Engine.is_editor_hint() and bool(host.get("blocked"))
	var hit_pos: Vector2 = target * frac
	var step_t := floorf(_t * 12.0) / 12.0
	var breath: float = 0.93 + 0.07 * sin(step_t * 2.1)

	var win_inner_w: float = maxf(6.0, floorf(win_sz.x) - 4.0)
	var win_inner_h: float = maxf(6.0, floorf(win_sz.y) - 4.0)
	var proj_half: float = 0.5 * (absf(perp.x) * win_inner_w + absf(perp.y) * win_inner_h)
	var beam_half0: float = clampf(proj_half, width * 0.38, maxf(width * 0.62, maxf(win_inner_w, win_inner_h) * 0.52))

	_draw_dusk_window_sill(win_sz, is_open)

	if is_open and frac > 0.01:
		_draw_dusk_shaft(Vector2.ZERO, hit_pos, dir, perp, beam_half0, frac, breath, is_blocked)
		_draw_soft_motes(Vector2.ZERO, dir, perp, seg_len * frac, beam_half0)
		if not Engine.is_editor_hint() and bool(host.get("freeze_echoes")):
			var frozen_echo: Variant = host.get("hit_echo")
			if frozen_echo is Node2D and is_instance_valid(frozen_echo):
				var world_rect: Rect2 = Bounds.rect(frozen_echo)
				var local_rect := Rect2(to_local(world_rect.position), world_rect.size)
				_draw_stasis_halo(local_rect, step_t)

	var badges := ThemeUtil.get_badges(host)
	if not badges.is_empty():
		var pal := ThemeUtil.palette(host)
		var win_top_y: float = -floorf(win_sz.y * 0.5)
		ThemeUtil.draw_wood_plaque(self, Vector2(0.0, win_top_y - 9.0), badges, pal, _t, win_top_y)

func _draw_dusk_window_sill(sz: Vector2, is_open := true) -> void:
	var w := floorf(sz.x)
	var h := floorf(sz.y)
	var hx := floorf(w * 0.5)
	var hy := floorf(h * 0.5)

	ThemeUtil.draw_px_rect(self, -hx + 2.0, -hy + 2.0, w - 4.0, h - 4.0, Color(GLASS_TINT.r, GLASS_TINT.g, GLASS_TINT.b, 0.14))
	var sheen_col := Color(DUSK_MOTE.r, DUSK_MOTE.g, DUSK_MOTE.b, 0.16)
	var steps := clampi(int(h / 5.0), 3, 6)
	for i in steps:
		var sx := lerpf(-hx + 4.0, hx - 7.0, float(i) / float(maxi(1, steps - 1)))
		var sy := lerpf(-hy + 3.0, hy - 6.0, float(i) / float(maxi(1, steps - 1)))
		ThemeUtil.draw_px_rect(self, sx, sy, 3.0, 2.0, sheen_col)

	ThemeUtil.draw_px_rect(self, -hx, -hy, w, 2.0, SILL_MID)
	ThemeUtil.draw_px_rect(self, -hx, hy - 2.0, w, 2.0, SILL_MID)
	ThemeUtil.draw_px_rect(self, -hx, -hy, 2.0, h, SILL_MID)
	ThemeUtil.draw_px_rect(self, hx - 2.0, -hy, 2.0, h, SILL_MID)
	ThemeUtil.draw_px_rect(self, -hx, -hy, w, 1.0, Color(SILL_HI.r, SILL_HI.g, SILL_HI.b, 0.72))
	ThemeUtil.draw_px_rect(self, -hx, -hy, 1.0, h, Color(SILL_HI.r, SILL_HI.g, SILL_HI.b, 0.65))
	draw_rect(Rect2(-hx - 1.0, -hy - 1.0, w + 2.0, h + 2.0), Color(SILL_DARK.r, SILL_DARK.g, SILL_DARK.b, 0.85), false, 1.0)
	for cx in [-hx, hx - 2.0]:
		for cy in [-hy, hy - 2.0]:
			ThemeUtil.draw_px_rect(self, cx, cy, 2.0, 2.0, SILL_DARK)

	ThemeUtil.draw_px_rect(self, -1.0, -hy + 2.0, 2.0, h - 4.0, Color(SILL_DARK.r, SILL_DARK.g, SILL_DARK.b, 0.75))
	ThemeUtil.draw_px_rect(self, -hx + 2.0, -1.0, w - 4.0, 2.0, Color(SILL_DARK.r, SILL_DARK.g, SILL_DARK.b, 0.75))
	ThemeUtil.draw_px_rect(self, 1.0, -hy + 2.0, 1.0, h - 4.0, Color(SILL_HI.r, SILL_HI.g, SILL_HI.b, 0.30))
	ThemeUtil.draw_px_rect(self, -hx + 2.0, 1.0, w - 4.0, 1.0, Color(SILL_HI.r, SILL_HI.g, SILL_HI.b, 0.30))

	ThemeUtil.draw_px_rect(self, -hx - 4.0, hy - 1.0, w + 8.0, 5.0, SILL_DARK)
	ThemeUtil.draw_px_rect(self, -hx - 3.0, hy, w + 6.0, 2.0, SILL_MID)
	ThemeUtil.draw_px_rect(self, -hx - 4.0, hy - 1.0, w + 8.0, 1.0, Color(DUSK_INNER.r, DUSK_INNER.g, DUSK_INNER.b, 0.60))

	var ix := -hx + 2.0
	var iy := -hy + 2.0
	var iw := maxf(6.0, w - 4.0)
	var ih := maxf(6.0, h - 4.0)

	ThemeUtil.draw_px_rect(self, ix, iy, iw, 1.0, SILL_DARK)
	ThemeUtil.draw_px_rect(self, ix, iy, 1.0, 2.0, SILL_HI)
	ThemeUtil.draw_px_rect(self, ix + iw - 1.0, iy, 1.0, 2.0, SILL_HI)

	if is_open:
		var sw := 3.0 if iw >= 14.0 else 2.0
		var tie_y := iy + floorf(ih * 0.56)
		ThemeUtil.draw_px_rect(self, ix, iy + 1.0, sw, ih - 2.0, CURTAIN_MID)
		ThemeUtil.draw_px_rect(self, ix + sw - 1.0, iy + 1.0, 1.0, ih - 2.0, CURTAIN_HI)
		ThemeUtil.draw_px_rect(self, ix, tie_y, sw, 1.0, CURTAIN_TRIM)
		ThemeUtil.draw_px_rect(self, ix + iw - sw, iy + 1.0, sw, ih - 2.0, CURTAIN_MID)
		ThemeUtil.draw_px_rect(self, ix + iw - sw, iy + 1.0, 1.0, ih - 2.0, CURTAIN_HI)
		ThemeUtil.draw_px_rect(self, ix + iw - sw, tie_y, sw, 1.0, CURTAIN_TRIM)
	else:
		var ch := maxf(4.0, ih - 1.0)
		ThemeUtil.draw_px_rect(self, ix, iy + 1.0, iw, ch, CURTAIN_MID)
		var cx := ix
		var col_i := 0
		while cx < ix + iw:
			var mod4 := col_i % 4
			if mod4 == 0:
				ThemeUtil.draw_px_rect(self, cx, iy + 1.0, 1.0, ch, CURTAIN_DARK)
			elif mod4 == 2:
				ThemeUtil.draw_px_rect(self, cx, iy + 1.0, 1.0, ch - 1.0, CURTAIN_HI)
			else:
				ThemeUtil.draw_px_rect(self, cx, iy + ch, 1.0, 1.0, CURTAIN_DARK)
			if col_i % 4 == 1:
				ThemeUtil.draw_px_rect(self, cx, iy, 1.0, 1.0, SILL_HI)
			cx += 1.0
			col_i += 1
		var mid_x := floorf(ix + iw * 0.5)
		ThemeUtil.draw_px_rect(self, mid_x, iy + 1.0, 1.0, ch, CURTAIN_DARK)
		if mid_x - 1.0 > ix:
			ThemeUtil.draw_px_rect(self, mid_x - 1.0, iy + 2.0, 1.0, ch - 3.0, Color(CURTAIN_HI.r, CURTAIN_HI.g, CURTAIN_HI.b, 0.65))
		if ch >= 6.0:
			ThemeUtil.draw_px_rect(self, ix + 1.0, iy + ch - 2.0, iw - 2.0, 1.0, Color(CURTAIN_TRIM.r, CURTAIN_TRIM.g, CURTAIN_TRIM.b, 0.70))

func _draw_stasis_halo(echo_rect: Rect2, step_t: float) -> void:
	var c := ThemeUtil.snap(echo_rect.get_center())
	var half_w := clampf(floorf(echo_rect.size.x * 0.34), 8.0, 12.0)
	var half_h := clampf(floorf(echo_rect.size.y * 0.40), 12.0, 16.0)
	var rim := Color(DUSK_INNER.r, DUSK_INNER.g, DUSK_INNER.b, 0.72)
	var hi := Color(DUSK_MOTE.r, DUSK_MOTE.g, DUSK_MOTE.b, 0.94)

	ThemeUtil.draw_px_glow_box(self, c, int(half_w), int(half_h), Color(DUSK_INNER.r, DUSK_INNER.g, DUSK_INNER.b, 0.14))
	ThemeUtil.draw_px_glow_box(self, c, int(half_w) - 3, int(half_h) - 4, Color(DUSK_MOTE.r, DUSK_MOTE.g, DUSK_MOTE.b, 0.10))

	var pulse_shift := floorf(sin(step_t * 2.6) * 1.0)
	for side: float in [-1.0, 1.0]:
		var sx := c.x + side * (half_w + 1.0)
		ThemeUtil.draw_px_rect(self, sx, c.y - half_h + 4.0, 1.0, half_h * 2.0 - 8.0, Color(rim.r, rim.g, rim.b, 0.48))
		ThemeUtil.draw_px_rect(self, sx, c.y - 6.0 + pulse_shift, 1.0, 5.0, Color(hi.r, hi.g, hi.b, 0.80))
		ThemeUtil.draw_px_rect(self, sx - side * 2.0, c.y - half_h + 1.0, 2.0, 1.0, Color(rim.r, rim.g, rim.b, 0.55))
		ThemeUtil.draw_px_rect(self, sx - side * 2.0, c.y + half_h - 2.0, 2.0, 1.0, Color(rim.r, rim.g, rim.b, 0.55))

	var hx := c.x + half_w + 6.0
	var hy := floorf(c.y - 6.0 + roundf(sin(step_t * 2.4)))
	var dark := Color(0.14, 0.10, 0.16, 0.92)
	ThemeUtil.draw_px_rect(self, hx - 4.0, hy - 5.0, 9.0, 11.0, Color(0.08, 0.06, 0.10, 0.42))
	ThemeUtil.draw_px_rect(self, hx - 3.0, hy - 4.0, 7.0, 1.0, dark)
	ThemeUtil.draw_px_rect(self, hx - 3.0, hy + 4.0, 7.0, 1.0, dark)
	ThemeUtil.draw_px_rect(self, hx - 2.0, hy - 3.0, 5.0, 1.0, rim)
	ThemeUtil.draw_px_rect(self, hx - 1.0, hy - 2.0, 3.0, 1.0, rim)
	ThemeUtil.draw_px_rect(self, hx, hy - 1.0, 1.0, 3.0, hi)
	ThemeUtil.draw_px_rect(self, hx - 1.0, hy + 2.0, 3.0, 1.0, rim)
	ThemeUtil.draw_px_rect(self, hx - 2.0, hy + 3.0, 5.0, 1.0, rim)
	ThemeUtil.draw_px_rect(self, hx - 2.0, hy - 4.0, 5.0, 1.0, Color(hi.r, hi.g, hi.b, 0.72))
	ThemeUtil.draw_px_rect(self, hx - 2.0, hy + 4.0, 5.0, 1.0, Color(hi.r, hi.g, hi.b, 0.72))

	var motes := [
		Vector2(c.x - half_w - 4.0, c.y - 7.0),
		Vector2(c.x - half_w - 3.0, c.y + 6.0),
		Vector2(c.x + half_w - 2.0, c.y - half_h + 2.0),
		Vector2(c.x + half_w + 4.0, c.y + 7.0),
	]
	for i in motes.size():
		var pulse := 0.48 + 0.48 * sin(step_t * 3.5 + float(i) * 1.7)
		if i % 2 == 0:
			ThemeUtil.draw_px_sparkle(self, motes[i], 1, Color(rim.r, rim.g, rim.b, pulse * 0.8), Color(hi.r, hi.g, hi.b, pulse))
		else:
			ThemeUtil.draw_px_rect(self, motes[i].x, motes[i].y, 2.0, 2.0, Color(hi.r, hi.g, hi.b, pulse))

func _draw_dusk_shaft(
	p0: Vector2,
	p1: Vector2,
	dir: Vector2,
	perp: Vector2,
	beam_half0: float,
	frac: float,
	breath: float,
	is_blocked: bool
) -> void:
	if p0.distance_squared_to(p1) < 4.0:
		return
	var w0 := beam_half0
	var w1 := lerpf(beam_half0, beam_half0 * 1.18, frac)

	var layers := [
		{"scale": 1.04, "col": DUSK_OUTER, "a0": 0.08 * breath, "a1": 0.03 * breath},
		{"scale": 0.78, "col": DUSK_INNER, "a0": 0.15 * breath, "a1": 0.075 * breath},
		{"scale": 0.42, "col": DUSK_MOTE, "a0": 0.18 * breath, "a1": 0.095 * breath},
	]
	for layer in layers:
		var s: float = float(layer["scale"])
		var c: Color = layer["col"]
		var a0: float = float(layer["a0"])
		var a1: float = float(layer["a1"]) * (1.12 if is_blocked else 0.92)
		var pts := PackedVector2Array([
			p0 - perp * (w0 * s),
			p0 + perp * (w0 * s),
			p1 + perp * (w1 * s),
			p1 - perp * (w1 * s),
		])
		var cols := PackedColorArray([
			Color(c.r, c.g, c.b, a0),
			Color(c.r, c.g, c.b, a0),
			Color(c.r, c.g, c.b, a1),
			Color(c.r, c.g, c.b, a1),
		])
		draw_polygon(pts, cols)

	var step_t := floorf(_t * 12.0) / 12.0
	var rim_half := w1 * (0.72 if is_blocked else 0.88)
	draw_line(
		ThemeUtil.snap(p1 - perp * rim_half),
		ThemeUtil.snap(p1 + perp * rim_half),
		Color(DUSK_MOTE.r, DUSK_MOTE.g, DUSK_MOTE.b, 0.46 if is_blocked else 0.24),
		2.0,
		false
	)
	for k in 3:
		var off := (float(k) - 1.0) * (w1 * 0.46) + sin(step_t * 2.5 + float(k)) * 1.5
		var sp := ThemeUtil.snap(p1 - dir * 2.0 + perp * off)
		ThemeUtil.draw_px_rect(self, sp.x, sp.y, 2.0, 2.0, Color(DUSK_MOTE.r, DUSK_MOTE.g, DUSK_MOTE.b, 0.34 if k == 1 else 0.20))

func _draw_soft_motes(p0: Vector2, dir: Vector2, perp: Vector2, vis_len: float, beam_half0: float) -> void:
	var mt := floorf(_t * 12.0) / 12.0
	var count := clampi(int(vis_len / 72.0), 2, 7)
	for i in count:
		var seed_f := float(i) * 2.13
		var progress := fmod(mt * (0.08 + fmod(seed_f, 0.05)) + float(i) / float(count), 1.0)
		var along := progress * vis_len
		var sway := sin(mt * 1.1 + seed_f * 2.7) * (beam_half0 * 0.72)
		var pos := ThemeUtil.snap(p0 + dir * along + perp * sway)
		var alpha := sin(progress * PI) * (0.30 + 0.18 * sin(mt * 2.3 + seed_f))
		if alpha > 0.05:
			var col := Color(DUSK_MOTE.r, DUSK_MOTE.g, DUSK_MOTE.b, alpha)
			if i % 3 == 0 and alpha > 0.32:
				ThemeUtil.draw_px_sparkle(self, pos, 1, Color(col.r, col.g, col.b, alpha * 0.65), col)
			else:
				ThemeUtil.draw_px_rect(self, pos.x, pos.y, 2.0 if (i % 2 == 0) else 1.0, 2.0 if (i % 2 == 0) else 1.0, col)
