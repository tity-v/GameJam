@tool
extends TileMapLayer
## 只读取本帧角色与机关的位置，遮罩没有碰撞。
## 视觉光圈倍率仅影响黑幕显示范围，不改变 light_sources.gd 的机关供能判定半径。
## 对于局部黑暗区（如 4-2 洞窟），保留原黑暗范围完整不缩水，并向外扩张一层手绘笔触暗雾，
## 让黑暗自然「侵略」出洞口与墙缘，不再有生硬直角切边。
const Lights = preload("res://graybox/glue/light_sources.gd")
@export var personal_radii := Lights.Data.PERSONAL_RADII
## 旧场景保留此字段，虚影现在从录像播放自身的灯光。
@export var echo_radii := Lights.Data.PERSONAL_RADII
@export var torch_radii := Lights.Data.TORCH_RADII
## 光由内向外衰减的曲线。1.0 = 线性（原行为），越大外圈越早暗、中心越保。
@export var falloff := 1.0
## 略微收紧火把、存档旗、火盆的视觉光圈范围，增强第三章幽暗压迫感与边缘层次。
@export_range(0.4, 1.2) var checkpoint_visual_scale := 0.72
@export_range(0.4, 1.2) var torch_visual_scale := 0.78
@export_range(0.4, 1.2) var brazier_visual_scale := 0.80
## 局部黑暗向外侵略蔓延的手绘笔触宽度（像素）。
@export_range(0.0, 96.0) var edge_bleed_px := 48.0
## 光感应器等装饰微光在黑幕中能透出的亮度上限。
@export_range(0.0, 1.0) var faint_reveal_cap := 0.34

var torch_layers: Array[TileMapLayer] = []
var clock := 0.0
var flags: Array[Node] = []
var _edge_texture: ImageTexture
var _bleed_canvas: ColorRect

func _ready() -> void:
	# 编辑关卡时不让黑暗遮罩挡住地形；运行时恢复正常显示。
	self_modulate.a = 0.0 if Engine.is_editor_hint() else 1.0
	if Engine.is_editor_hint():
		return
	if material is ShaderMaterial:
		var mat := material as ShaderMaterial
		mat.set_shader_parameter("falloff", falloff)
		mat.set_shader_parameter("faint_reveal_cap", faint_reveal_cap)
	torch_layers = Lights.torch_layers(get_parent())
	flags = get_parent().find_children("*", "Area2D", true, false).filter(func(n): return n.has_method("set_lit"))
	_setup_edge_mask()
	refresh()

func _setup_edge_mask() -> void:
	if not (material is ShaderMaterial) or edge_bleed_px <= 1.0:
		return
	var mat := material as ShaderMaterial
	var used := get_used_rect()
	if used.size.x <= 0 or used.size.y <= 0 or tile_set == null:
		mat.set_shader_parameter("has_edge_mask", false)
		return
	var cells := get_used_cells()
	if cells.is_empty():
		mat.set_shader_parameter("has_edge_mask", false)
		return

	# 以 World 层的有效范围判断哪些边缘在房间内部（暴露于明亮处），全屏黑房不启用外扩。
	var room_rect := Rect2i(used)
	var world := get_parent().get_node_or_null("World") as TileMapLayer
	if world != null:
		var wr := world.get_used_rect()
		if wr.size.x > 0 and wr.size.y > 0:
			room_rect = wr

	var filled := {}
	for c in cells:
		filled[c] = true

	var exposed := false
	for c in cells:
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var nb: Vector2i = c + d
			if room_rect.has_point(nb) and not filled.has(nb):
				exposed = true
				break
		if exposed:
			break

	if not exposed:
		mat.set_shader_parameter("has_edge_mask", false)
		return

	# 向外扩展绘制画布（PAD_TILES 格），原黑暗区域 100% 保持纯黑不缩水，黑暗笔触从原边界向外侵略蔓延。
	var tile_px := float(tile_set.tile_size.x)
	var pad_tiles := maxi(2, int(ceil(edge_bleed_px / tile_px)) + 1)
	var expanded := used.grow(pad_tiles)

	const SUB := 4
	var gw := expanded.size.x * SUB
	var gh := expanded.size.y * SUB
	var step_px := tile_px / float(SUB)
	var total := gw * gh
	var dist := PackedFloat32Array()
	dist.resize(total)
	const INF_D := 1e6

	# 距离场：原黑暗格内部（以及贴着房间外墙延伸出去的区域）距离为 0；室外明亮区按向外欧氏距离递增。
	for y in gh:
		@warning_ignore("integer_division")
		var cy := expanded.position.y + y / SUB
		for x in gw:
			@warning_ignore("integer_division")
			var cx := expanded.position.x + x / SUB
			var idx := y * gw + x
			dist[idx] = 0.0 if filled.has(Vector2i(cx, cy)) else INF_D

	const DIAG := 1.41421356
	for y in gh:
		for x in gw:
			var idx := y * gw + x
			var d := dist[idx]
			if d <= 0.0:
				continue
			if x > 0:
				d = minf(d, dist[idx - 1] + 1.0)
			if y > 0:
				d = minf(d, dist[idx - gw] + 1.0)
				if x > 0:
					d = minf(d, dist[idx - gw - 1] + DIAG)
				if x < gw - 1:
					d = minf(d, dist[idx - gw + 1] + DIAG)
			dist[idx] = d

	for y in range(gh - 1, -1, -1):
		for x in range(gw - 1, -1, -1):
			var idx := y * gw + x
			var d := dist[idx]
			if d <= 0.0:
				continue
			if x < gw - 1:
				d = minf(d, dist[idx + 1] + 1.0)
			if y < gh - 1:
				d = minf(d, dist[idx + gw] + 1.0)
				if x > 0:
					d = minf(d, dist[idx + gw - 1] + DIAG)
				if x < gw - 1:
					d = minf(d, dist[idx + gw + 1] + DIAG)
			dist[idx] = d

	# 纹理存储「黑暗强度」：原区域内为 1.0（全黑），向外在 edge_bleed_px 内平滑衰减至 0.0（透明）。
	var img := Image.create(gw, gh, false, Image.FORMAT_R8)
	var inv_bleed := step_px / maxf(edge_bleed_px, 1.0)
	for y in gh:
		for x in gw:
			var outward := clampf(dist[y * gw + x] * inv_bleed, 0.0, 1.0)
			# 用柔和 S 曲线衔接内外缘，避免矩形格边界出现生硬的台阶线。
			var smooth_out := outward * outward * (3.0 - 2.0 * outward)
			var darkness := 1.0 - smooth_out
			img.set_pixel(x, y, Color(darkness, darkness, darkness, 1.0))

	_edge_texture = ImageTexture.create_from_image(img)
	var origin_local := Vector2(expanded.position) * Vector2(tile_set.tile_size)
	var size_world := Vector2(expanded.size) * Vector2(tile_set.tile_size)
	var origin_world := to_global(origin_local)
	mat.set_shader_parameter("edge_mask", _edge_texture)
	mat.set_shader_parameter("mask_rect", Vector4(origin_world.x, origin_world.y, size_world.x, size_world.y))
	mat.set_shader_parameter("has_edge_mask", true)

	# 用外扩后的单张 ColorRect 承接同一份 ShaderMaterial，隐藏原 TileMapLayer 自身格面（保留瓦片数据与 visible 层级）。
	self_modulate.a = 0.0
	_bleed_canvas = ColorRect.new()
	_bleed_canvas.name = "_BleedCanvas"
	_bleed_canvas.position = origin_local
	_bleed_canvas.size = size_world
	_bleed_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bleed_canvas.material = mat
	add_child(_bleed_canvas)

func _process(dt: float) -> void:
	if Engine.is_editor_hint():
		return
	clock += dt
	refresh()

func refresh() -> void:
	var circles := PackedVector4Array()
	for player in get_tree().get_nodes_in_group("player"):
		var weight := 1.0
		if "is_dead" in player and player.is_dead:
			weight = maxf(0.01, 1.0 - player._death_time / player.death_duration)
		add_circle(circles, player.global_position + Vector2(16, 22), personal_radii * weight)
	# TileMap 的场景格子可能晚于遮罩 _ready 实例化，逐帧读取当前存档旗（略微收紧光圈）。
	for flag in get_tree().get_nodes_in_group("light_checkpoint"):
		var f_breath := 1.0 + 0.02 * sin(clock * 3.1 + flag.global_position.x * 0.05)
		add_circle(circles, flag.global_position, personal_radii * checkpoint_visual_scale * f_breath)
	for light in get_tree().get_nodes_in_group("torch_light"):
		var radii: Variant = light.get("radii")
		if radii is Vector2 and radii.x > 0.0:
			var visual_r: Vector2 = radii
			# 火盆（有 flame 属性）略微收紧视觉范围并加轻微火光呼吸抖动；手电/虚影保持原手感。
			if "flame" in light:
				var flicker := 1.0 + 0.028 * sin(clock * 6.4 + light.global_position.x * 0.07)
				visual_r = radii * brazier_visual_scale * flicker
			var lpos: Vector2 = light.visual_light_position() if light.has_method("visual_light_position") else light.global_position
			add_circle(circles, lpos, visual_r)
	for layer in torch_layers:
		for cell in Lights.torch_cells(layer):
			var pos := layer.to_global(layer.map_to_local(cell))
			var flicker := 1.0 + 0.024 * sin(clock * 5.8 + pos.x * 0.09 + pos.y * 0.04)
			add_circle(circles, pos, torch_radii * torch_visual_scale * flicker)
	var beam_starts := PackedVector4Array()
	var beam_ends := PackedVector4Array()
	var blackout_rect := _blackout_world_rect()
	var beam_candidates: Array[Dictionary] = []
	for sb in get_tree().get_nodes_in_group("sunbeam"):
		if not is_instance_valid(sb) or not (sb is Node2D):
			continue
		var sb_node := sb as Node2D
		var badges_v: Variant = sb.get_meta(&"link_badges", [])
		if (badges_v is Array) and not (badges_v as Array).is_empty():
			var win_v: Variant = sb.get("window_size")
			var win_h: float = (win_v as Vector2).y if win_v is Vector2 else 30.0
			# 为窗户头部小木牌保留紧凑透光区，避免被黑幕与窄光束遮挡而无法读取联动符文。
			add_circle(circles, sb_node.global_position + Vector2(0.0, -floorf(win_h * 0.5) - 9.0), Vector2(10.0, 20.0))
		if not bool(sb.get("opened")):
			continue
		var frac: float = float(sb.get("hit_fraction"))
		if frac <= 0.01:
			continue
		var offset_v: Variant = sb.get("target_offset")
		if not (offset_v is Vector2):
			continue
		var p0: Vector2 = sb_node.global_position
		var p1: Vector2 = sb_node.to_global((offset_v as Vector2) * frac)
		var vis_len: float = p0.distance_to(p1)
		if vis_len < 2.0:
			continue
		var beam_rect := Rect2(p0, Vector2.ZERO).expand(p1).grow(maxf(24.0, float(sb.get("beam_width"))))
		beam_candidates.append({
			"sb": sb_node,
			"p0": p0,
			"p1": p1,
			"vis_len": vis_len,
			"frac": frac,
			"priority": blackout_rect.intersects(beam_rect),
		})
	for pass_priority in [true, false]:
		for item in beam_candidates:
			if bool(item["priority"]) != pass_priority:
				continue
			if beam_starts.size() >= 8:
				break
			var sb_node: Node2D = item["sb"]
			var p0: Vector2 = item["p0"]
			var p1: Vector2 = item["p1"]
			var vis_len: float = float(item["vis_len"])
			var frac: float = float(item["frac"])
			var w: float = maxf(12.0, float(sb_node.get("beam_width")))
			var is_blocked: bool = bool(sb_node.get("blocked"))
			var dir_n: Vector2 = (p1 - p0) / vis_len
			var perp_n: Vector2 = Vector2(-dir_n.y, dir_n.x)
			var win_v2: Variant = sb_node.get("window_size")
			var win_sz: Vector2 = (win_v2 as Vector2) if (win_v2 is Vector2) else Vector2(w, w)
			var win_inner_w: float = maxf(6.0, floorf(win_sz.x) - 4.0)
			var win_inner_h: float = maxf(6.0, floorf(win_sz.y) - 4.0)
			var proj_half: float = 0.5 * (absf(perp_n.x) * win_inner_w + absf(perp_n.y) * win_inner_h)
			var beam_half0: float = clampf(proj_half, w * 0.38, maxf(w * 0.62, maxf(win_inner_w, win_inner_h) * 0.52))
			var step_clk: float = floorf(clock * 12.0) / 12.0
			var breath: float = 1.0 + 0.015 * sin(step_clk * 2.1 + p0.x * 0.03)
			var r_in0: float = beam_half0 * 0.96 * breath
			var r_in1: float = lerpf(beam_half0 * 0.96, beam_half0 * 1.18, frac) * breath
			var feather: float = clampf(beam_half0 * 1.45, 18.0, 26.0)
			var r_out0: float = r_in0 + feather
			var r_out1: float = r_in1 + feather * (0.82 if is_blocked else 1.04)
			# 被实体/角色遮挡时，将黑幕胶囊终点微幅回缩，避免圆头穿透遮挡物照亮其背后。
			if is_blocked:
				p1 -= dir_n * minf(vis_len * 0.45, r_in1 * 0.35)
			beam_starts.append(Vector4(p0.x, p0.y, r_in0, r_out0))
			beam_ends.append(Vector4(p1.x, p1.y, r_in1, r_out1))
	# 先登记普通照明，再用剩余槽位写入感应器的表现微光。
	material.set_shader_parameter("primary_count", circles.size())
	for fixture in get_tree().get_nodes_in_group("decorative_light"):
		var glow: Vector4 = fixture.visual_glow()
		if glow.w > 0.0:
			add_circle(circles, Vector2(glow.x, glow.y), Vector2(glow.z, glow.w))
	material.set_shader_parameter("count", circles.size())
	circles.resize(32)
	material.set_shader_parameter("sources", circles)
	material.set_shader_parameter("drift", clock)
	material.set_shader_parameter("falloff", falloff)
	material.set_shader_parameter("faint_reveal_cap", faint_reveal_cap)
	material.set_shader_parameter("beam_count", beam_starts.size())
	beam_starts.resize(8)
	beam_ends.resize(8)
	material.set_shader_parameter("beam_starts", beam_starts)
	material.set_shader_parameter("beam_ends", beam_ends)

func _blackout_world_rect() -> Rect2:
	if is_instance_valid(_bleed_canvas):
		return Rect2(_bleed_canvas.global_position, _bleed_canvas.size).grow(128.0)
	var used := get_used_rect()
	if used.size.x > 0 and used.size.y > 0 and tile_set != null:
		var ts := Vector2(tile_set.tile_size)
		return Rect2(to_global(Vector2(used.position) * ts), Vector2(used.size) * ts).grow(128.0)
	return Rect2(Vector2(-10000, -10000), Vector2(20000, 20000))

func add_circle(list: PackedVector4Array, center: Vector2, radii: Vector2) -> void:
	if list.size() < 32:
		list.append(Vector4(center.x, center.y, radii.x, radii.y))
