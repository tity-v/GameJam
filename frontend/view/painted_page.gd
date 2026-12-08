extends "res://frontend/view/page.gd"
## 手绘菜单页（暂停 / 设置 / 结算 / 通关共用）。

const BODY_FONT = preload("res://frontend/db/ui_font.tres")
const BRUSH_FONT = preload("res://frontend/db/ui_font.tres")
const NUM_FONT = preload("res://frontend/assets/fusion-pixel-12px-monospaced-latin.otf")
const BACKDROP_TEX = preload("res://frontend/assets/floor_directory_background.png")
const PANEL_TEX = preload("res://frontend/assets/painted_menu/panel.png")
const STROKE_TEX = preload("res://frontend/assets/painted_menu/stroke_order.png")
const ECHO_TEX = preload("res://frontend/assets/painted_menu/echo.png")
const PAINT_SHADER = preload("res://frontend/view/menu_paint.gdshader")
const CLOCK_SHADER = preload("res://frontend/view/clock_paint.gdshader")
const CLOCK_CASE_TEX = preload("res://frontend/assets/ui_settings_gauge.png")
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
var _clock_data: Dictionary = {}
var _clock_mat: ShaderMaterial
var _clock_root: Control
var _is_ending_page := false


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
	_clock_data = raw_clock if raw_clock is Dictionary else {}
	var is_overlay: bool = model.get("overlay", false)
	_is_ending_page = model.get("page", "") == "finished"
	var parent_model := model.duplicate()
	parent_model.overlay = true
	super.present(parent_model)
	scrim.color = Color(0.025, 0.036, 0.052, 0.62) if is_overlay else Color(0.025, 0.036, 0.052, 0.14)
	if _is_ending_page:
		# 片尾标题保持一行，避免 “Self” 被挤到下一行。
		heading.autowrap_mode = TextServer.AUTOWRAP_OFF
		_present_ending_credits()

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
		entry.tween_method(func(v: float): pigment.set_shader_parameter("sweep", v), 0.0, 1.0, 0.15).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		entry.tween_property(panel, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
func _draw_panel_edges() -> void:
	pass


func _present_ending_credits() -> void:
	var rail := Control.new()
	rail.name = "EndingCredits"
	rail.position = Vector2(748, 112)
	rail.size = Vector2(440, 420)
	rail.z_index = 4
	rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rail)

	var blocks := [
		{"title": "制作", "body": "策划：tity、郦道元"},
		{"title": "制作", "body": "程序：懒虫 Eternity"},
		{"title": "设计", "body": "游戏设计：tity"},
		{"title": "设计", "body": "关卡设计：懒虫 Eternity、郦道元"},
		{"title": "内容", "body": "美术：mintio"},
		{"title": "内容", "body": "剧情 / 文案：mintio"},
		{"title": "音乐版权", "body": "《悲しみ》— 浜貞（はまさだ） / 音々亭（Nenetei）"},
		{"title": "音乐版权", "body": "《Reverie》— Scott Buckley / CC BY 4.0"},
		{"title": "音乐版权", "body": "《Hiraeth》— Scott Buckley / CC BY 4.0"},
		{"title": "音乐版权", "body": "《A Kind Of Hope》— Scott Buckley / CC BY 4.0"},
		{"title": "音乐版权", "body": "《Dreams Become Real》— Scott Buckley / CC BY 4.0"},
		{"title": "音乐版权", "body": "《宇宙の方舟》— 真島こころ / Pocket Sound"},
		{"title": "音乐版权", "body": "《Bells and Strings》— tcarisland / Francis Lee Music / CC BY 4.0"},
		{"title": "音乐版权", "body": "《Dark Forest Theme》— cynicmusic / CC0 / OpenGameArt.org"},
		{"title": "音乐版权", "body": "《Cinematic Calm》— cynicmusic / CC0 / OpenGameArt.org"},
		{"title": "音乐版权", "body": "《I know your dream》— D’elf（T. Takahashi）"},
		{"title": "音效版权", "body": "Mixkit Sound Effects"},
		{"title": "音效版权", "body": "SFXMint"},
		{"title": "其他素材", "body": "Fusion Pixel Font、Noto Sans SC"},
		{"title": "其他素材", "body": "SIL Open Font License 1.1"},
		{"title": "", "body": "感谢你走到这里"},
	]

	var timeline := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	var y := 0.0
	for index in blocks.size():
		var item: Dictionary = blocks[index]
		var group := VBoxContainer.new()
		group.position = Vector2(0, 170)
		group.size = Vector2(440, 80)
		group.mouse_filter = Control.MOUSE_FILTER_IGNORE
		group.modulate.a = 0.0
		group.alignment = BoxContainer.ALIGNMENT_CENTER
		group.add_theme_constant_override("separation", 8)
		rail.add_child(group)

		var title := Label.new()
		title.text = str(item.title)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.add_theme_font_override("font", BODY_FONT)
		title.add_theme_font_size_override("font_size", 16)
		title.add_theme_color_override("font_color", Color(INK, 0.84))
		title.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		title.visible = not title.text.is_empty()
		group.add_child(title)

		var body := Label.new()
		body.text = str(item.body)
		body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_theme_font_override("font", BODY_FONT)
		body.add_theme_font_size_override("font_size", 20 if title.text.is_empty() else 17)
		body.add_theme_color_override("font_color", Color(ACCENT, 0.96) if title.text.is_empty() else Color(DIM, 0.96))
		body.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		group.add_child(body)

		if animate:
			timeline.tween_interval(0.24 if index == 0 else 0.18)
			timeline.tween_property(group, "modulate:a", 1.0, 0.48).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			timeline.tween_interval(0.86 if index < blocks.size() - 1 else 0.70)
			timeline.tween_property(group, "modulate:a", 0.0, 0.42).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
			timeline.tween_callback(group.queue_free)
		else:
			group.position.y = y
			group.modulate.a = 1.0
			y += 42.0

	if animate:
		timeline.tween_callback(_show_ending_illustration)
	else:
		_show_ending_illustration()


func _show_ending_illustration() -> void:
	if not is_inside_tree():
		return
	_is_ending_page = false
	super._present_illustration()


func _present_illustration() -> void:
	if _is_ending_page:
		return
	if not _clock_data.is_empty():
		_present_clock(_clock_data)
		return
	super._present_illustration()

func _present_clock(clock: Dictionary) -> void:
	var hours: float = float(clock.get("hours", 9.0))
	var time_text: String = str(clock.get("time_text", "09:00"))
	var caption_text: String = str(clock.get("caption", ""))
	var raw_tint: Variant = clock.get("tint", ACCENT)
	var tint: Color = raw_tint if raw_tint is Color else ACCENT

	var root_box := CenterContainer.new()
	root_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_box.anchor_left = 0.635
	root_box.anchor_right = 0.985
	root_box.anchor_top = 0.05
	root_box.anchor_bottom = 0.95
	add_child(root_box)
	move_child(root_box, $Center.get_index())
	_clock_root = root_box

	const CASE_SIZE := 560.0
	const DIAL_SIZE := 270.0
	var stage := Control.new()
	stage.custom_minimum_size = Vector2(CASE_SIZE, CASE_SIZE)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_box.add_child(stage)

	var case_rect := TextureRect.new()
	case_rect.texture = CLOCK_CASE_TEX
	case_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	case_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	case_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	case_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	case_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	case_rect.modulate = Color(0.92, 0.96, 0.97, 0.96)
	stage.add_child(case_rect)

	var dial_center := Vector2(CASE_SIZE * 0.50, CASE_SIZE * 0.3046)
	var dial_wrap := Control.new()
	dial_wrap.position = (dial_center - Vector2(DIAL_SIZE * 0.5, DIAL_SIZE * 0.5)).round()
	dial_wrap.size = Vector2(DIAL_SIZE, DIAL_SIZE)
	dial_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.add_child(dial_wrap)

	var dial := ColorRect.new()
	dial.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dial_wrap.add_child(dial)

	var mat := ShaderMaterial.new()
	mat.shader = CLOCK_SHADER
	mat.set_shader_parameter("alpha", 0.98)
	mat.set_shader_parameter("motion", float(animate))
	mat.set_shader_parameter("accent_tint", Vector3(tint.r, tint.g, tint.b))
	mat.set_shader_parameter("arrive_ripple", 0.0)
	dial.material = mat
	_clock_mat = mat

	var marks := [
		{"text": "12", "dir": Vector2(0.0, -1.0)},
		{"text": "3", "dir": Vector2(1.0, 0.0)},
		{"text": "6", "dir": Vector2(0.0, 1.0)},
		{"text": "9", "dir": Vector2(-1.0, 0.0)},
	]
	var local_center := Vector2(DIAL_SIZE * 0.5, DIAL_SIZE * 0.5)
	var mark_r: float = DIAL_SIZE * 0.205
	for item: Dictionary in marks:
		var lbl := Label.new()
		lbl.text = str(item["text"])
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		lbl.add_theme_font_override("font", NUM_FONT)
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", Color(INK.r, INK.g, INK.b, 0.62))
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.size = Vector2(22.0, 14.0)
		var dir: Vector2 = item["dir"]
		lbl.position = (local_center + dir * mark_r - lbl.size * 0.5).round()
		dial_wrap.add_child(lbl)

	var plaque_box := VBoxContainer.new()
	plaque_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque_box.alignment = BoxContainer.ALIGNMENT_CENTER
	plaque_box.add_theme_constant_override("separation", 3)
	plaque_box.position = Vector2(CASE_SIZE * (424.0 / 1254.0), CASE_SIZE * (696.0 / 1254.0)).round()
	plaque_box.size = Vector2(CASE_SIZE * (406.0 / 1254.0), CASE_SIZE * (192.0 / 1254.0)).round()
	stage.add_child(plaque_box)

	var time_lbl := Label.new()
	time_lbl.text = time_text
	time_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	time_lbl.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	time_lbl.add_theme_font_override("font", NUM_FONT)
	time_lbl.add_theme_font_size_override("font_size", 32)
	time_lbl.add_theme_color_override("font_color", INK)
	time_lbl.add_theme_color_override("font_shadow_color", Color(0.04, 0.07, 0.09, 0.90))
	time_lbl.add_theme_constant_override("shadow_offset_x", 1)
	time_lbl.add_theme_constant_override("shadow_offset_y", 2)
	time_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plaque_box.add_child(time_lbl)

	var cap_lbl := Label.new()
	cap_lbl.text = caption_text
	cap_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap_lbl.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	cap_lbl.add_theme_font_override("font", BODY_FONT)
	cap_lbl.add_theme_font_size_override("font_size", 20)
	cap_lbl.add_theme_color_override("font_color", tint.lerp(INK, 0.42))
	cap_lbl.add_theme_color_override("font_shadow_color", Color(0.04, 0.07, 0.09, 0.85))
	cap_lbl.add_theme_constant_override("shadow_offset_x", 1)
	cap_lbl.add_theme_constant_override("shadow_offset_y", 1)
	cap_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	plaque_box.add_child(cap_lbl)

	var set_cur_hands := func(h_cur: float) -> void:
		mat.set_shader_parameter("hour_angle", -PI * 0.5 + (h_cur / 12.0) * TAU)
		mat.set_shader_parameter("minute_angle", -PI * 0.5 + h_cur * TAU)
	var set_trail_hands := func(h_trail: float) -> void:
		mat.set_shader_parameter("trail_hour_angle", -PI * 0.5 + (h_trail / 12.0) * TAU)
		mat.set_shader_parameter("trail_minute_angle", -PI * 0.5 + h_trail * TAU)

	if not animate:
		mat.set_shader_parameter("sweep", 1.0)
		set_cur_hands.call(hours)
		set_trail_hands.call(hours)
		return

	var start_hour: float = hours - 0.35
	mat.set_shader_parameter("sweep", 0.0)
	set_cur_hands.call(start_hour)
	set_trail_hands.call(start_hour)
	stage.modulate.a = 0.0
	plaque_box.modulate.a = 0.0
	var tw := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel(true)
	tw.tween_property(stage, "modulate:a", 1.0, 0.22).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_method(func(v: float): mat.set_shader_parameter("sweep", v), 0.0, 1.0, 0.26).set_delay(0.04).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_method(set_cur_hands, start_hour, hours, 0.32).set_delay(0.06).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw.tween_method(set_trail_hands, start_hour, hours, 0.30).set_delay(0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(plaque_box, "modulate:a", 1.0, 0.22).set_delay(0.08).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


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
	tabs.tab_changed.connect(func(_index: int): get_node("/root/GameSfx").play("home_hover"))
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
	switch(controls, "进入关卡时暂停", "start_paused", model.start_paused)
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
	departure.tween_method(func(v: float): ink.set_shader_parameter("sweep", v), coverage, 0.0, 0.10).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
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
