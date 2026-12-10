extends "res://frontend/view/page.gd"

const BACKGROUND = preload("res://frontend/assets/home_background.jpg")
const FLASH_BACKGROUND = preload("res://frontend/assets/home_flash.jpg")
const GAME_LOGO = preload("res://assets/ui/logos/game_logo.svg")
const FONT = preload("res://frontend/db/ui_font.tres")
const ATMOSPHERE = preload("res://scenes/levels/atmosphere/atmosphere.gd")
const INK := Color("d9e0e3")
const ACCENT := Color("a5c9c3")
const PARALLAX_MARGIN := Vector2(28.0, 18.0)
const PARALLAX_RANGE := Vector2(18.0, 11.0)
const MENU_PARALLAX := Vector2(3.5, 2.2)
var reduce_motion := false

var canvas: Control
var backdrop_clip: Control
var backdrop_layer: Control
var menu: Control
var flash_image: TextureRect
var marker: ColorRect
var underline: ColorRect
var rows: Array[Button] = []
var row_tweens: Dictionary = {}
var marker_tween: Tween
var entry_tween: Tween
var busy := false
var selection_initialized := false
var _parallax_offset := Vector2.ZERO
var _mouse_norm := Vector2.ZERO
var _breath_time := 0.0

func present(model: Dictionary) -> void:
	reduce_motion = model.get("reduced_motion", false)
	$Center.hide()
	$Scrim.hide()
	canvas = Control.new()
	canvas.size = Vector2(1280, 704)
	canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(canvas)

	backdrop_clip = Control.new()
	backdrop_clip.size = canvas.size
	backdrop_clip.clip_contents = true
	backdrop_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(backdrop_clip)

	backdrop_layer = Control.new()
	backdrop_layer.position = -PARALLAX_MARGIN
	backdrop_layer.size = canvas.size + PARALLAX_MARGIN * 2.0
	backdrop_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop_clip.add_child(backdrop_layer)

	var background := TextureRect.new()
	background.texture = BACKGROUND
	background.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background.size = backdrop_layer.size
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop_layer.add_child(background)

	flash_image = TextureRect.new()
	flash_image.texture = FLASH_BACKGROUND
	flash_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	flash_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	flash_image.size = backdrop_layer.size
	flash_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash_image.modulate.a = 0.0
	backdrop_layer.add_child(flash_image)

	if not reduce_motion:
		_add_home_motes()

	var logo := TextureRect.new()
	logo.texture = GAME_LOGO
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	logo.position = Vector2(67, 64)
	logo.size = Vector2(276, 276)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo.modulate = Color(0.88, 0.95, 0.96, 0.94)
	canvas.add_child(logo)

	var rule := ColorRect.new()
	rule.position = Vector2(77, 354)
	rule.size = Vector2(34, 2)
	rule.color = ACCENT
	canvas.add_child(rule)
	menu = Control.new()
	menu.position = Vector2(73, 374)
	canvas.add_child(menu)
	for item: Dictionary in model.get("buttons", []):
		make_row(item)
	marker = ColorRect.new()
	marker.size = Vector2(3, 24)
	marker.color = ACCENT
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.add_child(marker)
	underline = ColorRect.new()
	underline.size = Vector2(198, 1)
	underline.color = Color(ACCENT, 0.35)
	underline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.add_child(underline)
	make_label("↑ ↓ 选择     Enter 确认", Vector2(77, 663), 12).modulate.a = 0.7
	notice.reparent(canvas)
	notice.position = Vector2(77, 625)
	notice.size = Vector2(410, 48)
	notice.add_theme_font_override("font", FONT)
	notice.add_theme_font_size_override("font_size", 12)
	notice.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_notice(model.get("notice", ""))
	resized.connect(fit_canvas)
	fit_canvas()
	if first_button != null:
		first_button.grab_focus()
	if reduce_motion:
		return
	canvas.modulate.a = 0.0
	menu.position.x = 62.0
	entry_tween = create_tween().set_parallel(true)
	entry_tween.tween_property(canvas, "modulate:a", 1.0, 0.55)
	entry_tween.tween_property(menu, "position:x", 73.0, 0.48).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _add_home_motes() -> void:
	var holder := Node2D.new()
	holder.position = canvas.size * 0.5
	backdrop_clip.add_child(holder)
	var motes := CPUParticles2D.new()
	motes.amount = 22
	motes.lifetime = 11.0
	motes.preprocess = 11.0
	motes.randomness = 0.6
	motes.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	motes.emission_rect_extents = canvas.size * 0.5
	motes.direction = Vector2(0.25, -1.0)
	motes.spread = 70.0
	motes.initial_velocity_min = 4.0
	motes.initial_velocity_max = 11.0
	motes.gravity = Vector2(0.5, -0.8)
	motes.texture = ATMOSPHERE.soft_dot_texture()
	motes.scale_amount_min = 0.35
	motes.scale_amount_max = 0.85
	motes.color = Color(0.84, 0.92, 0.91, 0.30)
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0.85), Color(1, 1, 1, 0)])
	motes.color_ramp = ramp
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	motes.material = mat
	holder.add_child(motes)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var vp_size := get_viewport_rect().size
		if vp_size.x > 1.0 and vp_size.y > 1.0:
			var m: Vector2 = event.position
			_mouse_norm = Vector2(
				clampf((m.x / vp_size.x) * 2.0 - 1.0, -1.0, 1.0),
				clampf((m.y / vp_size.y) * 2.0 - 1.0, -1.0, 1.0)
			)

func _process(delta: float) -> void:
	if reduce_motion or backdrop_layer == null or not is_visible_in_tree():
		return
	_breath_time += delta
	var idle_drift := Vector2(sin(_breath_time * 0.38) * 2.8, cos(_breath_time * 0.30) * 1.8)
	var target := -_mouse_norm * PARALLAX_RANGE + idle_drift
	var weight := 1.0 - exp(-delta * 4.7)
	_parallax_offset = _parallax_offset.lerp(target, weight)
	backdrop_layer.position = -PARALLAX_MARGIN + _parallax_offset
	if entry_tween != null and not entry_tween.is_running() and not busy:
		var menu_target := Vector2(73, 374) + _mouse_norm * MENU_PARALLAX
		menu.position = menu.position.lerp(menu_target, weight)

func fit_canvas() -> void:
	var factor := minf(size.x / 1280.0, size.y / 704.0)
	canvas.scale = Vector2.ONE * factor
	canvas.position = (size - canvas.size * factor) * 0.5

func make_label(text: String, at: Vector2, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.position = at
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", INK)
	canvas.add_child(label)
	return label

func make_row(item: Dictionary) -> void:
	var button := Button.new()
	button.position = Vector2(0, rows.size() * 48)
	button.size = Vector2(260, 44)
	button.disabled = item.get("disabled", false)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.tooltip_text = item.text
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var text := Label.new()
	text.name = "Caption"
	text.text = item.text
	text.position = Vector2(19, 5)
	text.add_theme_font_size_override("font_size", 24)
	text.add_theme_color_override("font_color", INK)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(text)
	button.add_to_group("home_ui_button")
	menu.add_child(button)
	rows.append(button)
	button.focus_entered.connect(func(): select_row(button))
	button.mouse_entered.connect(func():
		if not busy and not button.disabled:
			button.grab_focus())
	button.button_down.connect(func(): text.position.y = 7)
	button.button_up.connect(func(): text.position.y = 5)
	button.pressed.connect(func(): activate(item))
	if first_button == null and not button.disabled:
		first_button = button

func select_row(selected: Button) -> void:
	if selection_initialized and not busy:
		get_node("/root/GameSfx").play("home_hover")
	selection_initialized = true
	for button in rows:
		if row_tweens.has(button):
			row_tweens[button].kill()
		var caption: Label = button.get_node("Caption")
		var active := button == selected
		var tween := create_tween().set_parallel(true)
		tween.tween_property(caption, "position:x", 25.0 if active else 19.0, 0.065).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(caption, "modulate:a", 1.0 if active else 0.68, 0.065)
		row_tweens[button] = tween
	if marker_tween != null:
		marker_tween.kill()
	marker_tween = create_tween().set_parallel(true)
	marker_tween.tween_property(marker, "position:y", selected.position.y + 10, 0.07).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	marker_tween.tween_property(underline, "position:y", selected.position.y + 42, 0.07).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func activate(item: Dictionary) -> void:
	if busy:
		return
	busy = true
	get_node("/root/GameSfx").play("other_click")
	if entry_tween != null:
		entry_tween.kill()
	flash_image.modulate.a = 1.0
	await get_tree().create_timer(0.22).timeout
	var flash_out := create_tween()
	flash_out.tween_property(flash_image, "modulate:a", 0.0, 0.28)
	await flash_out.finished
	requested.emit(item.command, item.get("value"))
	# A new-game confirmation may keep this page alive beneath its dialog.
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_visible_in_tree():
		return
	busy = false
