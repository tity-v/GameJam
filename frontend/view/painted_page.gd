extends "res://frontend/view/page.gd"
## 手绘菜单页（暂停 / 设置 / 结算 / 通关共用）。

const BODY_FONT = preload("res://frontend/db/ui_font.tres")
const BRUSH_FONT = preload("res://frontend/db/ui_font.tres")
const NUM_FONT = preload("res://frontend/assets/fusion-pixel-12px-monospaced-latin.otf")
const BACKDROP_TEX = preload("res://frontend/assets/floor_directory_background.png")
const PANEL_TEX = preload("res://frontend/assets/painted_menu/panel.png")
const STROKE_TEX = preload("res://frontend/assets/painted_menu/stroke_order.png")
const ECHO_TEX = preload("res://frontend/assets/painted_menu/echo.png")
const TransitionOverlay := preload("res://frontend/view/transition_overlay.gd")
const MenuSideArt := preload("res://frontend/view/menu_side_art.gd")
const PAINT_SHADER = preload("res://frontend/view/menu_paint.gdshader")
const INK := Color("#e2e6e5")
const BODY_INK := Color("#c6d1d3")
const DIM := Color("#91a2a8")
const ACCENT := Color("#a5c9c3")
const BACKDROP_MARGIN := Vector2(10.0, 7.0)
const BACKDROP_RANGE := Vector2(2.8, 1.8)

static var _thumb_normal: ImageTexture
static var _thumb_focus: ImageTexture
static var _toggle_off: ImageTexture
static var _toggle_on: ImageTexture

var animate := true
var tabs: TabContainer
var paint: TextureRect
var _backdrop_clip: Control
var _backdrop_art: TextureRect
var _mouse_norm := Vector2.ZERO
var _parallax := Vector2.ZERO
var _tab_motion: Tween
var _clock_mat: ShaderMaterial


static func _make_thumb(fill: Color, border: Color) -> ImageTexture:
	var img := Image.create(10, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 10:
			var edge := (x == 0 or x == 9 or y == 0 or y == 15)
			img.set_pixel(x, y, border if edge else fill)
	return ImageTexture.create_from_image(img)


static func _slider_thumbs() -> Array[ImageTexture]:
	if _thumb_normal == null:
		_thumb_normal = _make_thumb(Color("#c6d6d6"), Color("#233036"))
		_thumb_focus = _make_thumb(Color("#eaf3f1"), Color("#a5c9c3"))
	return [_thumb_normal, _thumb_focus]


static func _make_toggle(checked: bool) -> ImageTexture:
	var w := 30
	var h := 14
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var bg := Color(0.56, 0.77, 0.73, 0.45) if checked else Color(0.11, 0.15, 0.18, 0.90)
	var border := Color("#a5c9c3") if checked else Color("#526870")
	var knob := Color("#eaf3f1") if checked else Color("#93a6ad")
	var kx0 := 17 if checked else 3
	for y in h:
		for x in w:
			var on_knob := x >= kx0 and x < kx0 + 10 and y >= 3 and y < h - 3
			var on_border := x == 0 or x == w - 1 or y == 0 or y == h - 1
			img.set_pixel(x, y, knob if on_knob else (border if on_border else bg))
	return ImageTexture.create_from_image(img)


static func _toggle_icons() -> Array[ImageTexture]:
	if _toggle_off == null:
		_toggle_off = _make_toggle(false)
		_toggle_on = _make_toggle(true)
	return [_toggle_off, _toggle_on]


func present(model: Dictionary) -> void:
	animate = not model.get("reduced_motion", false)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	theme = theme.duplicate()
	theme.set_constant("align_to_largest_stylebox", "Button", 0)
	theme.default_font = BODY_FONT
	theme.default_font_size = 24
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var kind := "button" if state in ["normal", "disabled"] else ("focus" if state == "focus" else "selected")
		theme.set_stylebox(state, "Button", brush(kind, state))
	theme.set_color("font_color", "Button", Color("#cbd5d7"))
	theme.set_color("font_hover_color", "Button", INK)
	theme.set_color("font_focus_color", "Button", INK)
	theme.set_color("font_pressed_color", "Button", ACCENT)
	theme.set_color("font_disabled_color", "Button", Color(DIM, 0.45))

	_backdrop_clip = Control.new()
	_backdrop_clip.clip_contents = true
	_backdrop_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop_clip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop_clip.visible = not model.get("overlay", false)
	add_child(_backdrop_clip)
	move_child(_backdrop_clip, 0)

	_backdrop_art = TextureRect.new()
	_backdrop_art.texture = BACKDROP_TEX
	_backdrop_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_backdrop_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_backdrop_art.modulate = Color(0.76, 0.82, 0.85)
	_backdrop_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop_clip.add_child(_backdrop_art)
	resized.connect(_fit_backdrop)
	_fit_backdrop()

	panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	paint = TextureRect.new()
	paint.texture = PANEL_TEX
	paint.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	paint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(paint)
	move_child(paint, $Center.get_index())
	panel.item_rect_changed.connect(fit_paint)
	fit_paint.call_deferred()

	var pigment := ShaderMaterial.new()
	pigment.shader = PAINT_SHADER
	pigment.set_shader_parameter("stroke_order", STROKE_TEX)
	pigment.set_shader_parameter("motion", float(animate))
	pigment.set_shader_parameter("roundness", 0.25 if model.get("page", "") == "settings" else 0.18)
	paint.material = pigment

	var margin := panel.get_node("Margin") as MarginContainer
	margin.add_theme_constant_override("margin_left", 54)
	margin.add_theme_constant_override("margin_right", 50)
	margin.add_theme_constant_override("margin_top", 44)
	margin.add_theme_constant_override("margin_bottom", 42)

	var stack := panel.get_node("Margin/Stack") as VBoxContainer
	stack.add_theme_constant_override("separation", 10)
	content.add_theme_constant_override("separation", 8)
	footer.add_theme_constant_override("separation", 18)

	heading.add_theme_font_override("font", BRUSH_FONT)
	heading.add_theme_font_size_override("font_size", 36)
	heading.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	heading.add_theme_color_override("font_color", INK)
	heading.add_theme_color_override("font_shadow_color", Color(0.04, 0.07, 0.09, 0.85))
	heading.add_theme_constant_override("shadow_offset_x", 2)
	heading.add_theme_constant_override("shadow_offset_y", 2)

	detail.add_theme_font_override("font", BODY_FONT)
	detail.add_theme_font_size_override("font_size", 24)
	detail.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	detail.add_theme_color_override("font_color", DIM)
	notice.add_theme_font_override("font", BODY_FONT)
	notice.add_theme_font_size_override("font_size", 12)
	notice.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	var raw_clock: Variant = model.get("clock", {})
	var is_overlay: bool = model.get("overlay", false)
	var parent_model := model.duplicate()
	parent_model.overlay = true
	super.present(parent_model)
	var page: String = model.get("page", "")
	if raw_clock is Dictionary and not raw_clock.is_empty():
		_present_clock(raw_clock)
	elif page in ["pause", "result", "finished"]:
		_present_side_art(page == "pause")
	scrim.color = Color(0.025, 0.036, 0.052, 0.62) if is_overlay else Color(0.025, 0.036, 0.052, 0.14)
	if model.get("page", "") == "finished":
		# 片尾标题保持一行，避免 “Self” 被挤到下一行。
		heading.autowrap_mode = TextServer.AUTOWRAP_OFF

	var title_echo := Label.new()
	title_echo.text = heading.text
	title_echo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_echo.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	title_echo.add_theme_font_override("font", BRUSH_FONT)
	title_echo.add_theme_font_size_override("font_size", 36)
	title_echo.add_theme_color_override("font_color", Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.18))
	title_echo.position = Vector2(6.0, -2.0)
	title_echo.show_behind_parent = true
	heading.add_child(title_echo)

	if animate:
		pigment.set_shader_parameter("sweep", 0.0)
		panel.modulate.a = 0.0
		var entry := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel()
		entry.tween_method(func(v: float): pigment.set_shader_parameter("sweep", v), 0.0, 1.0, 0.26).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		entry.tween_property(panel, "modulate:a", 1.0, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
func _draw_panel_edges() -> void:
	pass


func _side_holder() -> CenterContainer:
	var holder := CenterContainer.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.anchor_left = 0.63
	holder.anchor_right = 0.97
	holder.anchor_bottom = 1.0
	add_child(holder)
	move_child(holder, $Center.get_index())
	return holder


func _present_clock(clock: Dictionary) -> void:
	var holder := _side_holder()
	holder.name = "SettingsClock"
	var stack := VBoxContainer.new()
	stack.name = "Readout"
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", -8)
	holder.add_child(stack)

	var dial := ColorRect.new()
	dial.name = "Dial"
	dial.custom_minimum_size = Vector2.ONE * TransitionOverlay.DIAL_SIZE
	dial.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	dial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pigment := ShaderMaterial.new()
	pigment.shader = TransitionOverlay.CLOCK_SHADER
	_clock_mat = pigment
	var tint: Color = clock.get("tint", ACCENT)
	var hour := float(clock.get("hours", 9.0))
	pigment.set_shader_parameter("accent_tint", Vector3(tint.r, tint.g, tint.b))
	pigment.set_shader_parameter("motion", float(animate))
	TransitionOverlay.set_clock_hands(pigment, hour, hour)
	dial.material = pigment
	stack.add_child(dial)

	var progress := Label.new()
	progress.name = "Progress"
	progress.text = clock.caption
	progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	progress.add_theme_font_override("font", BODY_FONT)
	progress.add_theme_font_size_override("font_size", 20)
	progress.add_theme_color_override("font_color", INK)
	progress.add_theme_color_override("font_shadow_color", Color("#161f29"))
	progress.add_theme_constant_override("shadow_offset_y", 2)
	stack.add_child(progress)

	if animate:
		pigment.set_shader_parameter("sweep", 0.0)
		stack.modulate.a = 0.0
		var arrival := stack.create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		arrival.tween_property(stack, "modulate:a", 1.0, 0.32)
		arrival.tween_method(func(value: float): pigment.set_shader_parameter("sweep", value), 0.0, 1.0, 0.42)


func _present_side_art(is_window: bool) -> void:
	var holder := _side_holder()
	holder.name = "MenuSideArt"
	var art := MenuSideArt.new()
	art.is_window = is_window
	art.modulate.a = 0.74
	holder.add_child(art)
	if not animate:
		art.opening = 0.0 if is_window else 1.0
		return
	art.modulate.a = 0.0
	var arrival := art.create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	arrival.tween_property(art, "modulate:a", 0.74, 0.32)
	if not is_window:
		arrival.tween_property(art, "opening", 1.0, 0.54).set_delay(0.15)


func _fit_backdrop() -> void:
	if _backdrop_art == null:
		return
	var base_size := size if size.x > 1.0 else Vector2(1280, 704)
	_backdrop_art.size = base_size + BACKDROP_MARGIN * 2.0
	_backdrop_art.position = -BACKDROP_MARGIN + _parallax


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var vp := get_viewport_rect().size
		if vp.x > 1.0 and vp.y > 1.0:
			var m: Vector2 = event.position
			_mouse_norm = Vector2(
				clampf((m.x / vp.x) * 2.0 - 1.0, -1.0, 1.0),
				clampf((m.y / vp.y) * 2.0 - 1.0, -1.0, 1.0)
			)


func _process(delta: float) -> void:
	if not animate or _backdrop_art == null or not _backdrop_clip.visible or not is_visible_in_tree():
		return
	var target := -_mouse_norm * BACKDROP_RANGE
	var next := _parallax.lerp(target, 1.0 - exp(-delta * 2.2))
	if next.distance_squared_to(_parallax) > 0.0004:
		_parallax = next
		_backdrop_art.position = -BACKDROP_MARGIN + _parallax


func section(title: String) -> VBoxContainer:
	var group := VBoxContainer.new()
	group.name = title
	tabs.add_child(group)
	group.add_theme_constant_override("separation", 14)
	return group


func _slider_track(color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	sb.set_corner_radius_all(1)
	return sb


func add_settings(model: Dictionary) -> void:
	tabs = TabContainer.new()
	tabs.custom_minimum_size.y = 212
	tabs.tab_changed.connect(_animate_setting_tab)
	var paper := StyleBoxFlat.new()
	paper.bg_color = Color.TRANSPARENT
	paper.content_margin_left = 14
	paper.content_margin_right = 14
	paper.content_margin_top = 16
	paper.content_margin_bottom = 12
	tabs.add_theme_stylebox_override("panel", paper)
	tabs.add_theme_stylebox_override("tab_selected", brush("selected", "hover"))
	tabs.add_theme_stylebox_override("tab_unselected", brush("button", "normal"))
	tabs.add_theme_stylebox_override("tab_hovered", brush("selected", "hover"))
	tabs.add_theme_stylebox_override("tab_focus", brush("focus", "focus"))
	tabs.add_theme_font_override("font", BODY_FONT)
	tabs.add_theme_font_size_override("font_size", 24)
	tabs.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tabs.add_theme_color_override("font_selected_color", INK)
	tabs.add_theme_color_override("font_unselected_color", DIM)
	tabs.add_theme_color_override("font_hovered_color", INK)
	var tab_bar := tabs.get_tab_bar()
	tab_bar.tab_hovered.connect(func(_index: int): get_node("/root/GameSfx").play("home_hover"))
	content.add_child(tabs)

	var thumbs := _slider_thumbs()
	var audio := section("声音")
	for key in ["volume", "music_volume", "sfx_volume"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var inset := MarginContainer.new()
		inset.add_theme_constant_override("margin_left", 16)
		inset.add_theme_constant_override("margin_right", 16)
		audio.add_child(inset)
		inset.add_child(row)
		var label := Label.new()
		label.text = "主音量" if key == "volume" else ("音乐音量" if key == "music_volume" else "音效音量")
		label.custom_minimum_size.x = 108
		label.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		label.add_theme_font_override("font", BODY_FONT)
		label.add_theme_font_size_override("font_size", 24)
		label.add_theme_color_override("font_color", BODY_INK)
		row.add_child(label)
		var slider := HSlider.new()
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		slider.add_theme_stylebox_override("slider", _slider_track(Color("#253339")))
		slider.add_theme_stylebox_override("grabber_area", _slider_track(Color("#7eb0a9")))
		slider.add_theme_stylebox_override("grabber_area_highlight", _slider_track(ACCENT))
		slider.add_theme_icon_override("grabber", thumbs[0])
		slider.add_theme_icon_override("grabber_highlight", thumbs[1])
		slider.add_theme_icon_override("grabber_disabled", thumbs[0])
		slider.focus_entered.connect(func(): get_node("/root/GameSfx").play("home_hover"))
		slider.tick_count = 11
		slider.ticks_on_borders = true
		slider.value = model.get(key, 100.0)
		row.add_child(slider)
		_bind_setting_control(slider)
		slider.drag_started.connect(func(): get_node("/root/GameSfx").play("home_hover"))
		var number := Label.new()
		number.custom_minimum_size.x = 48
		number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		number.add_theme_font_override("font", NUM_FONT)
		number.add_theme_font_size_override("font_size", 12)
		number.add_theme_color_override("font_color", DIM)
		number.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		number.text = "%d%%" % slider.value
		row.add_child(number)
		slider.value_changed.connect(func(v: float):
			number.text = "%d%%" % v
			requested.emit(key, v))
	switch(audio, "静音", "mute", model.muted)
	var screen := section("画面")
	switch(screen, "全屏显示", "fullscreen", model.fullscreen)
	switch(screen, "垂直同步", "vsync", model.vsync)
	switch(screen, "减少菜单动效", "reduced_motion", model.reduced_motion)

	var controls := section("操作")
	if model.has("recover_button"):
		add_button(controls, model.recover_button)
	if model.has("skip_button"):
		add_button(controls, model.skip_button)
	var guide := Label.new()
	guide.text = model.keys.trim_prefix("操作说明\n")
	guide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	guide.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	guide.add_theme_font_override("font", BODY_FONT)
	guide.add_theme_font_size_override("font_size", 12)
	guide.add_theme_color_override("font_color", DIM)
	controls.add_child(guide)
	first_button = tabs.get_tab_bar()


func _animate_setting_tab(index: int) -> void:
	get_node("/root/GameSfx").play("home_hover")
	if not animate:
		return
	if _tab_motion != null:
		_tab_motion.kill()
	for child in tabs.get_children():
		if child is VBoxContainer:
			child.modulate.a = 1.0
	var group := tabs.get_tab_control(index)
	if group == null:
		return
	group.modulate.a = 0.60
	var pigment := paint.material as ShaderMaterial
	pigment.set_shader_parameter("tab_stir", 1.0)
	_tab_motion = create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tab_motion.tween_property(group, "modulate:a", 1.0, 0.20)
	_tab_motion.tween_method(func(weight: float): pigment.set_shader_parameter("tab_stir", weight), 1.0, 0.0, 0.45)


func switch(group: Container, label: String, key: String, enabled: bool) -> void:
	var toggle := CheckButton.new()
	toggle.text = label
	toggle.button_pressed = enabled
	toggle.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var t_icons := _toggle_icons()
	toggle.add_theme_icon_override("unchecked", t_icons[0])
	toggle.add_theme_icon_override("checked", t_icons[1])
	toggle.add_theme_icon_override("unchecked_disabled", t_icons[0])
	toggle.add_theme_icon_override("checked_disabled", t_icons[1])
	toggle.add_theme_font_override("font", BODY_FONT)
	toggle.add_theme_font_size_override("font_size", 24)
	toggle.add_theme_color_override("font_color", BODY_INK)
	toggle.add_theme_color_override("font_hover_color", INK)
	toggle.add_theme_color_override("font_focus_color", INK)
	toggle.add_theme_color_override("font_pressed_color", INK)
	toggle.add_theme_stylebox_override("normal", brush("button", "normal"))
	toggle.add_theme_stylebox_override("hover", brush("selected", "hover"))
	toggle.add_theme_stylebox_override("pressed", brush("selected", "pressed"))
	toggle.add_theme_constant_override("align_to_largest_stylebox", 0)
	toggle.add_theme_stylebox_override("hover_pressed", brush("selected", "pressed"))
	toggle.add_theme_stylebox_override("focus", brush("focus", "focus"))
	toggle.mouse_entered.connect(func():
		if not toggle.has_focus():
			toggle.grab_focus())
	_bind_setting_control(toggle)
	toggle.toggled.connect(func(v: bool):
		if key == "reduced_motion":
			animate = not v
			(paint.material as ShaderMaterial).set_shader_parameter("motion", float(animate))
			if _clock_mat != null:
				_clock_mat.set_shader_parameter("motion", float(animate))
		requested.emit(key, v))
	group.add_child(toggle)


func _bind_setting_control(control: Control) -> void:
	control.add_to_group("ui_sound_manual")
	control.mouse_entered.connect(func():
		if control.focus_mode != Control.FOCUS_NONE:
			control.grab_focus())
	control.focus_entered.connect(func(): get_node("/root/GameSfx").play("home_hover"))
	if control is BaseButton:
		(control as BaseButton).pressed.connect(func(): get_node("/root/GameSfx").play("home_hover"))


func add_button(parent: Container, item: Dictionary) -> void:
	var target_parent := section("存档") if (item.command == "clear" and tabs != null) else parent
	var before_count := target_parent.get_child_count()
	super.add_button(target_parent, item)
	if target_parent.get_child_count() > before_count:
		var btn := target_parent.get_child(target_parent.get_child_count() - 1) as Button
		if btn != null:
			btn.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			btn.add_theme_font_override("font", BODY_FONT)
			btn.add_theme_font_size_override("font_size", 24)
			if tabs != null:
				btn.add_to_group("ui_sound_manual")
				btn.pressed.connect(func(): get_node("/root/GameSfx").play("home_hover"))
			btn.mouse_entered.connect(func():
				if not btn.disabled and not btn.has_focus():
					btn.grab_focus())
			btn.focus_entered.connect(func():
				if is_inside_tree() and btn.is_visible_in_tree():
					get_node("/root/GameSfx").play("home_hover"))


func fit_paint() -> void:
	paint.size = panel.size * Vector2(1.28, 1.36)
	paint.global_position = panel.global_position - (paint.size - panel.size) * 0.5


func leave_echo(host: Node) -> void:
	if not animate or paint == null:
		return
	var undercoat := paint.duplicate() as TextureRect
	undercoat.material = paint.material.duplicate()
	host.add_child(undercoat)
	undercoat.z_index = 7
	undercoat.global_position = paint.global_position
	var ink := undercoat.material as ShaderMaterial
	var departure := undercoat.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	var coverage := float(ink.get_shader_parameter("sweep"))
	departure.tween_method(func(v: float): ink.set_shader_parameter("sweep", v), coverage, 0.0, 0.21).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	departure.tween_callback(undercoat.queue_free)

	var echo := TextureRect.new()
	echo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	echo.texture = ECHO_TEX
	echo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	echo.z_index = 8
	host.add_child(echo)
	echo.size = paint.size
	echo.global_position = paint.global_position
	echo.pivot_offset = echo.size * 0.5
	echo.modulate = Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.16 * coverage)
	var fade := echo.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel()
	fade.tween_property(echo, "scale", Vector2(1.028, 1.036), 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	fade.tween_property(echo, "modulate:a", 0.0, 0.18)
	fade.chain().tween_callback(echo.queue_free)


func brush(kind: String, state := "normal") -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	const TEXTURES := {
		"button": preload("res://frontend/assets/painted_menu/button.png"),
		"selected": preload("res://frontend/assets/painted_menu/selected.png"),
		"focus": preload("res://frontend/assets/painted_menu/focus.png"),
	}
	box.texture = TEXTURES[kind]
	match state:
		"focus":
			box.modulate_color = Color(ACCENT.r, ACCENT.g, ACCENT.b, 0.88)
		"pressed":
			box.modulate_color = Color(0.70, 0.95, 0.90, 1.0)
		"hover":
			box.modulate_color = Color(0.82, 1.04, 1.08, 0.90)
		"disabled":
			box.modulate_color = Color(0.70, 0.80, 0.85, 0.32)
		_:
			box.modulate_color = Color(0.76, 0.88, 0.94, 0.62)
	for side in [SIDE_LEFT, SIDE_RIGHT]:
		box.set_texture_margin(side, 18)
		box.set_content_margin(side, 18)
	for side in [SIDE_TOP, SIDE_BOTTOM]:
		box.set_texture_margin(side, 7)
		box.set_content_margin(side, 7)
	if state == "pressed":
		box.content_margin_top = 9
		box.content_margin_bottom = 5
	return box
