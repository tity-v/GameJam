extends "res://frontend/view/page.gd"

const FONT = preload("res://frontend/assets/NotoSansSC-Medium.otf")
const TITLE_FONT = preload("res://frontend/assets/LXGWMarkerGothic-Regular.ttf")
const NUMBER_FONT = preload("res://frontend/assets/fusion-pixel-12px-monospaced-latin.otf")
const BACKGROUND = preload("res://frontend/assets/floor_directory_background.png")
const DOOR_DONE = preload("res://frontend/assets/floor_door_done.png")
const DOOR_READY = preload("res://frontend/assets/floor_door_ready.png")
const INK := Color("#dce5e6")
const DIM := Color("#8b9da4")
const ECHO := Color("#89c2bb")
const RULE := Color("#3a5059")
const PARALLAX_MARGIN := Vector2(12.0, 8.0)
const PARALLAX_RANGE := Vector2(6.0, 4.0)

var _floors: Array[Dictionary] = []
var _floor_buttons: Array[Button] = []
var _doors: Array[Button] = []
var _selected := -1
var _recent := -1
var _door_root: Control
var _empty_hint: Label
var _back: Button
var _allow_sfx := false
var _reveal: Tween
var _mouse_norm := Vector2.ZERO
var _bg_offset := Vector2.ZERO
var _marker_y := 220.0
var _reduced_motion := false


func present(model: Dictionary) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_reduced_motion = model.get("reduced_motion", false)
	$Center.hide()
	scrim.hide()
	_floors.assign(model.directory)
	_recent = model.recent_room
	var title := _label("楼层目录", Vector2(89, 97), 46, INK)
	title.add_theme_font_override("font", TITLE_FONT)
	title.add_theme_color_override("font_shadow_color", Color("#3c6266"))
	title.add_theme_constant_override("shadow_offset_x", 2)
	title.add_theme_constant_override("shadow_offset_y", 2)
	_empty_hint = _label("", Vector2(424, 447), 18, DIM)
	_empty_hint.size.x = 700
	_empty_hint.visible = false
	_door_root = Control.new()
	_door_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_door_root)
	notice.reparent(self, false)
	notice.position = Vector2(424, 556)
	notice.size.x = 700
	set_notice(model.get("notice", ""))
	_back = _button("返回", Rect2(90, 595, 122, 38))
	_back.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_back.draw.connect(func():
		if _back.has_focus():
			_back.draw_rect(Rect2(0, 36, 40, 1), ECHO))
	_back.pressed.connect(func(): requested.emit("go_back", null))
	for index in _floors.size():
		var floor_data := _floors[index]
		var row := _button(floor_data.name, Rect2(90, 204 + index * 60, 245, 46))
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_floor_buttons.append(row)
		var progress := _label(floor_data.progress, Vector2(282, 217 + index * 60), 12, DIM)
		progress.add_theme_font_override("font", NUMBER_FONT)
		progress.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.focus_entered.connect(func(): _show_floor(index))
		row.mouse_entered.connect(func():
			if not row.has_focus():
				row.grab_focus())
		row.pressed.connect(func():
			if not _doors.is_empty():
				_doors[0].grab_focus())
	if _floor_buttons.is_empty():
		first_button = _back
	else:
		var initial := clampi(model.selected_floor, 0, _floor_buttons.size() - 1)
		_marker_y = 220.0 + initial * 60.0
		_show_floor(initial)
		first_button = _floor_buttons[initial]
		for door in _doors:
			if door.get_meta("room_index") == _recent:
				first_button = door
				break
	first_button.grab_focus()
	_allow_sfx = true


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
	if not is_visible_in_tree():
		return
	var dirty := false
	if not _reduced_motion:
		var target := -_mouse_norm * PARALLAX_RANGE
		var next_bg := _bg_offset.lerp(target, 1.0 - exp(-delta * 4.5))
		if next_bg.distance_squared_to(_bg_offset) > 0.0004:
			_bg_offset = next_bg
			dirty = true
	if _selected >= 0:
		var target_y := 220.0 + _selected * 60.0
		var next_y := lerpf(_marker_y, target_y, 1.0 - exp(-delta * 14.0))
		if absf(next_y - _marker_y) > 0.05:
			_marker_y = next_y
			dirty = true
	for door in _doors:
		if not is_instance_valid(door):
			continue
		var cur: float = door.get_meta("hover_t", 0.0)
		var goal := 1.0 if door.has_focus() else 0.0
		if absf(cur - goal) > 0.005:
			door.set_meta("hover_t", lerpf(cur, goal, 1.0 - exp(-delta * 12.0)))
			door.queue_redraw()
	if dirty:
		queue_redraw()


func _label(value: String, at: Vector2, font_size: int, color: Color) -> Label:
	var item := Label.new()
	item.text = value
	item.position = at
	item.add_theme_font_override("font", FONT)
	item.add_theme_font_size_override("font_size", font_size)
	item.add_theme_color_override("font_color", color)
	add_child(item)
	return item


func _button(value: String, area: Rect2) -> Button:
	var item := Button.new()
	item.text = value
	item.position = area.position
	item.size = area.size
	item.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	item.add_theme_font_override("font", FONT)
	item.add_theme_font_size_override("font_size", 19)
	item.add_theme_color_override("font_color", DIM)
	item.add_theme_color_override("font_focus_color", INK)
	item.add_theme_color_override("font_hover_color", INK)
	for state in ["normal", "focus", "hover", "pressed"]:
		item.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	add_child(item)
	item.focus_entered.connect(func():
		if _allow_sfx:
			get_node("/root/GameSfx").play("home_hover")
		item.queue_redraw())
	item.focus_exited.connect(item.queue_redraw)
	return item


func _show_floor(index: int) -> void:
	if index == _selected:
		return
	_selected = index
	for row in _floor_buttons:
		row.add_theme_color_override("font_color", INK if row == _floor_buttons[index] else DIM)
		row.focus_neighbor_right = NodePath()
	for door in _doors:
		_door_root.remove_child(door)
		door.queue_free()
	_doors.clear()
	_empty_hint.visible = false
	var rooms: Array = _floors[index].rooms
	var two_rows := rooms.size() > 5
	var button_height := 110 if two_rows else 191
	for slot in rooms.size():
		var room: Dictionary = rooms[slot]
		var column := slot % 5
		@warning_ignore("integer_division")
		var row := slot / 5
		var door := _button("%02d" % room.number, Rect2(425 + column * 137, 222 + row * 112, 104, button_height))
		door.reparent(_door_root, false)
		door.add_theme_font_override("font", NUMBER_FONT)
		door.add_theme_font_size_override("font_size", 24)
		var number_style := StyleBoxEmpty.new()
		number_style.content_margin_top = 83 if two_rows else 150
		for state in ["normal", "focus", "hover", "pressed"]:
			door.add_theme_stylebox_override(state, number_style)
		door.set_meta("room_index", room.index)
		door.set_meta("hover_t", 0.0)
		door.draw.connect(func(): _draw_door(door, room.done))
		door.mouse_entered.connect(func():
			if not door.has_focus():
				door.grab_focus())
		door.pressed.connect(func():
			get_node("/root/GameSfx").play("home_chosen")
			requested.emit("choose", room.index))
		_doors.append(door)
	if rooms.is_empty():
		_empty_hint.text = "尚无可进入的房间"
		_empty_hint.visible = true
	else:
		if _reveal != null:
			_reveal.kill()
		_reveal = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		for slot in _doors.size():
			var door := _doors[slot]
			door.modulate.a = 0.35
			var final_y := door.position.y
			var delay := minf(slot * 0.025, 0.12)
			if not _reduced_motion:
				door.position.y = final_y + 4.0
				_reveal.tween_property(door, "position:y", final_y, 0.18).set_delay(delay)
			_reveal.tween_property(door, "modulate:a", 1.0, 0.18).set_delay(delay)
	for row in _floor_buttons.size():
		var button := _floor_buttons[row]
		button.focus_neighbor_top = button.get_path_to(_floor_buttons[maxi(0, row - 1)])
		button.focus_neighbor_bottom = button.get_path_to(_floor_buttons[row + 1] if row + 1 < _floor_buttons.size() else _back)
		if row == index and not _doors.is_empty():
			button.focus_neighbor_right = button.get_path_to(_doors[0])
	_back.focus_neighbor_top = _back.get_path_to(_floor_buttons.back())
	for slot in _doors.size():
		var door := _doors[slot]
		door.focus_neighbor_left = door.get_path_to(_floor_buttons[index] if slot % 5 == 0 else _doors[slot - 1])
		var next := slot + 1
		door.focus_neighbor_right = door.get_path_to(_doors[next] if next < _doors.size() and next % 5 != 0 else door)
		door.focus_neighbor_top = door.get_path_to(_doors[slot - 5] if slot >= 5 else door)
		door.focus_neighbor_bottom = door.get_path_to(_doors[slot + 5] if slot + 5 < _doors.size() else _back)
	queue_redraw()


func _draw_door(door: Button, done: bool) -> void:
	var texture := DOOR_DONE if done else DOOR_READY
	var hover_t: float = door.get_meta("hover_t", 0.0)
	var lift := -1.5 * hover_t
	var art_size := Vector2(41, 76) if door.size.y < 150 else Vector2(76, 141)
	var art := Rect2(Vector2(roundf((door.size.x - art_size.x) / 2.0), 7.0 + lift), art_size)
	if hover_t > 0.04:
		door.draw_rect(art.grow(2.0), Color(ECHO.r, ECHO.g, ECHO.b, 0.08 * hover_t))
	var boost := 1.0 + 0.14 * hover_t
	door.draw_texture_rect(texture, art, false, Color(boost, boost, boost))
	if hover_t > 0.05:
		door.draw_rect(Rect2(art.position.x - 9.0, floorf(art.get_center().y) - 3.0, 2.5, 6.0), Color(ECHO.r, ECHO.g, ECHO.b, 0.9 * hover_t))


func _draw() -> void:
	var bg_rect := Rect2(-PARALLAX_MARGIN + _bg_offset, size + PARALLAX_MARGIN * 2.0)
	draw_texture_rect(BACKGROUND, bg_rect, false)
	draw_rect(Rect2(89, 171, 63, 2), ECHO.darkened(0.28))
	draw_rect(Rect2(159, 171, 42, 1), RULE)
	var rule_y := 462 if _doors.size() > 5 else 418
	draw_rect(Rect2(424, rule_y, 711, 1), Color(RULE, 0.56))
	if _selected >= 0:
		draw_rect(Rect2(75, _marker_y, 2.0, 14.0), ECHO)
