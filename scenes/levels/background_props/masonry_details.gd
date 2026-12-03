@tool
extends Node2D
## 只在实体砖的正面绘制磨损。自然外角随 TileMap 的相邻关系改变。

@export_enum("旧楼", "夜站", "暗厂房", "夕阳废墟") var chapter := 0:
	set(value):
		chapter = value
		queue_redraw()

const SHADE := [Color("#38464f"), Color("#363349"), Color("#111e1d"), Color("#383448")]
const DUST := [Color("#899296"), Color("#77718a"), Color("#50655c"), Color("#8b7883")]
const PATINA := [Color("#69807b"), Color("#626077"), Color("#485e51"), Color("#69716e")]

var _world: TileMapLayer

func _ready() -> void:
	_world = get_parent() as TileMapLayer
	if _world != null:
		_world.changed.connect(queue_redraw)


func _is_masonry(cell: Vector2i) -> bool:
	return _world.get_cell_source_id(cell) == 5 and _world.get_cell_atlas_coords(cell).y < 6


func _draw() -> void:
	if _world == null or not _world.enabled or _world.tile_set == null:
		return
	var tile_size := _world.tile_set.tile_size
	if tile_size != Vector2i(32, 32):
		return
	for cell in _world.get_used_cells_by_id(5):
		if not _is_masonry(cell):
			continue
		var pattern := hash(cell * 31 + Vector2i(chapter * 41, chapter * 59))
		var top_left := _world.map_to_local(cell) - Vector2(16, 16)
		# 只有外露的边才加角饰。单向平台和机关图块完全跳过。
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
	draw_colored_polygon(chips, Color(PATINA[chapter], 0.62))
	draw_line(corner + Vector2(2, 16) * axis, corner + Vector2(2, 21) * axis, Color(SHADE[chapter], 0.65), 1)
	draw_line(corner + Vector2(9, 10) * axis, corner + Vector2(13, 10) * axis, Color(DUST[chapter], 0.45), 1)
	if chapter == 3 and on_top:
		# 断楼板最外端的一点苔，避开踏面中段。
		var sprig := PackedVector2Array([Vector2(1, 0), Vector2(2, -4), Vector2(4, -2),
			Vector2(6, -5), Vector2(6, 0)])
		for i in sprig.size():
			sprig[i] = corner + sprig[i] * axis
		draw_colored_polygon(sprig, Color(PATINA[chapter], 0.74))
	if chapter == 3 and not on_top:
		var wire := PackedVector2Array([Vector2(2, 8), Vector2(4, 1), Vector2(4, -5), Vector2(7, -8)])
		for i in wire.size():
			wire[i] = corner + wire[i] * axis
		draw_polyline(wire, Color(PATINA[chapter], 0.65), 1)


func _draw_face(origin: Vector2, style: int) -> void:
	var shadow := Color(SHADE[chapter], 0.64)
	var scuff := Color(DUST[chapter], 0.37)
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
			draw_rect(Rect2(origin + Vector2(9, 10), Vector2(2, 10)), Color(PATINA[chapter], 0.54))
			draw_rect(Rect2(origin + Vector2(11, 12), Vector2(4, 4)), shadow)
			draw_rect(Rect2(origin + Vector2(15, 13), Vector2(3, 2)), scuff)
