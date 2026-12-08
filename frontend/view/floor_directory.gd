extends "res://frontend/view/page.gd"

const FONT = preload("res://frontend/db/ui_font.tres")
const TITLE_FONT = preload("res://frontend/db/ui_font.tres")
const NUMBER_FONT = preload("res://frontend/assets/fusion-pixel-12px-monospaced-latin.otf")
const BACKGROUND = preload("res://frontend/assets/floor_directory_background.png")
const DOOR_DONE = preload("res://frontend/assets/floor_door_done.png")
const DOOR_READY = preload("res://frontend/assets/floor_door_ready.png")
const INK := Color("#dce5e6")
const DIM := Color("#8b9da4")
const ECHO := Color("#89c2bb")
const RULE := Color("#3a5059")
const PARALLAX_MARGIN := Vector2(10.0, 7.0)
const PARALLAX_RANGE := Vector2(1.5, 1.0)

var _floors: Array[Dictionary] = []
var _floor_buttons: Array[Button] = []
var _doors: Array[Button] = []
var _page := "levels"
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
var _entering := false


func present(model: Dictionary) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_page = str(model.get("page", "levels"))
	_reduced_motion = model.get("reduced_motion", false)
	$Center.hide()
	scrim.hide()
	_floors.assign(model.directory)
	_recent = model.recent_room
	var title := _label("楼层目录", Vector2(89, 102), 48, INK)
	title.add_theme_font_override("font", TITLE_FONT)
	title.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	title.add_theme_color_override("font_shadow_color", Color("#3c6266"))
	title.add_theme_constant_override("shadow_offset_x", 2)
	title.add_theme_constant_override("shadow_offset_y", 2)
	_empty_hint = _label("", Vector2(424, 447), 24, DIM)
	_empty_hint.size.x = 700
	_empty_hint.visible = false
	_door_root = Control.new()
	_door_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_door_root)
	notice.reparent(self, false)
	notice.position = Vector2(424, 556)
	notice.size.x = 700
	notice.add_theme_font_override("font", FONT)
	notice.add_theme_font_size_override("font_size", 12)
	notice.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	set_notice(model.get("notice", ""))
	_back = _button("返回", Rect2(90, 595, 122, 38))
	_back.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_back.draw.connect(func():
		if _back.has_focus():
			_back.draw_rect(Rect2(0, 36, 40, 1), ECHO))
	_back.pressed.connect(func(): requested.emit("go_back", null))
	for index in _floors.size():
		var floor_data := _floors[index]
		var row := _button(floor_data.name, Rect2(90, 204 + index * 60, 260, 46))
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.disabled = floor_data.locked
		_floor_buttons.append(row)
		var progress := _label(floor_data.progress, Vector2(304, 219 + index * 60), 12, Color("#a6b8be"))
		progress.add_theme_font_override("font", NUMBER_FONT)
		progress.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if row.disabled:
			var status := _label(floor_data.locked_label, Vector2(347, 217 + index * 60), 13, DIM)
			status.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.focus_entered.connect(func(): _preselect_floor(index))
		row.mouse_entered.connect(func():
			if not row.disabled and not row.has_focus():
				row.grab_focus())
		row.pressed.connect(func():
			requested.emit("chapter", index))
	if _floor_buttons.is_empty():
		first_button = _back
	else:
		var initial := clampi(model.selected_floor, 0, _floor_buttons.size() - 1)
		_marker_y = 220.0 + initial * 60.0
		_preselect_floor(initial)
		if _page == "chapter":
			_show_floor(initial)
		else:
			_show_floor(0)
		first_button = _floor_buttons[initial] if not _floor_buttons[initial].disabled else _back
		if _page == "chapter":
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
		var next_bg := _bg_offset.lerp(target, 1.0 - exp(-delta * 2.2))
		if next_bg.distance_squared_to(_bg_offset) > 0.0004:
			_bg_offset = next_bg
			dirty = true
	if _selected >= 0:
		var target_y := 220.0 + _selected * 60.0
		var next_y := lerpf(_marker_y, target_y, 1.0 - exp(-delta * 44.0))
		if absf(next_y - _marker_y) > 0.05:
			_marker_y = next_y
			dirty = true
	for door in _doors:
		if not is_instance_valid(door):
			continue
		var cur: float = door.get_meta("hover_t", 0.0)
		var goal := 1.0 if door.has_focus() else 0.0
		if absf(cur - goal) > 0.005:
			door.set_meta("hover_t", lerpf(cur, goal, 1.0 - exp(-delta * 36.0)))
			door.queue_redraw()
	if dirty:
		queue_redraw()


func _label(value: String, at: Vector2, font_size: int, color: Color) -> Label:
	var item := Label.new()
	item.text = value
	item.position = at
	item.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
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
	item.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	item.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	item.add_theme_font_override("font", FONT)
	item.add_theme_font_size_override("font_size", 24)
	item.add_theme_color_override("font_color", DIM)
	item.add_theme_color_override("font_focus_color", INK)
	item.add_theme_color_override("font_hover_color", INK)
	for state in ["normal", "focus", "hover", "pressed", "disabled"]:
		item.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	item.add_to_group("ui_sound_manual")
	add_child(item)
	item.pressed.connect(func(): get_node("/root/GameSfx").play("home_hover"))
	item.focus_entered.connect(func():
		if _allow_sfx:
			get_node("/root/GameSfx").play("home_hover")
		item.queue_redraw())
	item.focus_exited.connect(item.queue_redraw)
	item.button_down.connect(item.queue_redraw)
	item.button_up.connect(item.queue_redraw)
	return item


func _show_floor(index: int) -> void:
	if _entering:
		return
	_preselect_floor(index)
	for row in _floor_buttons:
		row.focus_neighbor_right = NodePath()
	for door in _doors:
		_door_root.remove_child(door)
		door.queue_free()
	_doors.clear()
	_empty_hint.visible = false
	var rooms: Array = _floors[index].rooms
	var two_rows := rooms.size() > 5
	var button_height := 124 if two_rows else 228
	var top_y := 194.0 if two_rows else 212.0
	var row_step := 132.0
	for slot in rooms.size():
		var room: Dictionary = rooms[slot]
		var column := slot % 5
		@warning_ignore("integer_division")
		var row := slot / 5
		var door := _button("%02d" % room.number, Rect2(424.0 + column * 144.0, top_y + row * row_step, 118.0, button_height))
		door.reparent(_door_root, false)
		door.disabled = room.disabled
		door.tooltip_text = room.status
		door.add_theme_font_override("font", NUMBER_FONT)
		door.add_theme_font_size_override("font_size", 24)
		var number_style := StyleBoxEmpty.new()
		number_style.content_margin_top = 114 if two_rows else 202
		for state in ["normal", "focus", "hover", "pressed", "disabled"]:
			door.add_theme_stylebox_override(state, number_style)
		if door.disabled or room.state == "skipped":
			var status := Label.new()
			status.text = room.status
			status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			status.position = Vector2(0.0, button_height + 1.0)
			status.size.x = door.size.x
			status.mouse_filter = Control.MOUSE_FILTER_IGNORE
			status.add_theme_font_override("font", FONT)
			status.add_theme_font_size_override("font_size", 16)
			status.add_theme_color_override("font_color", DIM)
			door.add_child(status)
		door.set_meta("room_index", room.index)
		door.set_meta("hover_t", 0.0)
		door.set_meta("is_opening", false)
		door.set_meta("opening_t", 0.0)
		door.draw.connect(func(): _draw_door(door, room.done))
		door.mouse_entered.connect(func():
			if not _entering and not door.disabled and not door.has_focus():
				door.grab_focus())
		door.pressed.connect(func():
			if _entering:
				return
			_entering = true
			get_node("/root/GameSfx").play("home_chosen")
			door.set_meta("is_opening", true)
			if _reduced_motion or DisplayServer.get_name() == "headless":
				door.set_meta("opening_t", 1.0)
				door.queue_redraw()
				requested.emit("choose", room.index)
				return
			var open_tw := door.create_tween()
			open_tw.tween_method(func(v: float):
				door.set_meta("opening_t", v)
				door.queue_redraw(), 0.0, 1.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			open_tw.tween_callback(func(): requested.emit("choose", room.index)))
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
			var delay := minf(slot * 0.012, 0.05)
			if not _reduced_motion:
				door.position.y = final_y + 4.0
				_reveal.tween_property(door, "position:y", final_y, 0.10).set_delay(delay)
			_reveal.tween_property(door, "modulate:a", 1.0, 0.10).set_delay(delay)
	var floors := _floor_buttons.filter(func(button: Button): return not button.disabled)
	var doors := _doors.filter(func(button: Button): return not button.disabled)
	for row in floors.size():
		var button: Button = floors[row]
		button.focus_neighbor_top = button.get_path_to(floors[maxi(0, row - 1)])
		button.focus_neighbor_bottom = button.get_path_to(floors[row + 1] if row + 1 < floors.size() else _back)
		if button == _floor_buttons[index] and not doors.is_empty():
			button.focus_neighbor_right = button.get_path_to(doors[0])
	_back.focus_neighbor_top = NodePath() if floors.is_empty() else _back.get_path_to(floors.back())
	for slot in doors.size():
		var door: Button = doors[slot]
		door.focus_neighbor_left = door.get_path_to(_floor_buttons[index] if slot % 5 == 0 else doors[slot - 1])
		var next := slot + 1
		door.focus_neighbor_right = door.get_path_to(doors[next] if next < doors.size() and next % 5 != 0 else door)
		door.focus_neighbor_top = door.get_path_to(doors[slot - 5] if slot >= 5 else door)
		door.focus_neighbor_bottom = door.get_path_to(doors[slot + 5] if slot + 5 < doors.size() else _back)
	queue_redraw()


func _preselect_floor(index: int) -> void:
	if index == _selected:
		return
	_selected = index
	for row in _floor_buttons:
		row.add_theme_color_override("font_color", INK if row == _floor_buttons[index] else DIM)
	queue_redraw()


func _draw_door(door: Button, done: bool) -> void:
	var hover_t: float = float(door.get_meta("hover_t", 0.0))
	var is_opening: bool = bool(door.get_meta("is_opening", false))
	var opening_t: float = float(door.get_meta("opening_t", 0.0))
	var lift := 2.0 if door.is_pressed() else -roundf(hover_t * 1.5)
	var art_size := Vector2(56, 104) if door.size.y < 160 else Vector2(98, 182)
	var art := Rect2(Vector2(roundf((door.size.x - art_size.x) / 2.0), 12.0 + lift), art_size)
	if door.disabled:
		door.draw_texture_rect(DOOR_READY, art, false, Color(0.58, 0.58, 0.58, 0.65))
		return
	var boost := 1.0 + 0.14 * hover_t
	if is_opening:
		if not done:
			door.draw_texture_rect(DOOR_READY, art, false, Color(boost, boost, boost, maxf(0.10, 1.0 - opening_t * 0.88)))
			var open_boost := boost + 0.22 * opening_t
			door.draw_texture_rect(DOOR_DONE, art, false, Color(open_boost, open_boost, open_boost, opening_t))
		else:
			var open_boost := boost + 0.28 * opening_t
			door.draw_texture_rect(DOOR_DONE, art, false, Color(open_boost, open_boost, open_boost))
	else:
		var texture := DOOR_DONE if done else DOOR_READY
		door.draw_texture_rect(texture, art, false, Color(boost, boost, boost))
	if hover_t > 0.05 or is_opening:
		var mark_alpha := 1.0 if is_opening else 0.9 * hover_t
		door.draw_rect(Rect2(art.position.x - 5.0, floorf(art.get_center().y) - 4.0, 2.5, 8.0), Color(ECHO.r, ECHO.g, ECHO.b, mark_alpha))


func _draw() -> void:
	var bg_rect := Rect2(-PARALLAX_MARGIN + _bg_offset, size + PARALLAX_MARGIN * 2.0)
	draw_texture_rect(BACKGROUND, bg_rect, false)
	draw_rect(Rect2(89, 171, 63, 2), ECHO.darkened(0.28))
	draw_rect(Rect2(159, 171, 42, 1), RULE)
	var rule_y := 442 if _doors.size() > 5 else 406
	draw_rect(Rect2(424, rule_y, 704, 1), Color(RULE, 0.56))
	if _selected >= 0:
		draw_rect(Rect2(75, _marker_y, 2.0, 14.0), ECHO)
