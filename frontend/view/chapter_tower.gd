extends Control

signal requested(command: String, value: Variant)
signal ambience_blend_changed(from: int, to: int, blend: float)

const DOOR_READY := preload("res://frontend/assets/floor_door_ready.png")
const DOOR_DONE := preload("res://frontend/assets/floor_door_done.png")
const NUMBER_FONT := preload("res://frontend/assets/fusion-pixel-12px-monospaced-latin.otf")
const FACES := [Vector3.BACK, Vector3.RIGHT, Vector3.FORWARD, Vector3.LEFT, Vector3.BACK]
const LIGHTS := [Color("#fff1d8"), Color("#9a9fe7"), Color("#80b9a6"), Color("#ffb78d"), Color("#f5f6ff")]
const AMBIENT := [Color("#b9cedc"), Color("#a8a5df"), Color("#85aeaa"), Color("#c0a9c6"), Color("#bddaf2")]
const LIGHT_ENERGY := [0.83, 0.65, 0.46, 0.95, 0.83]
const AMBIENT_ENERGY := [0.65, 0.60, 0.48, 0.57, 0.74]
const ACCENT := [Color("#b8dce4"), Color("#c1bcfa"), Color("#a7d1bf"), Color("#ffcbad"), Color("#c7dce9")]
const DOOR_HEIGHT := 0.236
const DOOR_WIDTH := 0.132

# 精修模型内每排门沿对应立面的局部横坐标，以及平台、墙面深度。
const DOOR_SPANS := [Vector2(-0.86, 0.86), Vector2(-0.30, 0.77), Vector2(-0.835, 0.835), Vector2(-0.805, 0.265), Vector2(0.94, 0.94)]
const LANDING_HEIGHT := [2.8, 3.12, 3.12, 3.12, 5.272]
const WALL_DEPTH := [1.21, 1.206, 0.919, 1.207, 1.218]
const ORIGINAL_CAMERA_SIZE := 4.32
const CAMERA_SIZE := ORIGINAL_CAMERA_SIZE * 0.5
const CHAPTER_HEIGHT := 3.11
const ENDING_HEIGHT := 5.43
const EDGE_WIDTH := 0.22
## 楼体后处理的像素格（屏幕像素）；摄像机微移按整格吸附，避免像素爬动
const MODEL_PIXEL := 2.0
const TURN_ZOOM := 0.07
const INK := Color("#0b1017")

@onready var _frame: SubViewportContainer = $ModelFrame
@onready var _viewport: SubViewport = $ModelFrame/World
@onready var _pivot: Node3D = $ModelFrame/World/TowerPivot
@onready var _camera: Camera3D = $ModelFrame/World/Camera
@onready var _light: DirectionalLight3D = $ModelFrame/World/Camera/Key
@onready var _gallery_light: OmniLight3D = $ModelFrame/World/GalleryLight
@onready var _post: ShaderMaterial = $ModelFrame/World/Camera/ScreenPost.material_override
@onready var _backdrop: Control = $Backdrop
@onready var _notice: Label = $Notice
@onready var _marks: Control = $Marks

var _zoom := 1.0
var _hover := -1
var _cursor := Rect2()
var _cursor_ready := false
var _pinch := 0.0

var _floors: Array[Dictionary] = []
var _doors: Array[Button] = []
var _numbers: Array[Label] = []
var _door_meshes: Array[Array] = []
var _floor := 0
var _orbit := 0.0
var _turn: Tween
var _reduced_motion := false
var _environment: Environment
var _mouse_shift := Vector2.ZERO
var _elapsed := 0.0


func _ready() -> void:
	_environment = Environment.new()
	_environment.background_mode = Environment.BG_CLEAR_COLOR
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_camera.environment = _environment
	resized.connect(_position_doors)
	_viewport.size_changed.connect(_position_doors)
	_marks.draw.connect(_draw_marks)
	_post.set_shader_parameter("pixel_size", MODEL_PIXEL)


func present(model: Dictionary) -> void:
	_floors.assign(model.directory)
	_reduced_motion = model.reduced_motion
	set_notice(model.notice)
	for chapter in mini(FACES.size(), _floors.size()):
		var meshes: Array[MeshInstance3D] = []
		var data := _floors[chapter]
		for slot in data.rooms.size():
			meshes.append(_make_door(chapter, slot, data.rooms[slot]))
		_door_meshes.append(meshes)
	if _door_meshes.is_empty():
		return
	_floor = clampi(model.selected_floor, 0, _door_meshes.size() - 1)
	_orbit = _angle(_floor)
	_apply_frame(_floor, _floor, _orbit, 1.0)
	_show_doors()


func set_notice(message: String) -> void:
	_notice.text = message


func _ending_door() -> ImageTexture:
	# 取自游戏终局黑门的冷蓝石门套与深黑门芯。
	var image := Image.create_empty(48, 76, false, Image.FORMAT_RGBA8)
	image.fill(Color("#233b4d"))
	image.fill_rect(Rect2i(2, 2, 44, 72), Color("#7495aa"))
	image.fill_rect(Rect2i(2, 2, 44, 2), Color("#b8d7e6"))
	image.fill_rect(Rect2i(5, 6, 35, 67), Color("#0f131a"))
	image.fill_rect(Rect2i(5, 6, 3, 67), Color("#07090d"))
	image.fill_rect(Rect2i(5, 6, 35, 3), Color("#07090d"))
	return ImageTexture.create_from_image(image)


func _make_door(chapter: int, slot: int, data: Dictionary) -> MeshInstance3D:
	var out: Vector3 = FACES[chapter]
	var across := Vector3.UP.cross(out)
	var span: Vector2 = DOOR_SPANS[chapter]
	var offset := lerpf(span.x, span.y, float(slot) / 4.0)
	var leaf := MeshInstance3D.new()
	leaf.name = "Chapter%dRoom%d" % [chapter + 1, slot + 1]
	var quad := QuadMesh.new()
	var finale: bool = data.get("finale", false)
	quad.size = Vector2(0.187, 0.327) if finale else Vector2(DOOR_WIDTH, DOOR_HEIGHT)
	leaf.mesh = quad
	leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint := StandardMaterial3D.new()
	paint.albedo_texture = _ending_door() if finale else (DOOR_DONE if data.done else DOOR_READY)
	paint.albedo_color = ACCENT[chapter].darkened(0.30) if data.disabled else ACCENT[chapter].lerp(Color.WHITE, 0.30)
	paint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	paint.alpha_scissor_threshold = 0.16
	leaf.material_override = paint
	leaf.transform = Transform3D(Basis(across, Vector3.UP, out),
		out * WALL_DEPTH[chapter] + across * offset + Vector3.UP * (LANDING_HEIGHT[chapter] + quad.size.y * 0.5))
	_pivot.get_node("Doors").add_child(leaf)
	return leaf


func _angle(chapter: int) -> float:
	return chapter * PI * 0.5


func _apply_frame(from: int, to: int, angle: float, blend: float) -> void:
	_orbit = angle
	_pivot.rotation.y = -angle
	var elevation := lerpf(ENDING_HEIGHT if from == 4 else CHAPTER_HEIGHT, ENDING_HEIGHT if to == 4 else CHAPTER_HEIGHT, blend)
	var finale := lerpf(0.68 if from == 4 else 0.0, 0.68 if to == 4 else 0.0, blend)
	_camera.position = Vector3(finale, elevation, 8.0)
	_camera.size = CAMERA_SIZE * _zoom
	_light.light_color = LIGHTS[from].lerp(LIGHTS[to], blend)
	_light.light_energy = lerpf(LIGHT_ENERGY[from], LIGHT_ENERGY[to], blend)
	_environment.ambient_light_color = AMBIENT[from].lerp(AMBIENT[to], blend)
	_environment.ambient_light_energy = lerpf(AMBIENT_ENERGY[from], AMBIENT_ENERGY[to], blend)
	var focus_height := lerpf(LANDING_HEIGHT[from], LANDING_HEIGHT[to], blend) + DOOR_HEIGHT * 0.54
	_gallery_light.position = Vector3(finale, focus_height + 0.28, 2.04)
	_gallery_light.light_color = ACCENT[from].lerp(ACCENT[to], blend)
	_post.set_shader_parameter("focus_height", focus_height)
	_backdrop.show_time(from, to, blend, angle)
	ambience_blend_changed.emit(from, to, blend)


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_pinch = maxf(_pinch - delta * 6.0, 0.0)
		_marks.queue_redraw()
	if _reduced_motion or not is_visible_in_tree() or _door_meshes.is_empty():
		return
	_elapsed += delta
	var pointer := (get_local_mouse_position() / size * 2.0 - Vector2.ONE).clamp(-Vector2.ONE, Vector2.ONE)
	var idle := Vector2(sin(_elapsed * 0.38) * 0.08, cos(_elapsed * 0.3) * 0.06)
	_mouse_shift = _mouse_shift.lerp(pointer + idle, 1.0 - exp(-delta * 4.7))
	# 仅平移正交取景，停稳后仍正对门墙；偏移按整像素格吸附。
	var unit := _camera.size / maxf(float(_viewport.size.y), 1.0) * MODEL_PIXEL
	_camera.h_offset = snappedf(-_mouse_shift.x * _camera.size * 0.018, unit)
	_camera.v_offset = snappedf(_mouse_shift.y * _camera.size * 0.012, unit)
	_backdrop.follow_mouse(_mouse_shift)
	_position_doors()


func _can_show(chapter: int) -> bool:
	return chapter >= 0 and chapter < _door_meshes.size() and not _floors[chapter].locked


func _controls_ready() -> bool:
	return (is_visible_in_tree() and _turn == null and not _door_meshes.is_empty()
		and not get_tree().has_group(&"scene_transition"))


func turn_to_chapter(to: int) -> void:
	if not _controls_ready() or absi(to - _floor) != 1 or not _can_show(to):
		return
	var from := _floor
	requested.emit("tower_face", to)
	var start := _orbit
	var finish := _angle(to)
	for control in _doors:
		control.hide()
	for number in _numbers:
		number.hide()
	_hover = -1
	_cursor_ready = false
	_marks.queue_redraw()
	_turn = create_tween().set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_IN_OUT)
	_turn.tween_method(func(t: float):
		# 转面时镜头微微拉远再推回，楼体更有体量
		_zoom = 1.0 if _reduced_motion else 1.0 + TURN_ZOOM * sin(PI * t)
		_apply_frame(from, to, lerpf(start, finish, t), t)
	, 0.0, 1.0, 0.23 if _reduced_motion else 0.70)
	_turn.tween_callback(func():
		_turn = null
		_zoom = 1.0
		_floor = to
		_show_doors())


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and is_visible_in_tree():
		var mouse := make_input_local(event) as InputEventMouseMotion
		var direction := _edge_direction(mouse.position.x)
		var can_turn := _controls_ready() and direction != 0 and _can_show(_floor + direction)
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if can_turn else Control.CURSOR_ARROW
	if not _controls_ready():
		return
	if event.is_action_pressed(&"ui_left"):
		turn_to_chapter(_floor - 1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed(&"ui_right"):
		turn_to_chapter(_floor + 1)
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if (not _controls_ready() or not event is InputEventMouseButton
			or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT):
		return
	var mouse := make_input_local(event) as InputEventMouseButton
	var direction := _edge_direction(mouse.position.x)
	if direction == 0:
		return
	turn_to_chapter(_floor + direction)
	get_viewport().set_input_as_handled()

func _edge_direction(x: float) -> int:
	if x < size.x * EDGE_WIDTH:
		return -1
	if x > size.x * (1.0 - EDGE_WIDTH):
		return 1
	return 0


func _show_doors() -> void:
	for old in _doors:
		old.hide()
		old.queue_free()
	_doors.clear()
	for number in _numbers:
		number.hide()
		number.queue_free()
	_numbers.clear()
	var first: Button
	_hover = -1
	_cursor_ready = false
	for room: Dictionary in _floors[_floor].rooms:
		var button := Button.new()
		button.name = "Room%d" % room.number
		button.disabled = room.disabled
		button.focus_mode = Control.FOCUS_NONE if room.disabled else Control.FOCUS_ALL
		button.mouse_default_cursor_shape = Control.CURSOR_FORBIDDEN if room.disabled else Control.CURSOR_POINTING_HAND
		for state in ["normal", "disabled", "pressed", "focus", "hover"]:
			button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
		var slot := _doors.size()
		button.mouse_entered.connect(func():
			_hover = slot
			if not button.disabled:
				button.grab_focus())
		button.mouse_exited.connect(func():
			if _hover == slot:
				_hover = -1)
		button.pressed.connect(func():
			if _controls_ready():
				_pinch = 1.0
				if room.get("finale", false):
					requested.emit("epilogue", null)
				else:
					requested.emit("choose", room.index))
		$DoorTargets.add_child(button)
		_doors.append(button)
		if not room.get("finale", false):
			var number := Label.new()
			number.text = "%02d" % room.number
			number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			number.mouse_filter = Control.MOUSE_FILTER_IGNORE
			number.add_theme_font_override("font", NUMBER_FONT)
			number.add_theme_font_size_override("font_size", 12)
			var accent: Color = ACCENT[_floor]
			number.add_theme_color_override("font_color", accent.darkened(0.35) if room.disabled else accent.lerp(Color.WHITE, 0.35))
			var plate := StyleBoxFlat.new()
			plate.bg_color = Color(INK, 0.82)
			plate.border_color = accent.darkened(0.45) if room.disabled else accent.darkened(0.1)
			plate.border_width_bottom = 2
			plate.content_margin_left = 4
			plate.content_margin_right = 4
			plate.content_margin_top = 0
			plate.content_margin_bottom = 0
			number.add_theme_stylebox_override("normal", plate)
			$DoorTargets.add_child(number)
			_numbers.append(number)
		if first == null and not button.disabled:
			first = button
	_position_doors()
	_marks.queue_redraw()
	if first != null:
		first.grab_focus()


func _position_doors() -> void:
	if _doors.is_empty() or _turn != null or _viewport.size.x < 1 or _viewport.size.y < 1:
		return
	var scale_to_view := _frame.size / Vector2(_viewport.size)
	for i in _doors.size():
		var leaf: MeshInstance3D = _door_meshes[_floor][i]
		var door_size := (leaf.mesh as QuadMesh).size
		var a := _camera.unproject_position(leaf.to_global(Vector3(-door_size.x, door_size.y, 0.0) * 0.5))
		var b := _camera.unproject_position(leaf.to_global(Vector3(door_size.x, -door_size.y, 0.0) * 0.5))
		var hit := Rect2(_frame.position + a * scale_to_view, (b - a) * scale_to_view).abs().grow(5.0)
		_doors[i].position = hit.position
		_doors[i].size = hit.size
		if i < _numbers.size():
			var plate := _numbers[i].get_combined_minimum_size()
			var center := hit.position.x + hit.size.x * 0.5
			_numbers[i].size = plate
			_numbers[i].position = (Vector2(center - plate.x * 0.5, hit.position.y - plate.y - 2.0) / 2.0).round() * 2.0


## 当前指向的门：鼠标悬停优先，其次键盘焦点
func _target_door() -> int:
	if _hover >= 0 and _hover < _doors.size():
		return _hover
	var focus_owner := get_viewport().gui_get_focus_owner()
	for i in _doors.size():
		if _doors[i] == focus_owner:
			return i
	return -1


## 像素光标（四角括弧、两档呼吸）+ 左右转面箭头
func _draw_marks() -> void:
	if not _controls_ready() or _doors.is_empty():
		return
	var accent: Color = ACCENT[_floor]
	var beat := 0.0 if _reduced_motion else float(int(_elapsed * 3.0) % 2) * 2.0
	var target := _target_door()
	if target >= 0:
		var goal := _doors[target].get_rect().grow(4.0 + beat - _pinch * 4.0)
		_cursor = goal if not _cursor_ready or _reduced_motion else Rect2(
			_cursor.position.lerp(goal.position, 0.45), _cursor.size.lerp(goal.size, 0.45))
		_cursor_ready = true
		var r := Rect2((_cursor.position / 2.0).round() * 2.0, (_cursor.size / 2.0).round() * 2.0)
		var color := accent.darkened(0.4) if _doors[target].disabled else accent.lerp(Color.WHITE, 0.4 + _pinch * 0.6)
		_brackets(r.grow(0.0), INK, Vector2(0, 2))
		_brackets(r, color, Vector2.ZERO)
	var mouse := _marks.get_local_mouse_position()
	var mid := size.y * 0.5
	if not _doors.is_empty():
		mid = _doors[0].get_rect().get_center().y
	for direction: int in [-1, 1]:
		if not _can_show(_floor + direction):
			continue
		var near := _edge_direction(mouse.x) == direction
		var x := 36.0 if direction < 0 else size.x - 36.0
		x += direction * (beat if near else beat * 0.5)
		var tint := accent.lerp(Color.WHITE, 0.5) if near else Color(accent, 0.55)
		_chevron(Vector2(x, mid + 2.0), direction, INK)
		_chevron(Vector2(x, mid), direction, tint)


func _brackets(r: Rect2, color: Color, offset: Vector2) -> void:
	var arm := 8.0
	var t := 2.0
	for corner in [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]:
		var sx := 1.0 if corner.x <= r.position.x else -1.0
		var sy := 1.0 if corner.y <= r.position.y else -1.0
		var c: Vector2 = corner + offset
		_marks.draw_rect(Rect2(c.x if sx > 0 else c.x - arm, c.y if sy > 0 else c.y - t, arm, t), color)
		_marks.draw_rect(Rect2(c.x if sx > 0 else c.x - t, c.y if sy > 0 else c.y - arm, t, arm), color)


## 2px 一格的像素尖角箭头（两格粗）
func _chevron(tip: Vector2, direction: int, color: Color) -> void:
	for row in range(-5, 6):
		var back := float(absi(row)) * 2.0
		var x := tip.x - direction * back
		_marks.draw_rect(Rect2(x - (4.0 if direction > 0 else 0.0), tip.y + row * 2.0 - 1.0, 4.0, 2.0), color)
