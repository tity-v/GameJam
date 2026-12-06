extends Node2D
## 章节调色、光束与浮尘。房间设置 atmosphere_off 可关闭。

const GRADE := preload("res://scenes/levels/atmosphere/grade.gdshader")
const RUIN_DRESSING := preload("res://scenes/levels/chapterlevels/ruin_dressing.gd")

static var _soft_dot_tex: ImageTexture
static var _soft_mote_tex: ImageTexture

const PRESETS := {
	# 第一章 · 旧楼白天：冷石板青暗部 + 晨窗暖米光束 + 柔和空气薄霭 + 光柱里的双层浮尘。
	1: {
		"shadow_tint": Color(0.88, 0.95, 1.04), "highlight_tint": Color(1.04, 1.01, 0.96),
		"saturation": 1.09, "contrast": 1.06,
		"light_color": Color(1.0, 0.90, 0.72), "light_origin": Vector2(0.14, -0.08),
		"light_strength": 0.24, "light_radius": 1.25,
		"ray_color": Color(1.0, 0.95, 0.84), "ray_strength": 0.13, "ray_angle": 0.52, "ray_density": 4.2,
		"glow_color": Color(1.0, 0.96, 0.88), "glow_threshold": 0.72, "glow_strength": 0.62, "glow_radius": 6.0,
		"mist_color": Color(0.68, 0.78, 0.83), "mist_strength": 0.08,
		"vignette": 0.24, "vignette_color": Color(0.13, 0.18, 0.22),
		"grain": 0.007, "paper": 0.05,
		"motes": {"color": Color(1.0, 0.95, 0.84, 0.52), "density": 24.0, "lifetime": 9.5,
			"velocity": Vector2(6, 15), "direction": Vector2(0.45, -1.0), "spread": 68.0,
			"gravity": Vector2(1.6, -1.4), "scale": Vector2(0.42, 0.72), "twinkle": false},
		"bokeh": {"color": Color(0.98, 0.94, 0.84, 0.20), "density": 12.0, "lifetime": 13.0,
			"velocity": Vector2(4, 10), "direction": Vector2(0.35, -0.8), "spread": 80.0,
			"scale": Vector2(0.55, 1.15)},
	},
	# 第二章 · 夜站：深靛蓝紫夜空 + 右上清冷月光束 + 星与传送门柔光 + 闪烁夜萤与轻薄夜霭。
	2: {
		"shadow_tint": Color(0.86, 0.89, 1.09), "highlight_tint": Color(1.0, 0.98, 1.06),
		"saturation": 1.08, "contrast": 1.07,
		"light_color": Color(0.60, 0.72, 1.0), "light_origin": Vector2(0.84, -0.14),
		"light_strength": 0.22, "light_radius": 1.18,
		"ray_color": Color(0.70, 0.80, 1.0), "ray_strength": 0.11, "ray_angle": -0.46, "ray_density": 4.8,
		"glow_color": Color(0.80, 0.88, 1.0), "glow_threshold": 0.52, "glow_strength": 0.88, "glow_radius": 5.5,
		"mist_color": Color(0.24, 0.25, 0.44), "mist_strength": 0.09,
		"vignette": 0.36, "vignette_color": Color(0.04, 0.03, 0.10),
		"grain": 0.007, "paper": 0.045,
		"motes": {"color": Color(0.80, 0.89, 1.0, 0.60), "density": 22.0, "lifetime": 11.0,
			"velocity": Vector2(3, 9), "direction": Vector2(0.2, 1.0), "spread": 130.0,
			"gravity": Vector2(0.0, 0.6), "scale": Vector2(0.42, 0.70), "twinkle": true},
		"bokeh": {"color": Color(0.68, 0.80, 1.0, 0.22), "density": 13.0, "lifetime": 14.0,
			"velocity": Vector2(3, 8), "direction": Vector2(-0.2, -0.6), "spread": 140.0,
			"scale": Vector2(0.50, 1.20)},
	},
	# 第三章 · 黑楼：光圈内绘制青色浮尘，未照亮区域保持纯黑。
	3: {
		"shadow_tint": Color(0.90, 1.01, 0.99), "highlight_tint": Color(1.09, 1.01, 0.87),
		"saturation": 1.06, "contrast": 1.05,
		"light_strength": 0.0,
		"ray_strength": 0.0,
		"glow_color": Color(1.0, 0.80, 0.54), "glow_threshold": 0.40, "glow_strength": 1.15, "glow_radius": 5.5,
		"mist_strength": 0.0,
		"vignette": 0.40, "vignette_color": Color(0.0, 0.0, 0.0),
		"grain": 0.006, "paper": 0.035,
		"motes": {"color": Color(0.74, 0.95, 0.88, 0.62), "density": 32.0, "lifetime": 10.0,
			"velocity": Vector2(3, 10), "direction": Vector2(0.0, -1.0), "spread": 160.0,
			"gravity": Vector2(0.0, -0.7), "scale": Vector2(0.45, 0.72), "twinkle": false, "z": 19},
		"bokeh": {"color": Color(0.96, 0.84, 0.60, 0.22), "density": 15.0, "lifetime": 12.0,
			"velocity": Vector2(2, 7), "direction": Vector2(0.0, -1.0), "spread": 140.0,
			"scale": Vector2(0.45, 0.95), "z": 19},
	},
	# 第四章 · 落日废墟：暖色夕照与蓝紫暗部，光束方向跟随太阳变化。
	4: {
		"shadow_tint": Color(0.84, 0.86, 1.08), "highlight_tint": Color(1.09, 0.99, 0.88),
		"saturation": 1.12, "contrast": 1.07,
		"light_color": Color(1.0, 0.68, 0.38), "light_origin": Vector2(0.78, 0.25),
		"light_strength": 0.24, "light_radius": 1.18, "follow_sun": true,
		"ray_color": Color(1.0, 0.78, 0.48), "ray_strength": 0.15, "ray_angle": -0.58, "ray_density": 4.4,
		"glow_color": Color(1.0, 0.80, 0.52), "glow_threshold": 0.62, "glow_strength": 0.76, "glow_radius": 6.0,
		"mist_color": Color(0.56, 0.40, 0.46), "mist_strength": 0.10,
		"vignette": 0.28, "vignette_color": Color(0.10, 0.06, 0.13),
		"grain": 0.007, "paper": 0.05,
		"motes": {"color": Color(1.0, 0.84, 0.52, 0.62), "density": 28.0, "lifetime": 9.5,
			"velocity": Vector2(15, 28), "direction": Vector2(1.0, -0.14), "spread": 24.0,
			"gravity": Vector2(0.0, 1.0), "scale": Vector2(0.45, 0.76), "twinkle": false},
		"bokeh": {"color": Color(1.0, 0.80, 0.48, 0.24), "density": 14.0, "lifetime": 12.0,
			"velocity": Vector2(12, 22), "direction": Vector2(1.0, -0.1), "spread": 32.0,
			"scale": Vector2(0.55, 1.25)},
	},
}

var chapter := 0
var preset: Dictionary = {}
var _grade: Node2D
var _rect: ColorRect
var _material: ShaderMaterial
var _sun_source: CanvasItem


static func chapter_of(path: String) -> int:
	var re := RegEx.create_from_string("chapter_0(\\d)")
	var m := re.search(path)
	return int(m.get_string(1)) if m != null else 0


static func soft_dot_texture() -> ImageTexture:
	if _soft_dot_tex != null:
		return _soft_dot_tex
	var sz := 16
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := (sz - 1) * 0.5
	for y in sz:
		for x in sz:
			var d := Vector2(x - half, y - half).length() / half
			var a := pow(clampf(1.0 - d, 0.0, 1.0), 2.2)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	_soft_dot_tex = ImageTexture.create_from_image(img)
	return _soft_dot_tex


static func soft_mote_texture() -> ImageTexture:
	if _soft_mote_tex != null:
		return _soft_mote_tex
	var sz := 8
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var half := (sz - 1) * 0.5
	for y in sz:
		for x in sz:
			var d := Vector2(x - half, y - half).length() / half
			var a := pow(clampf(1.0 - d, 0.0, 1.0), 1.35)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	_soft_mote_tex = ImageTexture.create_from_image(img)
	return _soft_mote_tex


func _ready() -> void:
	# 暂停去色会遍历房间重写材质；氛围层自己不参与，否则会把整屏（含角色）一起去色。
	add_to_group("pause_keep_color")
	# 暂停观察拖动镜头时保持全屏调色与天空视差同步跟随，避免拖出滤镜硬边；浮尘粒子单独保持可暂停。
	process_mode = Node.PROCESS_MODE_ALWAYS
	var room := get_parent()
	chapter = chapter_of(room.scene_file_path)
	if not PRESETS.has(chapter) or room.get_meta("atmosphere_off", false):
		set_process(false)
		return
	preset = PRESETS[chapter]
	if chapter == 4:
		RUIN_DRESSING.apply(room)
	_build_grade()
	_build_motes(room)
	if preset.get("follow_sun", false):
		_sun_source = _find_sky_source(room)
	_process(0.0)


func _find_sky_source(room: Node) -> CanvasItem:
	for path in ["Background", "SkyLayer/Background", "SkyLayer/Sunset"]:
		var node := room.get_node_or_null(path) as CanvasItem
		if node != null and node.material is ShaderMaterial and (node.material as ShaderMaterial).get_shader_parameter("stage") != null:
			return node
	var sky_layer := room.get_node_or_null("SkyLayer")
	if sky_layer != null:
		for child in sky_layer.get_children():
			var item := child as CanvasItem
			if item != null and item.material is ShaderMaterial and (item.material as ShaderMaterial).get_shader_parameter("stage") != null:
				return item
	return null


func _build_grade() -> void:
	_grade = Node2D.new()
	_grade.name = "Grade"
	_grade.z_as_relative = false
	_grade.z_index = RenderingServer.CANVAS_ITEM_Z_MAX
	add_child(_grade)
	_rect = ColorRect.new()
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_material = ShaderMaterial.new()
	_material.shader = GRADE
	for key in ["shadow_tint", "highlight_tint", "light_color", "ray_color", "glow_color", "mist_color", "vignette_color"]:
		if preset.has(key):
			var c: Color = preset[key]
			_material.set_shader_parameter(key, Vector3(c.r, c.g, c.b))
	for key in ["saturation", "contrast", "light_origin", "light_strength", "light_radius",
			"ray_strength", "ray_angle", "ray_density",
			"glow_threshold", "glow_strength", "glow_radius",
			"mist_strength", "vignette", "grain", "paper"]:
		if preset.has(key):
			_material.set_shader_parameter(key, preset[key])
	_rect.material = _material
	_grade.add_child(_rect)


func _build_motes(room: Node) -> void:
	var area := _room_rect(room)
	var screens := maxf(1.0, area.get_area() / (1280.0 * 704.0))
	var cfg: Dictionary = preset.get("motes", {})
	if not cfg.is_empty():
		var p := _make_emitter("Motes", area, screens, cfg, false)
		add_child(p)
	var bokeh_cfg: Dictionary = preset.get("bokeh", {})
	if not bokeh_cfg.is_empty():
		var b := _make_emitter("BokehMotes", area, screens, bokeh_cfg, true)
		add_child(b)


func _make_emitter(node_name: String, area: Rect2, screens: float, cfg: Dictionary, is_bokeh: bool) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.name = node_name
	p.process_mode = Node.PROCESS_MODE_PAUSABLE
	p.z_as_relative = false
	p.z_index = int(cfg.get("z", -1 if not is_bokeh else -2))
	p.position = area.get_center()
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = area.size * 0.5
	p.amount = int(clampf(cfg.density * screens, 6.0, 160.0))
	p.lifetime = cfg.lifetime
	p.preprocess = cfg.lifetime
	p.randomness = 0.65
	p.direction = cfg.direction
	p.spread = cfg.spread
	p.initial_velocity_min = cfg.velocity.x
	p.initial_velocity_max = cfg.velocity.y
	p.gravity = cfg.get("gravity", Vector2.ZERO)
	p.damping_min = 0.4
	p.damping_max = 1.6
	p.scale_amount_min = cfg.scale.x
	p.scale_amount_max = cfg.scale.y
	p.color = cfg.color
	if is_bokeh:
		p.texture = soft_dot_texture()
		var mat := CanvasItemMaterial.new()
		mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		p.material = mat
	else:
		p.texture = soft_mote_texture()
	var ramp := Gradient.new()
	if cfg.get("twinkle", false):
		ramp.offsets = PackedFloat32Array([0.0, 0.15, 0.3, 0.45, 0.62, 0.8, 1.0])
		ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.25),
			Color(1, 1, 1, 0.92), Color(1, 1, 1, 0.2), Color(1, 1, 1, 0.82), Color(1, 1, 1, 0)])
	else:
		ramp.offsets = PackedFloat32Array([0.0, 0.22, 0.76, 1.0])
		ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.86), Color(1, 1, 1, 0)])
	p.color_ramp = ramp
	return p


func _room_rect(room: Node) -> Rect2:
	var world := room.get_node_or_null("World") as TileMapLayer
	if world != null and world.tile_set != null:
		var used := world.get_used_rect()
		if used.size != Vector2i.ZERO:
			var ts := Vector2(world.tile_set.tile_size)
			var top_left := world.to_global(Vector2(used.position) * ts)
			return Rect2(top_left, Vector2(used.size) * ts)
	return Rect2(Vector2.ZERO, Vector2(1280, 704))


func _process(_delta: float) -> void:
	if _grade == null:
		return
	var vp := get_viewport()
	var size := vp.get_visible_rect().size
	var to_world := vp.get_canvas_transform().affine_inverse()
	_grade.global_transform = to_world
	_rect.position = Vector2(-64, -64)
	_rect.size = size + Vector2(128, 128)
	var cam_origin := to_world.origin
	var cam_shift := cam_origin / size
	_material.set_shader_parameter("parallax_shift", cam_shift)
	if _sun_source != null:
		var sky_mat := _sun_source.material as ShaderMaterial
		var stage_val: Variant = sky_mat.get_shader_parameter("stage")
		var stage: float = float(stage_val) if stage_val != null else 0.0
		var off_val: Variant = sky_mat.get_shader_parameter("sun_offset")
		var sun_off: Vector2 = off_val if off_val is Vector2 else Vector2.ZERO
		var in_canvas_layer := _sun_source.get_parent() is CanvasLayer
		sky_mat.set_shader_parameter("cam_origin", cam_origin)
		sky_mat.set_shader_parameter("world_space", 0.0 if in_canvas_layer else 1.0)
		var sun_shift := Vector2(floorf(cam_origin.x * 0.03 * 0.5) * 2.0, floorf(cam_origin.y * 0.02 * 0.5) * 2.0)
		var sun_view := Vector2(836.0 + stage * 46.0, 448.0 - stage * 275.0) + sun_off - sun_shift
		_material.set_shader_parameter("light_origin", sun_view / size)
	elif preset.has("light_origin"):
		var base_origin: Vector2 = preset["light_origin"]
		_material.set_shader_parameter("light_origin", base_origin - cam_shift * Vector2(0.12, 0.08))
