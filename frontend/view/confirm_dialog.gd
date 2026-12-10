extends Control
## 自定义确认弹窗，保持与 ConfirmationDialog 一致的接口。

signal confirmed

const FONT = preload("res://frontend/db/ui_font.tres")
const BRUSH_FONT = preload("res://frontend/db/ui_font.tres")
const PANEL_TEX = preload("res://frontend/assets/painted_menu/panel.png")
const STROKE_TEX = preload("res://frontend/assets/painted_menu/stroke_order.png")
const PAINT_SHADER = preload("res://frontend/view/menu_paint.gdshader")
const BTN_TEX = preload("res://frontend/assets/painted_menu/button.png")
const SEL_TEX = preload("res://frontend/assets/painted_menu/selected.png")
const FOCUS_TEX = preload("res://frontend/assets/painted_menu/focus.png")
const INK := Color("#e2e6e5")
const BODY_INK := Color("#c4d0d2")
const DIM := Color("#91a2a8")
const ACCENT := Color("#a5c9c3")
const CARD_SIZE := Vector2(560.0, 236.0)

var title := "确认":
	set(v):
		title = v
		if _title_label != null:
			_title_label.text = v
		if _title_echo != null:
			_title_echo.text = v
var dialog_text := "":
	set(v):
		dialog_text = v
		if _body_label != null:
			_body_label.text = _format_body(v)
var ok_button_text := "确认":
	set(v):
		ok_button_text = v
		if _ok_btn != null:
			_ok_btn.text = v
var cancel_button_text := "取消":
	set(v):
		cancel_button_text = v
		if _cancel_btn != null:
			_cancel_btn.text = v
var reduced_motion := false

var _scrim: ColorRect
var _card: Control
var _paint: TextureRect
var _paint_mat: ShaderMaterial
var _title_label: Label
var _title_echo: Label
var _body_label: Label
var _cancel_btn: Button
var _ok_btn: Button
var _allow_sfx := false
var _tween: Tween


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 45
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	_scrim = ColorRect.new()
	_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scrim.color = Color(0.020, 0.030, 0.044, 0.78)
	_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_scrim.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_cancel())
	add_child(_scrim)

	_card = Control.new()
	_card.size = CARD_SIZE
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_card)

	_paint = TextureRect.new()
	_paint.texture = PANEL_TEX
	_paint.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_paint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paint.size = CARD_SIZE * Vector2(1.24, 1.32)
	_paint.position = -(_paint.size - CARD_SIZE) * 0.5
	_paint_mat = ShaderMaterial.new()
	_paint_mat.shader = PAINT_SHADER
	_paint_mat.set_shader_parameter("stroke_order", STROKE_TEX)
	_paint_mat.set_shader_parameter("motion", 1.0)
	_paint_mat.set_shader_parameter("sweep", 1.0)
	_paint.material = _paint_mat
	_card.add_child(_paint)

	_title_echo = Label.new()
	_title_echo.text = title
	_title_echo.position = Vector2(45, 30)
	_title_echo.size = Vector2(CARD_SIZE.x - 84, 42)
	_title_echo.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_title_echo.add_theme_font_override("font", BRUSH_FONT)
	_title_echo.add_theme_font_size_override("font_size", 36)
	_title_echo.add_theme_color_override("font_color", Color(ACCENT, 0.20))
	_title_echo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(_title_echo)

	_title_label = Label.new()
	_title_label.text = title
	_title_label.position = Vector2(40, 32)
	_title_label.size = Vector2(CARD_SIZE.x - 80, 42)
	_title_label.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_title_label.add_theme_font_override("font", BRUSH_FONT)
	_title_label.add_theme_font_size_override("font_size", 36)
	_title_label.add_theme_color_override("font_color", INK)
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(_title_label)

	_body_label = Label.new()
	_body_label.text = _format_body(dialog_text)
	_body_label.position = Vector2(48, 88)
	_body_label.size = Vector2(CARD_SIZE.x - 96, 74)
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_body_label.add_theme_font_override("font", FONT)
	_body_label.add_theme_font_size_override("font_size", 24)
	_body_label.add_theme_color_override("font_color", BODY_INK)
	_body_label.add_theme_constant_override("line_spacing", 6)
	_body_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(_body_label)

	_cancel_btn = _make_action_button(cancel_button_text, Rect2(56, 168, 160, 44), false)
	_ok_btn = _make_action_button(ok_button_text, Rect2(CARD_SIZE.x - 216, 168, 160, 44), true)
	_cancel_btn.focus_neighbor_right = _cancel_btn.get_path_to(_ok_btn)
	_cancel_btn.focus_neighbor_left = _cancel_btn.get_path_to(_ok_btn)
	_cancel_btn.focus_neighbor_top = _cancel_btn.get_path_to(_ok_btn)
	_cancel_btn.focus_neighbor_bottom = _cancel_btn.get_path_to(_ok_btn)
	_ok_btn.focus_neighbor_left = _ok_btn.get_path_to(_cancel_btn)
	_ok_btn.focus_neighbor_right = _ok_btn.get_path_to(_cancel_btn)
	_ok_btn.focus_neighbor_top = _ok_btn.get_path_to(_cancel_btn)
	_ok_btn.focus_neighbor_bottom = _ok_btn.get_path_to(_cancel_btn)

	_cancel_btn.pressed.connect(_cancel)
	_ok_btn.pressed.connect(_confirm)

	resized.connect(_center_card)
	_center_card()


func _brush(tex: Texture2D, tint: Color) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = tex
	box.modulate_color = tint
	for side in [SIDE_LEFT, SIDE_RIGHT]:
		box.set_texture_margin(side, 18)
		box.set_content_margin(side, 16)
	for side in [SIDE_TOP, SIDE_BOTTOM]:
		box.set_texture_margin(side, 7)
		box.set_content_margin(side, 6)
	return box


func _make_action_button(text_val: String, area: Rect2, is_primary: bool) -> Button:
	var btn := Button.new()
	btn.text = text_val
	btn.position = area.position
	btn.size = area.size
	btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", FONT)
	btn.add_theme_font_size_override("font_size", 24)
	btn.add_theme_color_override("font_color", INK if is_primary else DIM)
	btn.add_theme_color_override("font_hover_color", INK)
	btn.add_theme_color_override("font_focus_color", INK)
	btn.add_theme_color_override("font_pressed_color", ACCENT)
	btn.add_theme_stylebox_override("normal", _brush(BTN_TEX, Color(0.76, 0.88, 0.94, 0.65)))
	btn.add_theme_stylebox_override("hover", _brush(SEL_TEX, Color(0.82, 1.04, 1.08, 0.90)))
	var pressed := _brush(SEL_TEX, Color(0.70, 0.95, 0.90, 1.0))
	pressed.content_margin_top = 8
	pressed.content_margin_bottom = 4
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_constant_override("align_to_largest_stylebox", 0)
	btn.add_theme_stylebox_override("focus", _brush(FOCUS_TEX, Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.88)))
	btn.add_to_group("ui_sound_manual")
	btn.mouse_entered.connect(func():
		if visible and not btn.has_focus():
			btn.grab_focus())
	btn.focus_entered.connect(func():
		if _allow_sfx and visible:
			get_node("/root/GameSfx").play("home_hover"))
	_card.add_child(btn)
	return btn


func _center_card() -> void:
	if _card == null:
		return
	var vp := get_viewport_rect().size
	if vp.x <= 1.0 or vp.y <= 1.0:
		vp = Vector2(1280, 704)
	_card.position = ((vp - CARD_SIZE) * 0.5).floor()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed and not event.echo and (event as InputEventKey).physical_keycode == KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		_cancel()
		return
	if event.is_action_pressed("ui_left") or event.is_action_pressed("ui_right") \
			or event.is_action_pressed("ui_up") or event.is_action_pressed("ui_down") \
			or event.is_action_pressed("move_left") or event.is_action_pressed("move_right"):
		get_viewport().set_input_as_handled()
		if _cancel_btn.has_focus():
			_ok_btn.grab_focus()
		else:
			_cancel_btn.grab_focus()
		return
	if event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		if _ok_btn.has_focus():
			_confirm()
		else:
			_cancel()


static func _format_body(raw: String) -> String:
	if raw.length() > 14 and not raw.contains("\n") and raw.contains("，"):
		var idx := raw.find("，")
		return raw.substr(0, idx + 1) + "\n" + raw.substr(idx + 1)
	return raw


func popup_centered() -> void:
	move_to_front()
	_center_card()
	_title_label.text = title
	_title_echo.text = title
	_body_label.text = _format_body(dialog_text)
	_ok_btn.text = ok_button_text
	_cancel_btn.text = cancel_button_text
	_paint_mat.set_shader_parameter("motion", 0.0 if reduced_motion else 1.0)
	_allow_sfx = false
	visible = true
	_cancel_btn.grab_focus()
	_allow_sfx = true

	if _tween != null:
		_tween.kill()
	if reduced_motion or DisplayServer.get_name() == "headless":
		_scrim.modulate.a = 1.0
		_card.modulate.a = 1.0
		_paint_mat.set_shader_parameter("sweep", 1.0)
		return
	_scrim.modulate.a = 0.0
	_card.modulate.a = 0.0
	_paint_mat.set_shader_parameter("sweep", 0.0)
	_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel(true)
	_tween.tween_property(_scrim, "modulate:a", 1.0, 0.10).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_card, "modulate:a", 1.0, 0.10).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_method(func(v: float): _paint_mat.set_shader_parameter("sweep", v), 0.0, 1.0, 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _confirm() -> void:
	if not visible:
		return
	get_node("/root/GameSfx").play("other_click")
	hide()
	confirmed.emit()


func _cancel() -> void:
	if not visible:
		return
	get_node("/root/GameSfx").play("other_click")
	hide()
