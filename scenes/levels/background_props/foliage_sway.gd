@tool
extends Node2D
## 地面互动草叶、细藤与工业小零件。

const Bounds = preload("res://scripts/actor_bounds.gd")

@export_enum("旧楼", "夜站", "暗厂房", "夕阳废墟") var chapter := 0:
	set(value):
		chapter = clampi(value, 0, 3)
		if is_inside_tree():
			_rebuild()

@export var auto_populate := true:
	set(value):
		auto_populate = value
		if is_inside_tree():
			_rebuild()

@export_range(0.0, 1.5, 0.05) var density := 1.0:
	set(value):
		density = clampf(value, 0.0, 1.5)
		if is_inside_tree():
			_rebuild()

@export var enable_parts := true:
	set(value):
		enable_parts = value
		if is_inside_tree():
			_rebuild()

@export var enable_grass := true:
	set(value):
		enable_grass = value
		if is_inside_tree():
			_rebuild()

@export var enable_vines := true:
	set(value):
		enable_vines = value
		if is_inside_tree():
			_rebuild()

## 摆动更新频率。30 与 60 在 2px 草叶上看不出差别，但省一半运算。
@export_range(10.0, 60.0, 5.0) var update_hz := 30.0
## 只更新「视口 ± 这个像素范围」内的草叶；远处冻结在静止姿态，不参与每帧运算。
## 必须大于 0，否则屏幕边缘的草会当着玩家面停住。
@export_range(0.0, 1600.0, 32.0) var update_padding := 480.0

const PALETTES := [
	[Color("#4b635e"), Color("#5c7670"), Color("#6f8b84"), Color("#869f97")],
	[Color("#2c3c54"), Color("#394d68"), Color("#4a607a"), Color("#5d707e")],
	[Color("#1a2d28"), Color("#264038"), Color("#345449"), Color("#446055")],
	[Color("#30434d"), Color("#425861"), Color("#587073"), Color("#78827a")],
]

const PART_COLORS := {
	"wire_dark": Color("#485b67"),
	"wire_mid": Color("#5e7380"),
	"wire_lit": Color("#7c909c"),
	"scrap_mid": Color("#6e838e"),
	"scrap_lit": Color("#899da6"),
	"shim_dark": Color("#506370"),
	"shim_rust": Color("#6e686a"),
	"paper_ch2": Color("#5b587c"),
	"paper_ch3": Color("#48594d"),
}

const COVER_RATE := [0.42, 0.50, 0.34, 0.64]
const VINE_RATE := [0.14, 0.22, 0.14, 0.28]
const WIND_AMP := [0.18, 0.26, 0.10, 0.38]
const WIND_SPEED := [1.45, 1.80, 0.90, 2.25]

var _world: TileMapLayer
var _moss_strips: Array[Dictionary] = [] # {x, y, w, lip, is_wire_base}
var _blades: Array[Dictionary] = []      # {x, y, h, kind("grass"|"wire"|"scrap"|"shim"), phase, bend, vel, shade, tip, last_step}
var _vines: Array[Dictionary] = []       # {x, y, len, is_wire, phase, bend, vel, leaf_side, last_step}
var _rows: Dictionary = {}
var _last_x: Dictionary = {}
var _time := 0.0
var _rebuilding := false
## 按 update_hz 累积的时间，攒够一步才真正运算。
var _acc := 0.0
## 上一次实际绘制用的 x 窗口。相机移动超过 8px 才重绘，避免走动时每帧重建上万个 draw_rect。
var _drawn_win := Rect2(-1.0e7, -1.0e7, 2.0e7, 2.0e7)


func _ready() -> void:
	z_index = 1
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_world = get_parent() as TileMapLayer
	if _world != null and not _world.changed.is_connected(_on_world_changed):
		_world.changed.connect(_on_world_changed)
	if Engine.is_editor_hint():
		set_physics_process(false)
	_rebuild.call_deferred()


func _on_world_changed() -> void:
	if not _rebuilding and is_inside_tree():
		_rebuild.call_deferred()


func _is_terrain_solid(cell: Vector2i) -> bool:
	if _world == null:
		return false
	var sid := _world.get_cell_source_id(cell)
	if sid == 5:
		return _world.get_cell_atlas_coords(cell).y < 6
	return sid == 10 or sid == 12


func _is_any_solid(cell: Vector2i) -> bool:
	if _world == null:
		return false
	var sid := _world.get_cell_source_id(cell)
	if sid == -1:
		return false
	if sid == 5:
		return _world.get_cell_atlas_coords(cell).y < 6
	return sid == 0 or sid == 1 or sid == 2 or sid == 10 or sid == 12


func _collect_forbidden_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	var root := _world.get_parent() if _world != null else null
	if root == null:
		return rects
	var mechs := root.get_node_or_null("Mechanisms")
	if mechs != null:
		for child in mechs.get_children():
			if not (child is Node2D) or child is Marker2D:
				continue
			var n2 := child as Node2D
			var bsize = n2.get("block_size")
			if bsize is Vector2 and bsize.x > 0.0 and bsize.y > 0.0:
				var sx := absf(n2.scale.x) if absf(n2.scale.x) > 0.001 else 1.0
				var sy := absf(n2.scale.y) if absf(n2.scale.y) > 0.001 else 1.0
				rects.append(Rect2(n2.position, Vector2(bsize.x * sx, bsize.y * sy)).grow(6.0))
			elif n2.get("cells") is Vector2i:
				var cells_v: Vector2i = n2.get("cells")
				rects.append(Rect2(n2.position, Vector2(cells_v) * 32.0).grow(6.0))
			else:
				var size := Vector2(44, 44)
				var box_sz = n2.get("box_size")
				if box_sz is Vector2 and box_sz.x > 0.0 and box_sz.y > 0.0:
					size = box_sz
				rects.append(Rect2(n2.position - size * 0.5, size).grow(6.0))
	var respawn := root.get_node_or_null("RespawnPoint") as Node2D
	if respawn != null:
		rects.append(Rect2(respawn.position - Vector2(20, 28), Vector2(40, 56)))
	return rects


func _hits_forbidden(r: Rect2, forbidden: Array[Rect2]) -> bool:
	for f in forbidden:
		if f.intersects(r):
			return true
	return false


func _rebuild() -> void:
	_rebuilding = true
	_moss_strips.clear()
	_blades.clear()
	_vines.clear()
	_rows.clear()
	# 重建后先按全量画一次，避免沿用上一套草叶的裁剪窗口。
	_drawn_win = Rect2(-1.0e7, -1.0e7, 2.0e7, 2.0e7)
	if not auto_populate or density <= 0.01 or _world == null or not _world.enabled:
		_rebuilding = false
		queue_redraw()
		return

	var forbidden := _collect_forbidden_rects()
	var top_cells: Dictionary = {}
	var bot_cells: Array[Vector2i] = []
	var room_bounds := _world.get_used_rect()

	for cell in _world.get_used_cells():
		if not _is_terrain_solid(cell):
			continue
		if cell.y > room_bounds.position.y and not _is_any_solid(cell + Vector2i.UP) and _world.get_cell_source_id(cell + Vector2i.UP) == -1:
			top_cells[cell] = true
		if cell.y < room_bounds.end.y - 2 and _world.get_cell_source_id(cell + Vector2i.DOWN) == -1 and _world.get_cell_source_id(cell + Vector2i(0, 2)) == -1:
			bot_cells.append(cell)

	var by_y: Dictionary = {}
	for cell in top_cells.keys():
		var cy: int = cell.y
		if not by_y.has(cy):
			by_y[cy] = []
		by_y[cy].append(cell.x)

	var cover_prob: float = clampf(float(COVER_RATE[chapter]) * density, 0.0, 0.92)
	var sorted_ys: Array = by_y.keys()
	sorted_ys.sort()

	for cy in sorted_ys:
		var xs: Array = by_y[cy]
		xs.sort()
		var i := 0
		while i < xs.size():
			var start_x: int = xs[i]
			var end_x: int = start_x
			while i + 1 < xs.size() and xs[i + 1] == end_x + 1:
				i += 1
				end_x = xs[i]
			_populate_span(start_x, end_x, int(cy), cover_prob, forbidden)
			i += 1

	# 悬挑底面细垂线缆（Ch1为主）或细垂藤（Ch2..Ch4）
	if enable_vines:
		var vine_prob: float = clampf(float(VINE_RATE[chapter]) * density, 0.0, 0.65)
		for cell in bot_cells:
			var h: int = absi(hash(cell * 73 + Vector2i(chapter * 19, 11)))
			if float(h % 100) / 100.0 > vine_prob:
				continue
			var wx: float = floorf(float(cell.x * 32 + 6 + (h % 20)) / 2.0) * 2.0
			var wy: float = float((cell.y + 1) * 32)
			var vlen: int = 10 + (h % 5) * 4
			var vine_rect := Rect2(wx - 6, wy, 12, vlen + 6)
			if _hits_forbidden(vine_rect, forbidden):
				continue
			var is_wire_vine: bool = (chapter == 0) and ((h % 6) != 0)
			_vines.append({
				"x": wx,
				"y": wy,
				"len": vlen,
				"is_wire": is_wire_vine,
				"phase": float(h % 628) * 0.01,
				"bend": 0.0,
				"vel": 0.0,
				"leaf_side": 1 if (h & 1) == 0 else -1,
				"last_step": 0,
			})

	_rebuilding = false
	queue_redraw()


func _populate_span(start_x: int, end_x: int, cy: int, cover_prob: float, forbidden: Array[Rect2]) -> void:
	var wy := float(cy * 32)
	var span_seed: int = absi(hash(Vector2i(start_x * 17 + cy * 31, chapter * 43 + end_x)))
	var px := start_x * 32 + 2
	var limit_x := (end_x + 1) * 32 - 4
	var strip_start := -1

	while px <= limit_x:
		var patch_wave := sin(float(px) * 0.025 + float(span_seed % 100) * 0.13) * 0.5 + 0.5
		var micro_noise := float(absi(hash(Vector2i(px / 8, cy * 53 + chapter))) % 100) * 0.01
		var threshold := 1.0 - cover_prob
		var active := (patch_wave * 0.72 + micro_noise * 0.28) >= threshold
		var probe := Rect2(float(px - 2), wy - 10.0, 6.0, 14.0)
		if active and not _hits_forbidden(probe, forbidden):
			if strip_start < 0:
				strip_start = px
			var b_hash: int = absi(hash(Vector2i(px * 13 + cy * 29, chapter * 97 + 7)))
			# 第一章按稍微宽松的零件排布步长（4~6px），二三四章连片 4px 草簇
			var stride := 6 if chapter == 0 else 4
			var step_ok: bool = ((px - strip_start) % stride == 0) or ((b_hash % 9) == 0)
			if step_ok:
				var kind := "grass"
				if chapter == 0:
					# 第一章约 84% 为低矮可互动工业零件（wire / scrap / shim），仅 ~16% 偶尔点缀稀疏淡苔草
					var roll: int = b_hash % 100
					if roll < 40:
						kind = "wire"
					elif roll < 64:
						kind = "scrap"
					elif roll < 84:
						kind = "shim"
					else:
						kind = "grass"
				elif chapter == 1 and (b_hash % 12) == 0:
					kind = "scrap"
				elif chapter == 2 and (b_hash % 11) == 0:
					kind = "scrap"

				var allow_this := (enable_parts and kind != "grass") or (enable_grass and kind == "grass")
				if allow_this:
					var h_art: int = 2 + (b_hash % 3)
					if kind == "shim":
						h_art = 2
					elif kind == "wire":
						h_art = 2 + (b_hash % 2) # 4~6px 低矮线头
					elif kind == "grass" and chapter != 0 and (b_hash % 13) == 0 and chapter != 2:
						h_art = 5
					var idx := _blades.size()
					_blades.append({
						"x": float(px),
						"y": wy,
						"h": h_art,
						"kind": kind,
						"phase": float(px) * 0.045 + float(b_hash % 100) * 0.03,
						"bend": 0.0,
						"vel": 0.0,
						"shade": (b_hash >> 2) % 3,
						"tip": (b_hash % 6) == 0,
						"last_step": 0,
					})
					if not _rows.has(cy):
						_rows[cy] = PackedInt32Array()
					var arr: PackedInt32Array = _rows[cy]
					arr.append(idx)
					_rows[cy] = arr
		else:
			if strip_start >= 0 and px - strip_start >= 6:
				# 第一章多用同色电线/尘带底边，极少铺青苔条
				var wire_base: bool = (chapter == 0) and ((absi(hash(Vector2i(strip_start, cy))) % 5) != 0)
				_moss_strips.append({
					"x": float(strip_start),
					"y": wy,
					"w": float(px - strip_start),
					"lip": (absi(hash(Vector2i(strip_start, cy))) % 4) == 0,
					"wire_base": wire_base,
				})
			strip_start = -1
		px += 2

	if strip_start >= 0 and limit_x - strip_start >= 4:
		var wire_base_end: bool = (chapter == 0) and ((absi(hash(Vector2i(strip_start, cy))) % 5) != 0)
		_moss_strips.append({
			"x": float(strip_start),
			"y": wy,
			"w": float(limit_x - strip_start + 2),
			"lip": true,
			"wire_base": wire_base_end,
		})


## 当前需要参与摆动的本地 x 范围：视口 + update_padding 的余量。
## 余量必须为正，否则屏幕边缘的草会当着玩家面停住；480px 约 1.5 屏宽。
func _update_window() -> Rect2:
	var vp := get_viewport()
	if vp == null:
		return Rect2(-1.0e7, -1.0e7, 2.0e7, 2.0e7)
	var vis := vp.get_visible_rect()
	var to_world := vp.get_canvas_transform().affine_inverse()
	var inv_local := global_transform.affine_inverse()
	var a := inv_local * (to_world * vis.position)
	var b := inv_local * (to_world * vis.end)
	return Rect2(a, b - a).abs().grow(update_padding)


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or (_blades.is_empty() and _vines.is_empty()):
		return
	# 摆动按 update_hz 更新：30Hz 与 60Hz 在 2px 草叶上看不出差别，运算量直接减半。
	_acc += delta
	if _acc < 1.0 / maxf(update_hz, 1.0):
		return
	var dt := _acc
	_acc = 0.0
	_time += dt
	# 只算视口附近的草叶。4-5 宽 5728px、3136 片草，远处的摆动玩家根本看不见。
	var win := _update_window()

	var movers: Array[Dictionary] = []
	var inv_xform := global_transform.affine_inverse()
	var tree := get_tree()
	if tree != null:
		for actor in Bounds.actors(tree):
			if not (actor is Node2D):
				continue
			var n2 := actor as Node2D
			if not Bounds.available(n2):
				continue
			var r_world := Bounds.rect(n2)
			var r_local := Rect2(inv_xform * r_world.position, r_world.size)
			var id := n2.get_instance_id()
			var cx := r_local.get_center().x
			var prev_x: float = _last_x.get(id, cx)
			var vx := (cx - prev_x) / maxf(dt, 0.001)
			_last_x[id] = cx
			movers.append({"rect": r_local, "vx": vx})

		for box in tree.get_nodes_in_group("graybox_box"):
			if not (box is Node2D) or not (box as Node2D).is_visible_in_tree():
				continue
			var b2 := box as Node2D
			var bsize := Vector2(40, 40)
			if b2.get("box_size") is Vector2:
				bsize = b2.get("box_size")
			var bpos := inv_xform * b2.global_position
			var r_local := Rect2(bpos - bsize * 0.5, bsize)
			var id := b2.get_instance_id()
			var cx := r_local.get_center().x
			var prev_x: float = _last_x.get(id, cx)
			var vx := (cx - prev_x) / maxf(dt, 0.001)
			_last_x[id] = cx
			movers.append({"rect": r_local, "vx": vx})

	var dirty := false
	var amp: float = WIND_AMP[chapter]
	var spd: float = WIND_SPEED[chapter]
	# 相机移出 8px 就重绘一次：绘制也按窗口裁剪，走动时不再重建整关的草叶。
	if absf(win.position.x - _drawn_win.position.x) > 8.0:
		_drawn_win = win
		dirty = true

	for m in movers:
		var r: Rect2 = m["rect"]
		var vx: float = m["vx"]
		var row_min := floori((r.position.y - 6.0) / 32.0)
		var row_max := floori((r.end.y + 10.0) / 32.0)
		for row in range(row_min, row_max + 1):
			if not _rows.has(row):
				continue
			var indices: PackedInt32Array = _rows[row]
			for idx in indices:
				var b := _blades[idx]
				var bx: float = b["x"]
				if bx < r.position.x - 4.0 or bx > r.end.x + 4.0:
					continue
				var by: float = b["y"]
				if by < r.position.y or by > r.end.y + 8.0:
					continue
				if absf(vx) > 8.0:
					var impulse_gain := 0.062 if String(b["kind"]) != "grass" else 0.055
					b["vel"] = clampf(float(b["vel"]) + clampf(vx, -280.0, 280.0) * impulse_gain, -18.0, 18.0)
				else:
					var dir := -1.0 if bx < r.get_center().x else 1.0
					b["vel"] = clampf(float(b["vel"]) + dir * 22.0 * dt, -8.0, 8.0)
				_blades[idx] = b

		for vi in _vines.size():
			var v := _vines[vi]
			var vx_pos: float = v["x"]
			var vy_top: float = v["y"]
			var v_rect := Rect2(vx_pos - 6.0, vy_top, 12.0, float(v["len"]))
			if v_rect.intersects(r) and absf(vx) > 8.0:
				v["vel"] = clampf(float(v["vel"]) + clampf(vx, -260.0, 260.0) * 0.045, -15.0, 15.0)
				_vines[vi] = v

	var damp := exp(-7.6 * dt)
	for i in _blades.size():
		var b := _blades[i]
		var bx_f: float = b["x"]
		# 视口外的草叶冻结：不读也不算，留给玩家走到跟前再接管。
		if bx_f < win.position.x or bx_f > win.end.x:
			continue
		var b_kind: String = b["kind"]
		# 金属垫片(shim)不受微风自晃，仅被碰触时弹颤；线头与碎纸随风微摇
		var local_amp := 0.0 if b_kind == "shim" else (amp * 0.55 if b_kind == "wire" else amp)
		var target := sin(_time * spd + float(b["phase"])) * local_amp
		var bend := float(b["bend"])
		var vel := float(b["vel"])
		vel += (target - bend) * 145.0 * dt
		vel *= damp
		bend = clampf(bend + vel * dt, -2.4, 2.4)
		b["bend"] = bend
		b["vel"] = vel
		var step_q := roundi(bend)
		if step_q != int(b["last_step"]):
			b["last_step"] = step_q
			dirty = true
		_blades[i] = b

	for vi in _vines.size():
		var v := _vines[vi]
		var vx_f: float = v["x"]
		if vx_f < win.position.x or vx_f > win.end.x:
			continue
		var target := sin(_time * (spd * 0.8) + float(v["phase"])) * (amp * 1.1)
		var bend := float(v["bend"])
		var vel := float(v["vel"])
		vel += (target - bend) * 95.0 * dt
		vel *= exp(-5.2 * dt)
		bend = clampf(bend + vel * dt, -2.5, 2.5)
		v["bend"] = bend
		v["vel"] = vel
		var step_q := roundi(bend)
		if step_q != int(v["last_step"]):
			v["last_step"] = step_q
			dirty = true
		_vines[vi] = v

	if dirty:
		queue_redraw()


func _draw() -> void:
	var pal: Array = PALETTES[chapter]
	var c_dark: Color = pal[0]
	var c_mid: Color = pal[1]
	var c_lit: Color = pal[2]
	var c_tip: Color = pal[3]
	var w_dark: Color = PART_COLORS["wire_dark"]
	var w_mid: Color = PART_COLORS["wire_mid"]
	var w_lit: Color = PART_COLORS["wire_lit"]

	for strip in _moss_strips:
		var sx: float = strip["x"]
		var sy: float = strip["y"]
		var sw: float = strip["w"]
		if sx > _drawn_win.end.x or sx + sw < _drawn_win.position.x:
			continue
		var is_wb: bool = strip["wire_base"]
		var base_col := w_dark if is_wb else c_dark
		var edge_col := w_mid if is_wb else c_mid
		draw_rect(Rect2(sx, sy - 2.0, sw, 2.0), base_col)
		draw_rect(Rect2(sx, sy - 2.0, sw, 1.0), edge_col)
		if not is_wb:
			draw_rect(Rect2(sx + 2.0, sy, maxf(2.0, sw - 4.0), 2.0), base_col)
		if bool(strip["lip"]) and sw >= 12.0:
			draw_rect(Rect2(sx + 4.0, sy + 2.0, 2.0, 2.0), edge_col)

	for b in _blades:
		var rx: float = b["x"]
		if rx < _drawn_win.position.x or rx > _drawn_win.end.x:
			continue
		var ry: float = b["y"]
		var h_art: int = b["h"]
		var bend: float = b["bend"]
		var shade_idx: int = b["shade"]
		var kind: String = b["kind"]
		var has_tip: bool = b["tip"]

		if kind == "wire":
			for seg in h_art:
				var frac := float(seg) / maxf(1.0, float(h_art - 1))
				var shift := roundi((bend + (0.45 if shade_idx == 1 else -0.35)) * frac) * 2
				var col := w_dark if seg == 0 else (w_lit if seg == h_art - 1 else w_mid)
				draw_rect(Rect2(rx + float(shift), ry - float((seg + 1) * 2), 2.0, 2.0), col)
		elif kind == "scrap":
			var paper_c: Color = PART_COLORS["scrap_lit"] if chapter == 0 else (PART_COLORS["paper_ch2"] if chapter == 1 else PART_COLORS["paper_ch3"])
			var paper_d: Color = PART_COLORS["scrap_mid"] if chapter == 0 else c_mid
			draw_rect(Rect2(rx, ry - 2.0, 4.0, 2.0), paper_d)
			var lift := 1 if absf(bend) > 0.3 else 0
			var flip_shift := roundi(bend) * 2
			draw_rect(Rect2(rx + float(flip_shift) + 2.0, ry - float(4 + lift * 2), 2.0, 2.0), paper_c)
		elif kind == "shim":
			var col_b: Color = PART_COLORS["shim_rust"] if has_tip else PART_COLORS["shim_dark"]
			draw_rect(Rect2(rx, ry - 2.0, 4.0, 2.0), col_b)
			var tip_x := rx + (2.0 if bend >= 0.0 else 0.0)
			var tip_y := ry - (4.0 if absf(bend) > 0.25 else 2.0)
			draw_rect(Rect2(tip_x, tip_y, 2.0, 2.0), w_lit)
		else:
			var main_col: Color = c_mid if shade_idx < 2 else c_lit
			for seg in h_art:
				var frac := float(seg) / maxf(1.0, float(h_art - 1))
				var shift := roundi(bend * frac) * 2
				var px := rx + float(shift)
				var py := ry - float((seg + 1) * 2)
				var col := c_dark if seg == 0 else (c_tip if (seg == h_art - 1 and has_tip) else (c_lit if seg == h_art - 1 else main_col))
				draw_rect(Rect2(px, py, 2.0, 2.0), col)

	for v in _vines:
		var vx: float = v["x"]
		if vx < _drawn_win.position.x or vx > _drawn_win.end.x:
			continue
		var vy: float = v["y"]
		var vlen: int = v["len"]
		var is_w: bool = v["is_wire"]
		var segs := maxi(3, floori(float(vlen) / 2.0))
		var bend: float = v["bend"]
		var leaf_side: int = v["leaf_side"]
		for seg in segs:
			var frac := float(seg) / float(segs)
			var shift := roundi(bend * frac * 1.4) * 2
			var px := vx + float(shift)
			var py := vy + float(seg * 2)
			if is_w:
				var wc := w_dark if seg == segs - 1 else w_mid
				draw_rect(Rect2(px, py, 2.0, 2.0), wc)
				if seg == segs - 1:
					draw_rect(Rect2(px + float(leaf_side * 2), py, 2.0, 2.0), w_lit)
			else:
				var vc := c_dark if seg == segs - 1 else (c_lit if seg % 3 == 1 else c_mid)
				draw_rect(Rect2(px, py, 2.0, 2.0), vc)
				if seg > 1 and seg < segs - 1 and seg % 3 == 0:
					draw_rect(Rect2(px + float(leaf_side * 2), py, 2.0, 2.0), c_lit)
