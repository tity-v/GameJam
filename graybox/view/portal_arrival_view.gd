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

	var pulse := 0.88 + 0.12 * sin(_t * 2.8)
	var alpha := 1.0 if any_open else 0.42
	var glow := col.lightened(0.22)

	# 1. 柔和外光晕
	if any_open:
		draw_circle(Vector2.ZERO, 22.0 * pulse, Color(col.r, col.g, col.b, 0.08))
		draw_circle(Vector2.ZERO, 13.0 * pulse, Color(col.r, col.g, col.b, 0.14))

	# 2. 旋转双层断点光环（表示「接收落点」，区别于传送门本体的竖向门框）
	var rot := _t * (0.95 if any_open else 0.25)
	for i in 3:
		var a0 := rot + i * TAU / 3.0
		draw_arc(Vector2.ZERO, 14.5, a0, a0 + 1.25, 14, Color(col.r, col.g, col.b, 0.58 * alpha), 1.4, true)
	for i in 2:
		var a1 := -rot * 1.4 + i * PI
		draw_arc(Vector2.ZERO, 9.5, a1, a1 + 1.8, 12, Color(glow.r, glow.g, glow.b, 0.72 * alpha), 1.1, true)

	# 3. 四角微小瞄准锚标（极细、克制）
	var d := 17.5
	var arm := 3.5
	var tick_col := Color(glow.r, glow.g, glow.b, 0.55 * alpha)
	for sx: float in [-1.0, 1.0]:
		for sy: float in [-1.0, 1.0]:
			var corner := Vector2(sx * d, sy * d)
			draw_line(corner, corner + Vector2(-sx * arm, 0), tick_col, 1.0, true)
			draw_line(corner, corner + Vector2(0, -sy * arm), tick_col, 1.0, true)

	# 4. 汇聚的微小浮尘（3 颗沿轨道向内收敛）
	if any_open:
		for i in 3:
			var ph := fmod(_t * 0.55 + i * 0.333, 1.0)
			var ang := _t * 1.2 + i * TAU / 3.0
			var dist := lerpf(21.0, 4.0, ph)
			var mp := Vector2(cos(ang), sin(ang)) * dist
			var ma := sin(ph * PI) * 0.75
			draw_circle(mp, 1.4, Color(1.0, 0.98, 0.94, ma))

	# 5. 中心嵌入对应传送门的几何符文（多入口共用一落点时横排展示）
	if badges.size() == 1:
		draw_circle(Vector2.ZERO, 6.2, Color(0.08, 0.10, 0.16, 0.72))
		ThemeUtil.draw_rune_glyph(self, Vector2.ZERO, int(primary.shape), 4.6, glow * Color(1, 1, 1, alpha), any_open)
		if any_open:
			ThemeUtil.draw_rune_glyph(self, Vector2.ZERO, int(primary.shape), 2.3, Color(1.0, 0.98, 0.94, 0.85), true)
	else:
		ThemeUtil.draw_badge_strip(self, Vector2.ZERO, badges, 4.0, 11.0, false, _t)

	# 6. 到达瞬间的柔和扩散涟漪
	if _ripple > 0.0:
		var prog := 1.0 - _ripple
		var rr := lerpf(10.0, 32.0, prog)
		draw_arc(Vector2.ZERO, rr, 0.0, TAU, 24, Color(1.0, 0.97, 0.90, _ripple * 0.75), 1.8 * _ripple, true)
		draw_circle(Vector2.ZERO, lerpf(16.0, 6.0, prog), Color(col.r, col.g, col.b, _ripple * 0.25))
