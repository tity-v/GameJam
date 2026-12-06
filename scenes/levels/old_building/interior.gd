@tool
extends Node2D
## 固定机位的楼内布景。支持 BackWall TileMap 窗户（source 2）与破洞透光。

@export var window := Rect2i(104, 60, 438, 136):
	set(value):
		window = value
		queue_redraw()
@export var glass_walls: Array[Rect2i] = []:
	set(value):
		glass_walls = value
		queue_redraw()
@export var vent := Vector2i(918, 126):
	set(value):
		vent = value
		queue_redraw()
@export var pier_x := 820:
	set(value):
		pier_x = value
		queue_redraw()
@export var show_vent := true:
	set(value):
		show_vent = value
		queue_redraw()
@export var cast_hole_beams := true:
	set(value):
		cast_hole_beams = value
		queue_redraw()

@export_enum("空窗", "封窗", "线缆", "双封板") var damage := 0:
	set(value):
		damage = value
		queue_redraw()

const STEEL := Color("#657a87")
const REVEAL := Color("#6f8390")
const GLAZE_TINT := Color(0.76, 0.84, 0.87, 0.13)
const GLAZE_BAND := Color(0.86, 0.91, 0.92, 0.08)
const SHARD_TINT := Color(0.84, 0.89, 0.91, 0.38)
const BEAM_OUTER := Color(1.0, 0.94, 0.80)
const BEAM_CORE := Color(1.0, 0.97, 0.87)
const CELL := 32.0

var _t := 0.0
var _openings_scanned := false
var _window_groups: Array[Dictionary] = []
var _hole_rects: Array[Rect2] = []

func _ready() -> void:
	var parent := get_parent()
	if parent != null:
		var bw := parent.get_node_or_null("BackWall") as TileMapLayer
		if bw != null and not bw.changed.is_connected(queue_redraw):
			bw.changed.connect(queue_redraw)
		var world := parent.get_node_or_null("World") as TileMapLayer
		if world != null and not world.changed.is_connected(queue_redraw):
			world.changed.connect(queue_redraw)
	queue_redraw()

func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_t += delta
	queue_redraw()

func panel(x: float, y: float, w: float, h: float, color: Color) -> void:
	draw_rect(Rect2(x, y, w, h), color)

func shape(points: Array, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array(points), color)

func get_world_openings() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if _has_backwall_tiles():
		_ensure_backwall_openings()
		for g in _window_groups:
			out.append(g["rect"])
		return out
	if window.size.x > 0 and window.size.y > 0:
		out.append(Rect2(position + Vector2(window.position), Vector2(window.size)))
	for gw in glass_walls:
		if gw.size.x > 0 and gw.size.y > 0:
			out.append(Rect2(gw.position, gw.size))
	return out

func _has_backwall_tiles() -> bool:
	var parent := get_parent()
	if parent == null:
		return false
	var bw := parent.get_node_or_null("BackWall") as TileMapLayer
	return bw != null and bw.get_used_rect().size != Vector2i.ZERO

func _ensure_backwall_openings() -> void:
	if _openings_scanned and not Engine.is_editor_hint():
		return
	_openings_scanned = true
	_window_groups.clear()
	_hole_rects.clear()
	var parent := get_parent()
	if parent == null:
		return
	var bw := parent.get_node_or_null("BackWall") as TileMapLayer
	if bw == null or bw.get_used_rect().size == Vector2i.ZERO:
		return
	var world := parent.get_node_or_null("World") as TileMapLayer
	var used := bw.get_used_rect()
	var max_col := maxi(39, used.end.x - 1)
	var win_cells := {}
	var hole_cells := {}

	for col in range(1, max_col):
		for row in range(1, 21):
			var c := Vector2i(col, row)
			if world != null and world.get_cell_source_id(c) >= 0:
				continue
			var src := bw.get_cell_source_id(c)
			if src == 2:
				win_cells[c] = bw.get_cell_atlas_coords(c)
			elif src < 0 or (src == 0 and bw.get_cell_atlas_coords(c).y >= 1):
				hole_cells[c] = true

	var visited := {}
	for start in win_cells.keys():
		if visited.has(start):
			continue
		var queue: Array[Vector2i] = [start]
		visited[start] = true
		var min_c: Vector2i = start
		var max_c: Vector2i = start
		var broken: Array[Vector2i] = []
		while not queue.is_empty():
			var cur: Vector2i = queue.pop_back()
			min_c = Vector2i(mini(min_c.x, cur.x), mini(min_c.y, cur.y))
			max_c = Vector2i(maxi(max_c.x, cur.x), maxi(max_c.y, cur.y))
			var ac: Vector2i = win_cells[cur]
			if ac == Vector2i(0, 3) or ac == Vector2i(3, 3):
				broken.append(cur)
			for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var nxt: Vector2i = cur + d
				if win_cells.has(nxt) and not visited.has(nxt):
					visited[nxt] = true
					queue.append(nxt)
		var rect := Rect2(Vector2(min_c) * CELL, Vector2(max_c - min_c + Vector2i.ONE) * CELL)
		_window_groups.append({"rect": rect, "broken": broken})

	visited.clear()
	for start in hole_cells.keys():
		if visited.has(start):
			continue
		var queue: Array[Vector2i] = [start]
		visited[start] = true
		var min_c: Vector2i = start
		var max_c: Vector2i = start
		var count := 0
		while not queue.is_empty():
			var cur: Vector2i = queue.pop_back()
			count += 1
			min_c = Vector2i(mini(min_c.x, cur.x), mini(min_c.y, cur.y))
			max_c = Vector2i(maxi(max_c.x, cur.x), maxi(max_c.y, cur.y))
			for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var nxt: Vector2i = cur + d
				if hole_cells.has(nxt) and not visited.has(nxt):
					visited[nxt] = true
					queue.append(nxt)
		if count >= 2:
			_hole_rects.append(Rect2(Vector2(min_c) * CELL, Vector2(max_c - min_c + Vector2i.ONE) * CELL))

func _draw_hollow_frame(x: float, y: float, w: float, h: float, t_top: float, t_bottom: float, t_side: float, color: Color) -> void:
	panel(x - t_side, y - t_top, w + t_side * 2.0, t_top, color)
	panel(x - t_side, y + h, w + t_side * 2.0, t_bottom, color)
	panel(x - t_side, y, t_side, h, color)
	panel(x + w, y, t_side, h, color)

func _draw_morning_beam(x0: float, x1: float, y_top: float, length: float, alpha: float, phase := 0.0) -> void:
	if x1 <= x0 or length <= 8.0 or alpha <= 0.005:
		return
	var pulse := 0.92 + 0.08 * sin(_t * 0.55 + phase)
	var a := alpha * pulse
	var dx := length * 0.56
	var outer := Color(BEAM_OUTER, a * 0.36)
	var outer_end := Color(BEAM_OUTER, 0.0)
	draw_polygon(PackedVector2Array([
		Vector2(x0 - 8.0, y_top),
		Vector2(x1 + 8.0, y_top),
		Vector2(x1 + dx + 16.0, y_top + length),
		Vector2(x0 + dx - 4.0, y_top + length),
	]), PackedColorArray([outer, outer, outer_end, outer_end]))
	var core := Color(BEAM_CORE, a)
	var core_end := Color(BEAM_CORE, 0.0)
	draw_polygon(PackedVector2Array([
		Vector2(x0, y_top),
		Vector2(x1, y_top),
		Vector2(x1 + dx, y_top + length),
		Vector2(x0 + dx, y_top + length),
	]), PackedColorArray([core, core, core_end, core_end]))

func _draw() -> void:
	var has_bw := _has_backwall_tiles()
	if has_bw:
		if name == &"Interior":
			_ensure_backwall_openings()
			draw_tile_window_beams()
			if cast_hole_beams:
				draw_hole_beams()
	else:
		draw_window()
		draw_glass_walls()
	if show_vent:
		draw_vent()

func draw_tile_window_beams() -> void:
	for idx in _window_groups.size():
		var g: Dictionary = _window_groups[idx]
		var r: Rect2 = g["rect"]
		var x := r.position.x - position.x
		var y := r.position.y - position.y
		var w := r.size.x
		var h := r.size.y
		# 整扇窗台下方落入一层柔和淡金晨光
		_draw_morning_beam(x + 10.0, x + w - 10.0, y + h - 4.0, 165.0, 0.045, float(idx) * 0.7)
		# 破损窗格射入一道更清透的斜向光柱
		for bc in g["broken"]:
			var bx := float(bc.x) * CELL - position.x
			var by := float(bc.y) * CELL - position.y
			var start_y := by + CELL * 0.65
			_draw_morning_beam(bx + 3.0, bx + CELL - 3.0, start_y, (y + h - start_y) + 170.0, 0.12, float(bc.x + bc.y) * 0.6)

func draw_hole_beams() -> void:
	for idx in _hole_rects.size():
		var r := _hole_rects[idx]
		var x := r.position.x - position.x
		var y := r.position.y - position.y
		var w := r.size.x
		var h := r.size.y
		var x0 := x + 16.0
		var x1 := x + w - 16.0
		if x1 <= x0:
			continue
		var pulse := 0.92 + 0.08 * sin(_t * 0.55 + float(idx) * 1.1)
		var peak_a := 0.09 * pulse
		var y_start := y + 10.0
		var y_mid := y + h * 0.75
		var y_end := y_mid + 125.0
		var dx_mid := (y_mid - y_start) * 0.56
		var dx_end := (y_end - y_start) * 0.56
		var zero := Color(BEAM_CORE, 0.0)
		var peak := Color(BEAM_CORE, peak_a)
		draw_polygon(PackedVector2Array([
			Vector2(x0, y_start), Vector2(x1, y_start),
			Vector2(x1 + dx_mid, y_mid), Vector2(x0 + dx_mid, y_mid),
		]), PackedColorArray([zero, zero, peak, peak]))
		draw_polygon(PackedVector2Array([
			Vector2(x0 + dx_mid, y_mid), Vector2(x1 + dx_mid, y_mid),
			Vector2(x1 + dx_end, y_end), Vector2(x0 + dx_end, y_end),
		]), PackedColorArray([peak, peak, zero, zero]))

func draw_window() -> void:
	# 兼容无 BackWall 的老测试房间的兜底窗户绘制。
	var x := float(window.position.x)
	var y := float(window.position.y)
	var w := float(window.size.x)
	var h := float(window.size.y)
	if w <= 0.0 or h <= 0.0:
		return
	var count := maxi(3, roundi(w / 84.0))
	var step := float(floori(w / float(count)))
	var torn_idx := clampi(1 + damage % 2, 1, count - 2)
	var torn := x + step * float(torn_idx)
	var mid := y + float(roundi(h * 0.34))
	var gap_top := mid
	var gap_bottom := minf(y + h, mid + 45.0)

	_draw_hollow_frame(x, y, w, h, 7.0, 11.0, 9.0, REVEAL)
	_draw_hollow_frame(x, y, w, h, 2.0, 6.0, 4.0, Color("#718793"))

	panel(x, y, w, gap_top - y, GLAZE_TINT)
	panel(x, y, w, minf(h * 0.30, gap_top - y), GLAZE_BAND)
	if torn > x:
		panel(x, gap_top, torn - x, gap_bottom - gap_top, GLAZE_TINT)
	if x + w > torn + step:
		panel(torn + step, gap_top, (x + w) - (torn + step), gap_bottom - gap_top, GLAZE_TINT)
	if y + h > gap_bottom:
		panel(x, gap_bottom, w, (y + h) - gap_bottom, GLAZE_TINT)

	for i in count:
		if i == torn_idx:
			continue
		var px := x + float(i) * step
		var glint_x := px + 8.0 + float((i * 11) % maxi(8, int(step) - 24))
		shape([
			Vector2(glint_x, y + 6.0),
			Vector2(glint_x + 7.0, y + 6.0),
			Vector2(glint_x - 5.0, minf(y + h - 6.0, mid - 5.0)),
			Vector2(glint_x - 12.0, minf(y + h - 6.0, mid - 5.0)),
		], Color(0.98, 0.96, 0.89, 0.14))

	var hole_h := gap_bottom - gap_top
	if hole_h > 10.0:
		shape([Vector2(torn, gap_top), Vector2(torn + 11.0, gap_top), Vector2(torn, gap_top + 13.0)], SHARD_TINT)
		shape([Vector2(torn + step, gap_top + 13.0), Vector2(torn + step, gap_bottom), Vector2(torn + step - 19.0, gap_top + 29.0)], Color(0.86, 0.91, 0.92, 0.36))
		shape([Vector2(torn, gap_top + 41.0), Vector2(torn + 13.0, gap_top + 45.0), Vector2(torn, gap_bottom)], SHARD_TINT)
		draw_polyline(PackedVector2Array([Vector2(torn + step - 38.0, mid + 18.0), Vector2(torn + step - 29.0, mid + 39.0), Vector2(torn + step - 33.0, mid + 48.0)]), Color("#93a6b0", 0.78), 2.0)
		draw_polyline(PackedVector2Array([Vector2(torn + 13.0, mid + 43.0), Vector2(torn + 8.0, mid + 54.0), Vector2(torn + 12.0, mid + 63.0)]), Color("#8ea2ad", 0.72), 2.0)

	if damage == 1 or damage == 3:
		var boarded := Vector2(x + w - step, y + h - 9.0)
		for offset in ([0, 25] if damage == 3 else [0]):
			var a: Vector2 = boarded - Vector2(0, offset)
			var b := a + Vector2(step, -28)
			shape([a, b, b - Vector2(0, 9), a - Vector2(0, 9)], Color("#788891"))
			draw_line(a - Vector2(0, 8), b - Vector2(0, 8), Color("#9da8aa"), 2.0)

	for i in range(1, count):
		panel(x + float(i) * step, y, 6.0, h, STEEL)
		panel(x + float(i) * step + 6.0, y, 2.0, h, Color("#94a6af"))
	panel(x, mid - 2.0, w, 5.0, STEEL)
	panel(x - 9.0, y + h + 3.0, w + 22.0, 5.0, Color("#a1b0b8"))
	panel(x - 6.0, y + h + 3.0, w + 16.0, 2.0, Color(1.0, 0.95, 0.83, 0.24))
	panel(x - 7.0, y + h + 8.0, w + 18.0, 4.0, REVEAL)

	for i in count:
		var px := x + float(i) * step + 4.0
		var p_end := x + float(i + 1) * step - 4.0
		if i == torn_idx:
			_draw_morning_beam(px, p_end, y + h + 6.0, 240.0, 0.14, float(i) * 0.7)
		else:
			_draw_morning_beam(px + 3.0, p_end - 3.0, y + h + 6.0, 170.0, 0.048, float(i) * 0.7)

func draw_glass_walls() -> void:
	pass

func draw_vent() -> void:
	var x := vent.x
	var y := vent.y
	draw_polyline(PackedVector2Array([Vector2(x - 100, 30), Vector2(x - 100, y + 12), Vector2(x - 92, y + 20), Vector2(x, y + 20)]), REVEAL, 3)
	for cy in range(64, y, 54):
		panel(x - 103, cy, 8, 3, Color("#778c98"))
	panel(x, y, 76, 38, REVEAL)
	panel(x + 3, y + 3, 70, 32, Color("#9aabb3"))
	for row in range(4):
		panel(x + 7, y + 7 + row * 6, 62, 3, Color("#7f929e"))
	panel(x, y + 38, 76, 3, Color("#8295a0"))
	if damage == 2:
		draw_polyline(PackedVector2Array([Vector2(x + 8, y + 40), Vector2(x + 10, y + 63), Vector2(x + 23, y + 79), Vector2(x + 34, y + 77), Vector2(x + 37, y + 61)]), STEEL, 3)
		draw_line(Vector2(x + 37, y + 61), Vector2(x + 40, y + 56), Color("#9eaeb6"), 2)

func draw_spall(at: Vector2) -> void:
	var contour := PackedVector2Array([Vector2(0, 0), Vector2(40, 0), Vector2(40, 3), Vector2(29, 3), Vector2(25, 8), Vector2(17, 8), Vector2(13, 13), Vector2(5, 11), Vector2(7, 6), Vector2(0, 6)])
	for i in contour.size():
		contour[i] += at
	draw_colored_polygon(contour, Color("#81949f"))
