@tool
extends Node2D
## 只在实体砖的正面绘制磨损。自然外角随 TileMap 的相邻关系改变。

@export_enum("旧楼", "夜站", "暗厂房", "夕阳废墟") var chapter := 0:
	set(value):
		chapter = value
		queue_redraw()

const SHADE := [Color("#38464f"), Color("#363349"), Color("#111e1d"), Color("#383448")]
const DUST := [Color("#96a3a8"), Color("#747080"), Color("#4f6158"), Color("#907e88")]
const PATINA := [Color("#738f89"), Color("#66647c"), Color("#4a6154"), Color("#757e7a")]
## 蔚蓝式实心深层渐暗底色（分章节校准，远低于各章 glow_threshold）
const INTERIOR_VOID := [
	Color("#172027"),
	Color("#12111e"),
	Color("#060c0c"),
	Color("#120f1c"),
]
const DEPTH_ALPHAS := [0.0, 0.0, 0.0, 0.24, 0.56, 0.78]
const MAX_DEPTH := 5

var _world: TileMapLayer

func _ready() -> void:
	_world = get_parent() as TileMapLayer
	if _world != null:
		_world.changed.connect(queue_redraw)


func _is_masonry(cell: Vector2i) -> bool:
	return _world.get_cell_source_id(cell) == 5 and _world.get_cell_atlas_coords(cell).y < 6


func _is_solid_terrain(cell: Vector2i) -> bool:
	var sid := _world.get_cell_source_id(cell)
	return (sid == 5 and _world.get_cell_atlas_coords(cell).y < 6) or sid == 12


func _compute_solid_depths() -> Dictionary:
	var solid_set := {}
	var min_x := 999999
	var max_x := -999999
	var min_y := 999999
	var max_y := -999999

	for cell in _world.get_used_cells_by_id(5):
		if _world.get_cell_atlas_coords(cell).y < 6:
			solid_set[cell] = true
	for cell in _world.get_used_cells_by_id(12):
		solid_set[cell] = true

	if solid_set.is_empty():
		return {}

	for cell in solid_set.keys():
		if cell.x < min_x: min_x = cell.x
		if cell.x > max_x: max_x = cell.x
		if cell.y < min_y: min_y = cell.y
		if cell.y > max_y: max_y = cell.y

	var depths := {}
	var queue: Array[Vector2i] = []
	var cardinals := [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]

	for cell in solid_set.keys():
		var touches_interior_air := false
		for dir in cardinals:
			var nb: Vector2i = cell + dir
			if nb.x >= min_x and nb.x <= max_x and nb.y >= min_y and nb.y <= max_y:
				if not solid_set.has(nb):
					touches_interior_air = true
					break
		if touches_interior_air:
			depths[cell] = 1
			queue.append(cell)

	var head := 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		var cur_d: int = depths[cur]
		if cur_d >= MAX_DEPTH:
			continue
		for dir in cardinals:
			var nb: Vector2i = cur + dir
			if solid_set.has(nb) and not depths.has(nb):
				depths[nb] = cur_d + 1
				queue.append(nb)

	for cell in solid_set.keys():
		if not depths.has(cell):
			depths[cell] = MAX_DEPTH

	return depths


func _draw() -> void:
	if _world == null or not _world.enabled or _world.tile_set == null:
		return
	var tile_size := _world.tile_set.tile_size
	if tile_size != Vector2i(32, 32):
		return

	var depths := _compute_solid_depths()

	for cell in _world.get_used_cells_by_id(5):
		if not _is_masonry(cell):
			continue
		var d: int = depths.get(cell, 1)
		if d > 1:
			continue
		var pattern := hash(cell * 31 + Vector2i(chapter * 41, chapter * 59))
		var top_left := _world.map_to_local(cell) - Vector2(16, 16)
		# 只有外露的边才加角饰。单向平台、变体砖和机关图块完全跳过。
		var above := _world.get_cell_source_id(cell + Vector2i.UP) == -1
		var below := _world.get_cell_source_id(cell + Vector2i.DOWN) == -1
		if (above or below) and posmod(pattern, 3) == 0:
			var left := _world.get_cell_source_id(cell + Vector2i.LEFT) == -1
			var right := _world.get_cell_source_id(cell + Vector2i.RIGHT) == -1
			if left or right:
				_draw_corner(top_left, left, above)
				continue
		# 每组砖只落一处细节。保护最上面几像素的踏面亮边。
		if posmod(pattern, 17) == 0:
			_draw_face(top_left, posmod(floori(pattern / 17.0), 3))

	var void_col: Color = INTERIOR_VOID[clampi(chapter, 0, INTERIOR_VOID.size() - 1)]
	for cell in depths.keys():
		var d: int = depths[cell]
		if d < 2:
			continue
		var top_left := _world.map_to_local(cell) - Vector2(16, 16)
		var alpha: float = DEPTH_ALPHAS[mini(d, MAX_DEPTH)]
		var prev_alpha: float = DEPTH_ALPHAS[mini(d - 1, MAX_DEPTH)]
		var edge_alpha := (alpha + prev_alpha) * 0.5

		# 四周若贴着浅一层 (d-1)，则在该侧留出 4px 像素风渐暗过渡带，再填充中心深色块
		var pad_l := 4.0 if depths.get(cell + Vector2i.LEFT, MAX_DEPTH) < d else 0.0
		var pad_r := 4.0 if depths.get(cell + Vector2i.RIGHT, MAX_DEPTH) < d else 0.0
		var pad_t := 4.0 if depths.get(cell + Vector2i.UP, MAX_DEPTH) < d else 0.0
		var pad_b := 4.0 if depths.get(cell + Vector2i.DOWN, MAX_DEPTH) < d else 0.0

		draw_rect(
			Rect2(top_left + Vector2(pad_l, pad_t), Vector2(32.0 - pad_l - pad_r, 32.0 - pad_t - pad_b)),
			Color(void_col, alpha)
		)
		var strip_col := Color(void_col, edge_alpha)
		if pad_t > 0.0:
			draw_rect(Rect2(top_left + Vector2(pad_l, 0.0), Vector2(32.0 - pad_l - pad_r, pad_t)), strip_col)
		if pad_b > 0.0:
			draw_rect(Rect2(top_left + Vector2(pad_l, 32.0 - pad_b), Vector2(32.0 - pad_l - pad_r, pad_b)), strip_col)
		if pad_l > 0.0:
			draw_rect(Rect2(top_left + Vector2(0.0, pad_t), Vector2(pad_l, 32.0 - pad_t - pad_b)), strip_col)
		if pad_r > 0.0:
			draw_rect(Rect2(top_left + Vector2(32.0 - pad_r, pad_t), Vector2(pad_r, 32.0 - pad_t - pad_b)), strip_col)
		# 角交界补全（避免两边都退让时 4x4 角落漏空白）
		if pad_t > 0.0 and pad_l > 0.0:
			draw_rect(Rect2(top_left, Vector2(pad_l, pad_t)), strip_col)
		if pad_t > 0.0 and pad_r > 0.0:
			draw_rect(Rect2(top_left + Vector2(32.0 - pad_r, 0.0), Vector2(pad_r, pad_t)), strip_col)
		if pad_b > 0.0 and pad_l > 0.0:
			draw_rect(Rect2(top_left + Vector2(0.0, 32.0 - pad_b), Vector2(pad_l, pad_b)), strip_col)
		if pad_b > 0.0 and pad_r > 0.0:
			draw_rect(Rect2(top_left + Vector2(32.0 - pad_r, 32.0 - pad_b), Vector2(pad_r, pad_b)), strip_col)


func _draw_corner(origin: Vector2, on_left: bool, on_top: bool) -> void:
	var corner := origin + Vector2(0 if on_left else 32, 0 if on_top else 32)
	var axis := Vector2(1 if on_left else -1, 1 if on_top else -1)
	var chips := PackedVector2Array([
		Vector2(2, 6), Vector2(9, 6), Vector2(9, 7), Vector2(13, 7),
		Vector2(13, 9), Vector2(8, 9), Vector2(8, 12), Vector2(5, 12),
		Vector2(5, 16), Vector2(2, 16),
	])
	for i in chips.size():
		chips[i] = corner + chips[i] * axis
	draw_colored_polygon(chips, Color(PATINA[chapter], 0.86))
	draw_line(corner + Vector2(2, 16) * axis, corner + Vector2(2, 21) * axis, Color(SHADE[chapter], 0.88), 1)
	draw_line(corner + Vector2(9, 10) * axis, corner + Vector2(13, 10) * axis, Color(DUST[chapter], 0.82), 1)
	if on_top:
		draw_line(corner + Vector2(1, 1) * axis, corner + Vector2(11, 1) * axis, Color(DUST[chapter], 0.72), 1)
	if chapter == 3 and on_top:
		# 断楼板最外端的一点苔，避开踏面中段。
		var sprig := PackedVector2Array([Vector2(1, 0), Vector2(2, -4), Vector2(4, -2),
			Vector2(6, -5), Vector2(6, 0)])
		for i in sprig.size():
			sprig[i] = corner + sprig[i] * axis
		draw_colored_polygon(sprig, Color(PATINA[chapter], 0.90))
	if chapter == 3 and not on_top:
		var wire := PackedVector2Array([Vector2(2, 8), Vector2(4, 1), Vector2(4, -5), Vector2(7, -8)])
		for i in wire.size():
			wire[i] = corner + wire[i] * axis
		draw_polyline(wire, Color(PATINA[chapter], 0.84), 1)


func _draw_face(origin: Vector2, style: int) -> void:
	var shadow := Color(SHADE[chapter], 0.76)
	var scuff := Color(DUST[chapter], 0.56)
	match style:
		0:
			var crack := PackedVector2Array([origin + Vector2(7, 12), origin + Vector2(12, 12),
				origin + Vector2(15, 15), origin + Vector2(19, 15), origin + Vector2(24, 19)])
			draw_polyline(crack, shadow, 1)
			draw_line(origin + Vector2(14, 16), origin + Vector2(13, 20), shadow, 1)
			draw_line(origin + Vector2(19, 16), origin + Vector2(23, 19), scuff, 1)
		1:
			var wear := PackedVector2Array([origin + Vector2(6, 15), origin + Vector2(19, 15),
				origin + Vector2(19, 16), origin + Vector2(24, 16), origin + Vector2(24, 18),
				origin + Vector2(14, 18), origin + Vector2(14, 19), origin + Vector2(6, 19)])
			draw_colored_polygon(wear, scuff)
			draw_rect(Rect2(origin + Vector2(10, 20), Vector2(4, 1)), shadow)
		2:
			draw_rect(Rect2(origin + Vector2(9, 10), Vector2(2, 10)), Color(PATINA[chapter], 0.74))
			draw_rect(Rect2(origin + Vector2(11, 12), Vector2(4, 4)), shadow)
			draw_rect(Rect2(origin + Vector2(15, 13), Vector2(3, 2)), scuff)
