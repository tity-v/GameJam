extends Control
## 自定义确认弹窗，保持与 ConfirmationDialog 一致的接口。

signal confirmed

const FONT = preload("res://frontend/assets/NotoSansSC-Medium.otf")
const TITLE_FONT = preload("res://frontend/assets/LXGWMarkerGothic-Regular.ttf")
const PANEL_TEX = preload("res://frontend/assets/painted_menu/panel.png")
const STROKE_TEX = preload("res://frontend/assets/painted_menu/stroke_order.png")
const PAINT_SHADER = preload("res://frontend/view/menu_paint.gdshader")
const INK := Color("#dce5e6")
const BODY_INK := Color("#b8c8cc")
const DIM := Color("#83959c")
const ACCENT := Color("#a5c9c3")
const CARD_SIZE := Vector2(448.0, 212.0)

var title := "确认":
	set(v):
		title = v
		if _title_label != null:
			_title_label.text = v
var dialog_text := "":
	set(v):
		dialog_text = v
		if _body_label != null:
			_body_label.text = v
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
	_scrim.color = Color(0.025, 0.035, 0.052, 0.64)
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
	_paint.size = CARD_SIZE * Vector2(1.36, 1.44)
	_paint.position = -(_paint.size - CARD_SIZE) * 0.5
	_paint_mat = ShaderMaterial.new()
	_paint_mat.shader = PAINT_SHADER
	_paint_mat.set_shader_parameter("stroke_order", STROKE_TEX)
	_paint_mat.set_shader_parameter("motion", 1.0)
	_paint_mat.set_shader_parameter("sweep", 1.0)
	_paint.material = _paint_mat
	_card.add_child(_paint)

	var rule := ColorRect.new()
	rule.position = Vector2(44, 34)
	rule.size = Vector2(30, 2)
	rule.color = ACCENT
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(rule)

	_title_label = Label.new()
	_title_label.text = title
	_title_label.position = Vector2(44, 44)
	_title_label.size = Vector2(CARD_SIZE.x - 88, 34)
	_title_label.add_theme_font_override("font", TITLE_FONT)
	_title_label.add_theme_font_size_override("font_size", 24)
	_title_label.add_theme_color_override("font_color", INK)
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(_title_label)

	_body_label = Label.new()
	_body_label.text = dialog_text
	_body_label.position = Vector2(44, 88)
	_body_label.size = Vector2(CARD_SIZE.x - 88, 56)
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.add_theme_font_override("font", FONT)
	_body_label.add_theme_font_size_override("font_size", 16)
	_body_label.add_theme_color_override("font_color", BODY_INK)
	_body_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(_body_label)

	var divider := ColorRect.new()
	divider.position = Vector2(44, 146)
	divider.size = Vector2(CARD_SIZE.x - 88, 1)
	divider.color = Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.22)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(divider)

	_cancel_btn = _make_action_button(cancel_button_text, Rect2(44, 158, 120, 38), false)
	_ok_btn = _make_action_button(ok_button_text, Rect2(CARD_SIZE.x - 164, 158, 120, 38), true)
	_cancel_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_ok_btn.alignment = HORIZONTAL_ALIGNMENT_RIGHT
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


func _make_action_button(text_val: String, area: Rect2, is_primary: bool) -> Button:
	var btn := Button.new()
	btn.text = text_val
	btn.position = area.position
	btn.size = area.size
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", FONT)
	btn.add_theme_font_size_override("font_size", 18)
	btn.add_theme_color_override("font_color", INK if is_primary else DIM)
	btn.add_theme_color_override("font_hover_color", INK)
	btn.add_theme_color_override("font_focus_color", INK)
	btn.add_theme_color_override("font_pressed_color", ACCENT)
	for state in ["normal", "hover", "focus", "pressed", "disabled"]:
		btn.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	btn.draw.connect(func():
		if btn.has_focus():
			var line_w := 44.0
			var x := (btn.size.x - line_w) if is_primary else 0.0
			btn.draw_rect(Rect2(x, btn.size.y - 3.0, line_w, 1.5), ACCENT)
			var dot_x := x - 8.0 if is_primary else line_w + 5.0
			btn.draw_rect(Rect2(dot_x, btn.size.y - 4.0, 2.5, 3.5), Color(ACCENT, 0.75)))
	btn.mouse_entered.connect(func():
		if visible and not btn.has_focus():
			btn.grab_focus())
	btn.focus_entered.connect(func():
		if _allow_sfx and visible:
			get_node("/root/GameSfx").play("home_hover")
		btn.queue_redraw())
	btn.focus_exited.connect(btn.queue_redraw)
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


func popup_centered() -> void:
	# 必须移到父节点最后，保证在 Godot GUI 树序中位于 view 上方，鼠标点击与悬停才不会被下层页面截断。
	move_to_front()
	_center_card()
	_title_label.text = title
	_body_label.text = dialog_text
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
	var base_y := _card.position.y
	_card.position.y = base_y + 6.0
	_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel(true)
	_tween.tween_property(_scrim, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_card, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_card, "position:y", base_y, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_method(func(v: float): _paint_mat.set_shader_parameter("sweep", v), 0.0, 1.0, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _confirm() -> void:
	if not visible:
		return
	get_node("/root/GameSfx").play("home_chosen")
	hide()
	confirmed.emit()


func _cancel() -> void:
	if not visible:
		return
	get_node("/root/GameSfx").play("home_hover")
	hide()
