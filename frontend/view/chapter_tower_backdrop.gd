extends Control
## 章节选择背景：五面天空画进 1/4 分辨率的 SubViewport，再整屏放大成 4px 像素
## （与关卡天空 city_sky 的 4px 吸附一致），统一做色阶量化和漂浮尘粒。
## 转面时新一章天空沿转动方向像素擦入。

const CITY := preload("res://frontend/view/chapter_tower_city.gdshader")
const SKY := preload("res://frontend/view/chapter_tower_sky.gdshader")
const PIXEL := preload("res://frontend/view/chapter_tower_pixel.gdshader")
const WIPE := preload("res://frontend/view/chapter_tower_wipe.gdshader")
const PIXEL_SIZE := 4
const VIGNETTE_WEIGHT := [0.78, 0.38, 0.0, 0.33, 0.44]
const SKIES := [
	preload("res://scenes/levels/old_building/city_sky.gdshader"),
	SKY,
	SKY,
	SKY,
	preload("res://scenes/levels/epilogue/truman_sky.gdshader"),
]
## 每面的尘粒：数量、颜色、方向（+1 下落 / -1 上浮）
const MOTE_AMOUNT := [0.55, 0.0, 0.0, 0.5, 0.75]
const MOTE_COLOR := [Color("#e4eef4"), Color("#b9c4ff"), Color("#c8f0b0"), Color("#ffd9b0"), Color("#f2f6ff")]
const MOTE_FALL := [1.0, -0.4, 1.0, -0.6, 1.0]

var _frame: SubViewportContainer
var _viewport: SubViewport
var _post: ShaderMaterial
var _layers: Array[CanvasGroup] = []
var _wipes: Array[ShaderMaterial] = []
var _skies: Array[ShaderMaterial] = []
var _cities: Array[ShaderMaterial] = []
var _vignette: TextureRect
var _top := -1
var _orbit := 0.0
var _pointer := Vector2.ZERO
var _sky_pointer := Vector2.ZERO
var _city_pointer := Vector2.ZERO
var _orbit_shift := 0.0
var _drift := 0.0
var _fall := 1.0


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_frame = SubViewportContainer.new()
	_frame.stretch = true
	_frame.stretch_shrink = PIXEL_SIZE
	_frame.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_frame.mouse_filter = MOUSE_FILTER_IGNORE
	_post = ShaderMaterial.new()
	_post.shader = PIXEL
	_frame.material = _post
	add_child(_frame)
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_viewport = SubViewport.new()
	_viewport.disable_3d = true
	_viewport.transparent_bg = false
	_viewport.size_2d_override_stretch = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_frame.add_child(_viewport)
	for chapter in SKIES.size():
		var layer := CanvasGroup.new()
		layer.fit_margin = 0.0
		layer.clear_margin = 0.0
		var wipe := ShaderMaterial.new()
		wipe.shader = WIPE
		layer.material = wipe
		_wipes.append(wipe)
		_viewport.add_child(layer)
		_layers.append(layer)
		var sky := ShaderMaterial.new()
		sky.shader = SKIES[chapter]
		if sky.shader == SKY:
			sky.set_shader_parameter("chapter", chapter)
		_skies.append(sky)
		_add_rect(layer, sky)
		var city: ShaderMaterial
		if chapter == 0 or chapter == 3:
			city = ShaderMaterial.new()
			city.shader = CITY
			city.set_shader_parameter("dusk", chapter == 3)
			_add_rect(layer, city)
		_cities.append(city)
	_make_vignette()
	resized.connect(_fit)
	_fit()
	show_time(0, 0, 1.0, 0.0)


func _process(delta: float) -> void:
	var sky_weight := 1.0 - exp(-delta * 3.4)
	_orbit_shift = lerpf(_orbit_shift, _orbit * 23.0, sky_weight)
	_sky_pointer = _sky_pointer.lerp(_pointer * Vector2(21.0, 12.0), sky_weight)
	_city_pointer = _city_pointer.lerp(_pointer * Vector2(10.0, 5.0), 1.0 - exp(-delta * 2.2))
	var orbit_offset := Vector2(_orbit_shift, 0.0)
	var step := (_sky_pointer + orbit_offset).snapped(Vector2(PIXEL_SIZE, PIXEL_SIZE))
	var shift_uv := step / Vector2(1280.0, 704.0)
	for index in range(1, 4):
		if _layers[index].visible:
			_skies[index].set_shader_parameter("view_shift", shift_uv)
	if _layers[4].visible:
		_skies[4].set_shader_parameter("cam_origin", step * 4.0)
	for index in [0, 3]:
		if _layers[index].visible:
			_cities[index].set_shader_parameter("parallax", (_city_pointer + orbit_offset) * 1.05)
	_post.set_shader_parameter("mote_shift", step / PIXEL_SIZE)
	_drift += delta * _fall
	_post.set_shader_parameter("mote_drift", _drift)


func _add_rect(layer: CanvasGroup, material: ShaderMaterial) -> void:
	var rect := ColorRect.new()
	rect.material = material
	rect.mouse_filter = MOUSE_FILTER_IGNORE
	layer.add_child(rect)


func _make_vignette() -> void:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.25, 0.69, 1.0])
	gradient.colors = PackedColorArray([Color.TRANSPARENT, Color(0.025, 0.03, 0.055, 0.14), Color(0.02, 0.022, 0.04, 0.55)])
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.48)
	texture.fill_to = Vector2(1.0, 1.0)
	_vignette = TextureRect.new()
	_vignette.texture = texture
	_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette.mouse_filter = MOUSE_FILTER_IGNORE
	_viewport.add_child(_vignette)


## 子节点仍按 1280×704 的画布坐标排版（关卡天空着色器依赖这个尺度），
## 由 size_2d_override 缩进 1/4 分辨率的视口里。
func _fit() -> void:
	_viewport.size_2d_override = Vector2i(size)
	for layer in _layers:
		for child: Control in layer.get_children():
			child.size = size
	_vignette.size = size


func show_time(from: int, to: int, blend: float, orbit: float) -> void:
	for index in _layers.size():
		_layers[index].visible = index == from or index == to
	# 上一章垫底，下一章沿转动方向像素擦入。
	_wipes[from].set_shader_parameter("reveal", 1.0)
	_wipes[to].set_shader_parameter("reveal", 1.0 if from == to else blend)
	_wipes[to].set_shader_parameter("direction", 1.0 if to >= from else -1.0)
	if _top != to:
		_top = to
		_layers[to].move_to_front()
		_vignette.move_to_front()
	_vignette.modulate.a = lerpf(VIGNETTE_WEIGHT[from], VIGNETTE_WEIGHT[to], blend)
	var sunset := 1.0 if from == 3 and to == 3 else (blend if to == 3 else 1.0 - blend)
	_skies[3].set_shader_parameter("dawn", sunset)
	var finale := 1.0 if from == 4 and to == 4 else (blend if to == 4 else 1.0 - blend)
	_skies[4].set_shader_parameter("truman_t", lerpf(0.48, 1.0, finale))
	_post.set_shader_parameter("mote_amount", lerpf(MOTE_AMOUNT[from], MOTE_AMOUNT[to], blend))
	_post.set_shader_parameter("mote_color", (MOTE_COLOR[from] as Color).lerp(MOTE_COLOR[to], blend))
	_fall = lerpf(MOTE_FALL[from], MOTE_FALL[to], blend)
	_orbit = orbit


func follow_mouse(pointer: Vector2) -> void:
	_pointer = pointer
