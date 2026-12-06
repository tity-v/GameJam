@tool
extends Node2D
## 旧楼布景的第二层：天花板收边、墙面色带、立管、踢脚线、前景立柱。
## 支持任意房间宽度，并自动避开 BackWall 的破洞/窗洞与 Interior 玻璃幕墙。

@export_enum("墙面", "前景") var part := 0:
	set(value):
		part = value
		queue_redraw()
## 窗/通风口/立柱的位置来源。为空时退回默认值，不会报错。
@export var interior: NodePath = ^"../Interior"
## 地面轮廓的来源。为空时立管一律画到墙脚。
@export var world: NodePath = ^"../World"
## 背景墙 TileMapLayer，用来识别挖出的洞口与玻璃幕墙范围。
@export var back_wall: NodePath = ^"../BackWall"
## 天花板横梁厚度。窗顶最低是 y=32，所以别超过 40。
@export var ceiling_depth := 36.0:
	set(value):
		ceiling_depth = value
		queue_redraw()
## 墙面腰线高度。
@export var waist_y := 300.0:
	set(value):
		waist_y = value
		queue_redraw()
## 立管根数。
@export var pipe_count := 2:
	set(value):
		pipe_count = value
		queue_redraw()
## 立管最小间距。
@export var pipe_gap := 340.0:
	set(value):
		pipe_gap = value
		queue_redraw()
## 只影响渗水痕长度和法兰相位，换个数就是另一间房。
@export var variation := 1:
	set(value):
		variation = value
		queue_redraw()

const DEFAULT_COLS := 40
const H := 704.0
const CELL := 32.0
const COL_MIN := 2

const DARK := Color("#6b7c88")
const DARKER := Color("#5a6b78")
const BRIGHT := Color("#a3b4be")
const HILIGHT := Color("#b0c0c9")
const FORE := Color("#445468")

func _room_cols() -> int:
	var max_col := DEFAULT_COLS - 1
	for path in [back_wall, world]:
		var layer := get_node_or_null(path) as TileMapLayer
		if layer == null:
			continue
		var used := layer.get_used_rect()
		if used.size != Vector2i.ZERO:
			max_col = maxi(max_col, used.end.x - 1)
	return maxi(DEFAULT_COLS, max_col + 1)

func _room_width() -> float:
	return float(_room_cols()) * CELL

func _collect_openings() -> Array[Rect2]:
	var out: Array[Rect2] = []
	var parent := get_parent()
	if parent == null:
		return out
	for child in parent.get_children():
		if child.has_method("get_world_openings"):
			var rects: Variant = child.call("get_world_openings")
			if rects is Array:
				for r in rects:
					if r is Rect2:
						out.append(r)
	return out

func _rect_hits_openings(rect: Rect2, openings: Array[Rect2]) -> bool:
	for op in openings:
		if rect.intersects(op):
			return true
	return false

func _is_solid_wall_cell(col: int, row: int, bw: TileMapLayer, openings: Array[Rect2]) -> bool:
	var cell_rect := Rect2(float(col) * CELL + 2.0, float(row) * CELL + 2.0, CELL - 4.0, CELL - 4.0)
	if _rect_hits_openings(cell_rect, openings):
		return false
	if bw == null or bw.get_used_rect().size == Vector2i.ZERO:
		return true
	var cell := Vector2i(col, row)
	var src := bw.get_cell_source_id(cell)
	if src < 0 or src == 2:
		return false
	if src == 0:
		var atlas := bw.get_cell_atlas_coords(cell)
		if atlas.y >= 1:
			return false
	return true

func _draw() -> void:
	if part == 1:
		draw_foreground()
		return
	var cols := _room_cols()
	var bw := get_node_or_null(back_wall) as TileMapLayer
	var openings := _collect_openings()
	var tops := floor_tops(cols)
	draw_waist(cols, bw, openings)
	draw_ceiling(cols, bw, openings)
	draw_stains(cols, bw, openings)
	draw_contact_shadow(cols, tops, bw, openings)
	draw_skirting(cols, tops, bw, openings)
	draw_pipes(cols, tops, bw, openings)

## 接地阴影：地面往上 88px 由透明渐变到暗。
func draw_contact_shadow(cols: int, tops: PackedFloat32Array, bw: TileMapLayer, openings: Array[Rect2]) -> void:
	var clear := Color(DARKER, 0.0)
	var heavy := Color(DARKER, 0.22)
	for column in range(COL_MIN, cols - 2):
		var top: float = tops[column]
		if top <= ceiling_depth + 40.0 or top >= H:
			continue
		var row := clampi(int((top - 16.0) / CELL), 0, 21)
		if not _is_solid_wall_cell(column, row, bw, openings):
			continue
		var x := float(column) * CELL
		var wide := CELL + 1.0
		var quad := PackedVector2Array([
			Vector2(x, top - 88.0), Vector2(x + wide, top - 88.0),
			Vector2(x + wide, top - 15.0), Vector2(x, top - 15.0),
		])
		draw_polygon(quad, PackedColorArray([clear, clear, heavy, heavy]))

## 腰线：一条旧漆色带。按格检查，遇到洞口/窗户/玻璃幕墙自动断开。
func draw_waist(cols: int, bw: TileMapLayer, openings: Array[Rect2]) -> void:
	var waist_row := clampi(int(waist_y / CELL), 0, 21)
	for column in range(cols):
		var x := float(column) * CELL
		if not _is_solid_wall_cell(column, waist_row, bw, openings):
			continue
		if _rect_hits_openings(Rect2(x, waist_y - 2.0, CELL, 13.0), openings):
			continue
		draw_rect(Rect2(x, waist_y, CELL + 0.5, 9.0), Color(DARK, 0.34))
		draw_rect(Rect2(x, waist_y + 9.0, CELL + 0.5, 2.0), Color(BRIGHT, 0.28))
		draw_rect(Rect2(x, waist_y - 2.0, CELL + 0.5, 2.0), Color(DARKER, 0.18))

## 天花板：一段压暗的梁底 + 稀疏宽梁头 + 底缘亮线。
func draw_ceiling(cols: int, bw: TileMapLayer, openings: Array[Rect2]) -> void:
	if ceiling_depth <= 0.0:
		return
	var width := float(cols) * CELL
	for column in range(cols):
		var x := float(column) * CELL
		if bw != null and bw.get_used_rect().size != Vector2i.ZERO and not _is_solid_wall_cell(column, 0, bw, openings):
			continue
		if _rect_hits_openings(Rect2(x, 0.0, CELL, ceiling_depth), openings):
			continue
		draw_rect(Rect2(x, 0.0, CELL + 0.5, ceiling_depth), Color(DARK, 0.46))
		draw_rect(Rect2(x, ceiling_depth - 2.0, CELL + 0.5, 2.0), Color(BRIGHT, 0.42))
	var x := 40.0
	var index := 0
	while x < width - 40.0:
		var depth := ceiling_depth + (7.0 if index % 2 == 0 else 3.0)
		var col := clampi(int(x / CELL), 0, cols - 1)
		if not _rect_hits_openings(Rect2(x - 4.0, 0.0, 62.0, depth + 2.0), openings) and _is_solid_wall_cell(col, 1, bw, openings):
			draw_rect(Rect2(x, 0.0, 58.0, depth), Color(DARKER, 0.42))
			draw_rect(Rect2(x - 4.0, 0.0, 4.0, depth - 3.0), Color(DARKER, 0.28))
		x += 240.0
		index += 1

## 渗水痕：从梁缝往下拖的浅色竖条。
func draw_stains(cols: int, bw: TileMapLayer, openings: Array[Rect2]) -> void:
	var width := float(cols) * CELL
	var spots := [214.0, 742.0, 1114.0, 1520.0, 2060.0]
	for i in spots.size():
		var x: float = spots[i] + float(variation % 3) * 26.0
		if x >= width - 48.0:
			continue
		var length := 54.0 + float((i * 37 + variation * 13) % 70)
		if _rect_hits_openings(Rect2(x, ceiling_depth, 8.0, length), openings):
			continue
		var col := clampi(int(x / CELL), 0, cols - 1)
		if not _is_solid_wall_cell(col, 2, bw, openings):
			continue
		draw_rect(Rect2(x, ceiling_depth, 5.0, length), Color(DARKER, 0.12))
		draw_rect(Rect2(x + 5.0, ceiling_depth, 3.0, length * 0.6), Color(DARKER, 0.09))

## 踢脚线：沿真实地面轮廓走，遇到墙洞/幕墙时断开。
func draw_skirting(cols: int, tops: PackedFloat32Array, bw: TileMapLayer, openings: Array[Rect2]) -> void:
	for column in range(COL_MIN, cols - 2):
		var top: float = tops[column]
		if top <= ceiling_depth or top >= H:
			continue
		var row := clampi(int((top - 10.0) / CELL), 0, 21)
		if not _is_solid_wall_cell(column, row, bw, openings):
			continue
		var x := float(column) * CELL
		draw_rect(Rect2(x, top - 13.0, CELL + 1.0, 13.0), Color(DARKER, 0.62))
		draw_rect(Rect2(x, top - 15.0, CELL + 1.0, 2.0), Color(BRIGHT, 0.30))

## 立管：避开窗、玻璃幕墙、墙洞与壁柱。
func draw_pipes(cols: int, tops: PackedFloat32Array, bw: TileMapLayer, openings: Array[Rect2]) -> void:
	var columns := pipe_columns(cols, bw, openings)
	for x in columns:
		var bottom := wall_bottom(x, cols, tops)
		if bottom <= ceiling_depth + 40.0:
			continue
		var col := clampi(int(x / CELL), 0, cols - 1)
		if not _is_solid_wall_cell(col, 4, bw, openings) or not _is_solid_wall_cell(col, 10, bw, openings):
			continue
		var top := ceiling_depth
		var height := bottom - top
		draw_rect(Rect2(x, top, 16.0, height), Color(DARK, 0.9))
		draw_rect(Rect2(x + 11.0, top, 4.0, height), Color(BRIGHT, 0.26))
		draw_rect(Rect2(x - 5.0, bottom - 11.0, 26.0, 11.0), Color(DARKER, 0.85))
		var y := top + 52.0 + fmod(float(variation * 17), 60.0)
		while y < bottom - 20.0:
			draw_rect(Rect2(x - 3.0, y, 22.0, 6.0), Color(DARKER, 0.7))
			y += 150.0
	if not columns.is_empty():
		draw_notice(columns[0], cols, tops, bw, openings)

## 墙面告示板
func draw_notice(x: float, cols: int, tops: PackedFloat32Array, bw: TileMapLayer, openings: Array[Rect2]) -> void:
	var bottom := wall_bottom(x, cols, tops)
	var top := bottom - 214.0
	if top < ceiling_depth + 60.0 or top < waist_y:
		return
	var width := 52.0
	var n_rect := Rect2(x - 20.0, top, width, 62.0)
	if _rect_hits_openings(n_rect, openings):
		return
	var col := clampi(int(x / CELL), 0, cols - 1)
	var row := clampi(int((top + 30.0) / CELL), 0, 21)
	if not _is_solid_wall_cell(col, row, bw, openings):
		return
	draw_rect(n_rect, Color(DARKER, 0.9))
	draw_rect(Rect2(x - 16.0, top + 4.0, width - 8.0, 54.0), Color(DARK, 0.95))
	draw_rect(Rect2(x - 16.0, top + 4.0, width - 8.0, 2.0), Color(BRIGHT, 0.3))
	for row_i in 4:
		draw_rect(Rect2(x - 11.0, top + 13.0 + row_i * 10.0, width - 20.0, 3.0), Color(DARKER, 0.75))

## 前景：左右两根立柱剪影。
func draw_foreground() -> void:
	var width := _room_width()
	for x in [22.0, width - 68.0]:
		draw_rect(Rect2(x, 0, 46.0, H), FORE)
		draw_rect(Rect2(x + 5.0, 0, 3.0, H), Color(HILIGHT, 0.16))
		draw_rect(Rect2(x + 41.0, 0, 5.0, H), Color(DARKER, 0.5))
		var y := 96.0
		while y < H:
			draw_rect(Rect2(x + 5.0, y, 36.0, 3.0), Color(DARKER, 0.55))
			y += 168.0

## 每列的地面高度（像素）。
func floor_tops(cols: int) -> PackedFloat32Array:
	var tops := PackedFloat32Array()
	tops.resize(cols)
	tops.fill(H)
	var layer := get_node_or_null(world) as TileMapLayer
	if layer == null:
		return tops
	var best := {}
	for cell in layer.get_used_cells():
		if cell.x < 0 or cell.x >= cols or cell.y < 0 or cell.y > 21:
			continue
		if not best.has(cell.x) or cell.y < best[cell.x]:
			best[cell.x] = cell.y
	for column in best:
		tops[column] = float(best[column]) * CELL
	return tops

func wall_bottom(x: float, cols: int, tops: PackedFloat32Array) -> float:
	return tops[clampi(int(x / CELL), 0, cols - 1)]

func pipe_columns(cols: int, bw: TileMapLayer, openings: Array[Rect2]) -> Array[float]:
	var width := float(cols) * CELL
	var target_count := pipe_count if cols <= DEFAULT_COLS else maxi(pipe_count, 3)
	var blocked := blocked_spans(cols, width, bw, openings)
	var picked: Array[float] = []
	var best_gap := -1.0
	var best_x := -1.0
	var x := 96.0
	while x <= width - 96.0:
		if not in_spans(x, blocked):
			var gap := minf(x, width - x)
			if gap > best_gap:
				best_gap = gap
				best_x = x
		x += 40.0
	if best_x < 0.0:
		return picked
	picked.append(best_x)
	x = 96.0
	while x <= width - 96.0 and picked.size() < target_count:
		var ok := not in_spans(x, blocked)
		if ok:
			for prev_x in picked:
				if absf(x - prev_x) < pipe_gap:
					ok = false
					break
		if ok:
			picked.append(x)
		x += 40.0
	return picked

func blocked_spans(cols: int, width: float, bw: TileMapLayer, openings: Array[Rect2]) -> Array[Vector2]:
	var spans: Array[Vector2] = [Vector2(0, 84), Vector2(width - 84, width)]
	for op in openings:
		spans.append(Vector2(op.position.x - 44.0, op.end.x + 44.0))
	var source := get_node_or_null(interior)
	if source != null:
		var vent: Vector2i = source.get("vent")
		spans.append(Vector2(vent.x - 40, vent.x + 118))
		var pier: int = source.get("pier_x")
		spans.append(Vector2(pier - 50, pier + 50))
	if bw != null:
		for col in range(COL_MIN, cols - 2):
			for row in range(2, 18):
				if not _is_solid_wall_cell(col, row, bw, openings):
					var cx := float(col) * CELL
					spans.append(Vector2(cx - 24.0, cx + CELL + 24.0))
					break
	return spans

func in_spans(x: float, spans: Array[Vector2]) -> bool:
	for span in spans:
		if x >= span.x and x <= span.y:
			return true
	return false
