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
@export_range(0.0, 96.0) var edge_bleed_px := 40.0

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
			var darkness := 1.0 - outward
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
			add_circle(circles, light.global_position, visual_r)
	for layer in torch_layers:
		for cell in Lights.torch_cells(layer):
			var pos := layer.to_global(layer.map_to_local(cell))
			var flicker := 1.0 + 0.024 * sin(clock * 5.8 + pos.x * 0.09 + pos.y * 0.04)
			add_circle(circles, pos, torch_radii * torch_visual_scale * flicker)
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

func add_circle(list: PackedVector4Array, center: Vector2, radii: Vector2) -> void:
	if list.size() < 32:
		list.append(Vector4(center.x, center.y, radii.x, radii.y))
