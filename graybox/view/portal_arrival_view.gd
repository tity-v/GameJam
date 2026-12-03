extends Node2D
## 传送门终点（Marker2D 等非传送门目标）的独立视觉层。
## 由 link_markers.gd 在运行时自动挂到传送门落点节点下，零逻辑侵入。
## 外观：柔和旋转的双层微光接收环 + 精致锚点角标 + 与对应传送门一致的几何符文 + 到达涟漪。

const ThemeUtil = preload("res://graybox/view/theme.gd")

var _t := 0.0
var _ripple := 0.0
var _was_occupied := {}


func _ready() -> void:
	z_index = 2
	add_to_group("pause_keep_color")


func _process(delta: float) -> void:
	_t += delta
	if _ripple > 0.0:
		_ripple = maxf(0.0, _ripple - delta * 2.2)
	# 检测附近角色或箱子到达，触发柔和落点涟漪（纯表现）。
	var parent := get_parent() as Node2D
	if parent != null and is_inside_tree():
		var now_near := {}
		for grp in ["player", "echo", "graybox_box"]:
			for node in get_tree().get_nodes_in_group(grp):
				if node is Node2D and node.global_position.distance_squared_to(parent.global_position) < 900.0:
					var id := node.get_instance_id()
					now_near[id] = true
					if not _was_occupied.has(id):
						_ripple = 1.0
		_was_occupied = now_near
	queue_redraw()


func _draw() -> void:
	var parent := get_parent() as Node2D
	if parent == null:
		return
	var badges := ThemeUtil.get_badges(parent, "portal")
	if badges.is_empty():
		return
	var primary: Dictionary = badges[0]
	var col: Color = primary.get("color", Color("#7de4ec"))
	var any_open := false
	for b in badges:
		if ThemeUtil.is_badge_lit(b):
			any_open = true
			break

	var step_f := floorf(_t * 12.0)
	var step_t := step_f / 12.0
	var pulse_px := 1.0 if (any_open and sin(step_t * 2.8) > 0.0) else 0.0
	var alpha := 1.0 if any_open else 0.45
	var glow := col.lightened(0.22)
	var dark_rim := Color(0.07, 0.09, 0.14, 0.88)

	if any_open:
		ThemeUtil.draw_px_glow_box(self, Vector2.ZERO, 19 + int(pulse_px), 19 + int(pulse_px), Color(col.r, col.g, col.b, 0.07))
		ThemeUtil.draw_px_glow_box(self, Vector2.ZERO, 12, 12, Color(col.r, col.g, col.b, 0.13))

	var d := 14.0 + pulse_px
	var arm := 5.0
	var tick_col := Color(glow.r, glow.g, glow.b, 0.82 * alpha)
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			var cx := sx * d
			var cy := sy * d
			var hx := cx - arm if sx > 0.0 else cx
			var vx := cx - 2.0 if sx > 0.0 else cx
			var hy := cy - 2.0 if sy > 0.0 else cy
			var vy := cy - arm if sy > 0.0 else cy
			ThemeUtil.draw_px_rect(self, hx - 1.0, hy - 1.0, arm + 2.0, 4.0, dark_rim)
			ThemeUtil.draw_px_rect(self, vx - 1.0, vy - 1.0, 4.0, arm + 2.0, dark_rim)
			ThemeUtil.draw_px_rect(self, hx, hy, arm, 2.0, tick_col)
			ThemeUtil.draw_px_rect(self, vx, vy, 2.0, arm, tick_col)

	var rot := step_t * (1.1 if any_open else 0.3)
	for i in 3:
		var a0 := rot + float(i) * TAU / 3.0
		ThemeUtil.draw_px_arc_dots(self, Vector2.ZERO, 11.0, 11.0, a0, a0 + 1.15, Color(col.r, col.g, col.b, 0.54 * alpha), 2)

	var active_dir := int(step_f / 1.5) % 4
	var dirs := [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]
	for i in 4:
		var pt := ThemeUtil.snap(dirs[i] * 11.0)
		var is_lead := any_open and i == active_dir
		ThemeUtil.draw_px_rect(self, pt.x - 1.0, pt.y - 1.0, 4.0, 4.0, dark_rim)
		ThemeUtil.draw_px_rect(
			self,
			pt.x,
			pt.y,
			2.0,
			2.0,
			Color(1.0, 0.99, 0.94, 0.95) if is_lead else Color(col.r, col.g, col.b, 0.55 * alpha)
		)

	if any_open:
		for i in 3:
			var ph := fmod(step_t * 0.55 + float(i) * 0.333, 1.0)
			var ang := step_t * 1.1 + float(i) * TAU / 3.0
			var dist := lerpf(18.0, 5.0, ph)
			var mp := ThemeUtil.snap(Vector2(cos(ang), sin(ang)) * dist)
			var ma := sin(ph * PI) * 0.85
			if ma > 0.15:
				ThemeUtil.draw_px_rect(self, mp.x, mp.y, 2.0, 2.0, Color(1.0, 0.98, 0.94, ma))

	if badges.size() == 1:
		ThemeUtil.draw_px_rect(self, -5.0, -6.0, 10.0, 12.0, Color(0.08, 0.10, 0.16, 0.84))
		ThemeUtil.draw_px_rect(self, -6.0, -5.0, 12.0, 10.0, Color(0.08, 0.10, 0.16, 0.84))
		ThemeUtil.draw_rune_glyph(self, Vector2.ZERO, int(primary.shape), 4.4, glow * Color(1.0, 1.0, 1.0, alpha), any_open)
		if any_open:
			ThemeUtil.draw_px_rect(self, 0.0, 0.0, 1.0, 1.0, Color(1.0, 0.98, 0.94, 0.90))
	else:
		ThemeUtil.draw_badge_strip(self, Vector2.ZERO, badges, 3.8, 10.5, false, _t)

	if _ripple > 0.0:
		var prog := 1.0 - _ripple
		var rr := int(lerpf(9.0, 26.0, prog))
		ThemeUtil.draw_px_ring(self, Vector2.ZERO, rr, Color(1.0, 0.97, 0.90, _ripple * 0.80), 2)
		if _ripple > 0.4:
			for d_vec in dirs:
				var sp: Vector2 = d_vec * float(rr)
				ThemeUtil.draw_px_sparkle(self, sp, 1, Color(col.r, col.g, col.b, _ripple * 0.8), Color(1.0, 0.98, 0.92, _ripple))
