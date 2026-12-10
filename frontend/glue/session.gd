extends CanvasLayer

const Portal = preload("res://scripts/level_exit.gd")
const Flow = preload("res://frontend/systems/flow.gd")
const Store = preload("res://frontend/glue/store.gd")
const DEFAULT_CATALOG = preload("res://frontend/db/catalog.tres")
const THEME = preload("res://frontend/db/pixel_theme.tres")
const TransitionOverlay = preload("res://frontend/view/transition_overlay.gd")
const ConfirmDialogView = preload("res://frontend/view/confirm_dialog.gd")
const ChapterTower = preload("res://frontend/view/chapter_tower.gd")
const TowerAmbience = preload("res://frontend/view/chapter_tower_ambience.gd")
const GameMusicScript = preload("res://scripts/game_music.gd")
const PlayerScript = preload("res://scripts/player.gd")
## 转场时长。0.24s 是实测「被读成有意设计」的下限（<0.15s 等于没发生）。
const SLIDE_TIME := 0.24
## 切黑半程时长：黑出 0.10 + 黑入 0.10。
const CUT_FADE := 0.10
const MUSIC_BLACK_HOLD := 0.28
const MUSIC_BLACK_HOLD_REDUCED := 0.16
## 第一章第一关作为首次进入的建立镜头，黑幕停留更久再揭开。
const FIRST_ROOM_BLACK_HOLD := 3.0
const FIRST_ROOM_BLACK_HOLD_REDUCED := 1.8
const FIRST_ROOM_FADE_IN := 1.8
const FIRST_ROOM_FADE_IN_REDUCED := 0.9
const CUT_MASK := Color(0.043, 0.055, 0.078, 1.0)
const EPILOGUE_MASK := Color(0.95, 0.97, 0.99, 1.0)
const EPILOGUE_FADE_IN := 0.90
const EPILOGUE_WHITE_HOLD_BEFORE := 0.95
const EPILOGUE_WHITE_HOLD_AFTER := 0.45
const EPILOGUE_FADE_OUT := 1.30
const CHAPTER_TINTS := [Color("#9fd4cb"), Color("#86c9f5"), Color("#eab870"), Color("#f4b876")]
const CHAPTER_HOURS := [9.0, 22.0, 2.0, 4.5]
const PAGES := {
	"home": preload("res://frontend/view/home.tscn"),
	"levels": preload("res://frontend/view/chapter_tower.tscn"),
	"chapter": preload("res://frontend/view/chapter_tower.tscn"),
	"pause": preload("res://frontend/view/pause.tscn"),
	"settings": preload("res://frontend/view/settings.tscn"),
	"result": preload("res://frontend/view/result.tscn"),
	"finished": preload("res://frontend/view/finished.tscn"),
}

var flow := Flow.new()
var store := Store.new()
var catalog = DEFAULT_CATALOG
var copy: Dictionary = {}
var settings := {"volume": 100.0, "music_volume": 100.0, "sfx_volume": 100.0, "muted": false, "fullscreen": false, "reduced_motion": false, "vsync": true}
var notice := ""
var view: Control
var dialog: Control
var dialog_focus: Control
var dialog_command := ""
var pending: Array[Dictionary] = []
var target_index := -1
var target_page := ""
var switching := false
var in_epilogue := false
var _target_epilogue := false
var _pending_skip_index := -1
var _arrival_lock := 0.0
var outgoing_frame: Texture2D
var slide_direction := Vector2.RIGHT
var legacy_pause: Node
var legacy_hud: CanvasLayer
var legacy_pause_mode: ProcessMode
var legacy_hud_visible := true
var owns_pause := false
## HUD 第四章开场序列接管暂停期间为 true：比玩家 ESC 暂停高一级，
## 玩家解除不掉，序列播完由 HUD 调 lock_intro(false) 放行。
var intro_locked := false
var _intro_paused := false
var _tower_ambience: TowerAmbience
const DEVELOPER_CODE := [KEY_UP, KEY_UP, KEY_DOWN, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_LEFT, KEY_RIGHT, KEY_B, KEY_A, KEY_B, KEY_A]
var _developer_code_step := 0

func start(_entry: Node) -> void:
	name = "Frontend"
	add_to_group("frontend")
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	copy = preload("res://frontend/db/copy.tres").strings
	if not flow.setup(catalog.levels):
		notice = tr_copy("catalog_failed")
	flow.unlock_all = catalog.preview_unlock or catalog.unlock_all_rooms
	read_progress()
	read_settings()
	legacy_pause = get_node_or_null(catalog.legacy_pause)
	legacy_hud = get_node_or_null(catalog.legacy_hud) as CanvasLayer
	if legacy_pause != null:
		legacy_pause_mode = legacy_pause.process_mode
		legacy_pause.process_mode = Node.PROCESS_MODE_DISABLED
	if legacy_hud != null:
		legacy_hud_visible = legacy_hud.visible
	get_tree().scene_changed.connect(scene_arrived)
	dialog = ConfirmDialogView.new()
	dialog.title = tr_copy("confirm")
	dialog.ok_button_text = tr_copy("confirm")
	dialog.cancel_button_text = tr_copy("cancel")
	dialog.confirmed.connect(func(): request(dialog_command))
	dialog.visibility_changed.connect(restore_dialog_focus)
	add_child(dialog)
	_tower_ambience = TowerAmbience.new()
	add_child(_tower_ambience)
	redraw()

func _exit_tree() -> void:
	if intro_locked:
		intro_locked = false
	if _intro_paused and get_tree() != null:
		get_tree().paused = false
		_intro_paused = false
	if owns_pause and get_tree() != null:
		get_tree().paused = false
	if is_instance_valid(legacy_pause):
		legacy_pause.process_mode = legacy_pause_mode
	if is_instance_valid(legacy_hud):
		legacy_hud.visible = legacy_hud_visible

## 开场序列专用暂停：只解自己设的那一次，不碰玩家 / 观察暂停持有的暂停。
func lock_intro(enabled: bool) -> void:
	if intro_locked == enabled:
		return
	intro_locked = enabled
	if enabled:
		if not get_tree().paused:
			get_tree().paused = true
			_intro_paused = true
	elif _intro_paused:
		get_tree().paused = false
		_intro_paused = false

func _input(event: InputEvent) -> void:
	if get_tree().has_group(&"ending_cg_active"):
		return
	var dialogue := get_node_or_null("/root/Dialogue")
	if dialogue != null and dialogue.is_open():
		return
	if get_node("/root/ObservationPause").active:
		return
	var in_transition := get_tree().has_group(&"scene_transition") or get_tree().has_group(&"room_entrance")
	if flow.page == "settings" and not switching and not in_transition and dialog != null and not dialog.visible:
		if event is InputEventKey and event.pressed and not event.echo and _enter_developer_code(event):
			get_viewport().set_input_as_handled()
			return
	if intro_locked:
		# 开场序列期间把 ESC 吞掉：既不打开暂停页，也不解除暂停。
		if event.is_action_pressed(catalog.pause_action):
			get_viewport().set_input_as_handled()
		return
	if (switching or dialog == null or dialog.visible or in_transition
			or not event.is_action_pressed(catalog.pause_action)):
		return
	if flow.page in ["game", "pause", "levels", "chapter", "settings", "result", "finished"]:
		get_viewport().set_input_as_handled()
		request("escape")

func request(command: String, value: Variant = null) -> void:
	if not switching:
		pending.append({"command": command, "value": value})

func _enter_developer_code(event: InputEventKey) -> bool:
	if flow.developer_mode:
		return false
	var key := event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if key != DEVELOPER_CODE[_developer_code_step]:
		_developer_code_step = 1 if key == DEVELOPER_CODE[0] else 0
		return false
	_developer_code_step += 1
	if _developer_code_step < DEVELOPER_CODE.size():
		return false
	_developer_code_step = 0
	flow.developer_mode = true
	if save_progress():
		_apply_developer_flight()
		notice = "开发者模式已开启"
		view.set_notice(notice)
	else:
		flow.developer_mode = false
		show_notice("save_failed")
	return true

func _apply_developer_flight() -> void:
	var room := get_tree().current_scene
	if room == null:
		return
	var player := room.get_node_or_null("Player")
	if player != null and player.get_script() == preload("res://scripts/player.gd"):
		player.developer_flight = flow.developer_mode

func _process(_delta: float) -> void:
	if dialog == null or switching or get_tree().has_group(&"ending_cg_active"):
		return
	# 检测本帧关卡事实，再处理输入请求，最后更新界面。
	var room := get_tree().current_scene
	if flow.page == "game" and is_instance_valid(room) and room.get(catalog.completion_property) == true and (flow.current >= 0 or in_epilogue):
		var old_panel := room.get_node_or_null(catalog.legacy_result_panel) as CanvasItem
		if old_panel != null:
			old_panel.hide()
		pending.clear()
		if in_epilogue:
			in_epilogue = false
			flow.page = "finished"
			redraw()
			return
		# 试玩模式（catalog.preview_unlock）下不写正式存档。
		# 这些房间是原型，通关记录会污染正式流程的解锁顺序，也会在章内列表里
		# 挂上「已完成」——那不是真的做完了，只是有人试玩了一遍。
		if not catalog.preview_unlock:
			flow.mark_complete()
			save_progress()
		if flow.current == flow.levels.size() - 1 and _ending_face_available():
			_finish_chapter(flow.levels.size())
			return
		var following := flow.current + 1
		if flow.playable(following) and flow.chapter_of(following) != flow.chapter_of(flow.current):
			_finish_chapter(following)
			return
		if flow.playable(following):
			var force_clock := _should_clock_turn(flow.current, following)
			if not force_clock and DisplayServer.get_name() != "headless" and transition_kind(flow.current, following) == "slide":
				slide_direction = slide_axis(flow.current)
				var frame := get_viewport().get_texture().get_image()
				if frame != null and not frame.is_empty():
					outgoing_frame = ImageTexture.create_from_image(frame)
			launch(following, false, true)
			if switching:
				return
			outgoing_frame = null
		if catalog.preview_unlock and flow.page == "game":
			flow.page = "finished" if flow.current == flow.levels.size() - 1 else "result"
		redraw()
	var commands := pending.duplicate()
	pending.clear()
	for item in commands:
		handle(item.command, item.value)
		if switching:
			break

func handle(command: String, value: Variant) -> void:
	match command:
		"escape":
			match flow.page:
				"game": set_page("pause")
				"pause": set_page("game")
				"settings": set_page(flow.settings_parent)
				"chapter": set_page("home")
				"levels": set_page("home")
				"result", "finished": leave("levels")
		"new_game":
			if not flow.playable(0):
				show_notice("load_failed")
			elif flow.recent != "" or not flow.completed.is_empty() or not flow.skipped.is_empty() or not flow.seen_dialogues.is_empty():
				confirm("restart_prompt", "start_confirmed")
			else:
				launch(0, false, false, true)
		"start_confirmed":
			launch(0, true, false, true)
		"continue_game":
			var recent := flow.continue_index()
			if recent == flow.levels.size() - 1 and _ending_face_available():
				flow.chapter = flow.chapter_count()
				set_page("levels")
			else:
				launch(recent)
		"chapter": open_chapter(int(value))
		"tower_face":
			var chapter := int(value)
			if flow.page in ["levels", "chapter"] and _tower_face_available(chapter):
				flow.chapter = chapter
		"choose": launch(int(value))
		"next": launch(flow.current + 1)
		"retry":
			if in_epilogue:
				launch_epilogue()
			else:
				launch(flow.current)
		"epilogue":
			if flow.page not in ["levels", "chapter"] or _ending_face_available():
				launch_epilogue()
		"resume": set_page("game")
		"open_settings":
			flow.settings_parent = flow.page
			set_page("settings")
		"recover_components":
			if flow.page == "settings" and flow.settings_parent == "pause" and flow.current >= 0:
				recover_components()
		"skip_room":
			if flow.page == "settings" and can_skip_room():
				confirm("skip_room_prompt", "skip_room_confirmed")
		"skip_room_confirmed":
			if flow.page == "settings" and can_skip_room():
				skip_room()
		"go_back":
			if flow.page == "settings":
				set_page(flow.settings_parent)
			elif flow.page == "chapter":
				set_page("home")
			else:
				set_page("home")
		# 暂停页的「选择关卡」直接落到当前这一章，不用先回章节目录再点一次。
		"pause_chapter":
			confirm("leave_prompt", "leave_chapter")
		"levels", "home":
			if flow.page == "pause":
				confirm("leave_prompt", "leave_" + command)
			elif command == "levels" and flow.page == "home":
				_open_first_face()
			else:
				leave(command)
		"leave_levels": leave("levels")
		"leave_home": leave("home")
		"leave_chapter":
			flow.chapter = flow.chapter_count() if in_epilogue and _ending_face_available() else flow.chapter_of(maxi(flow.current, 0))
			leave("chapter")
		"clear":
			confirm("clear_prompt", "clear_confirmed")
		"clear_confirmed":
			if store.write_record("progress", {"completed": [], "skipped": [], "recent": "", "seen_dialogues": []}):
				flow.clear_progress()
				flow.developer_mode = false
				_developer_code_step = 0
				_apply_developer_flight()
				notice = ""
				if is_instance_valid(view):
					view.set_notice(notice)
				if flow.current >= 0:
					leave("home")
			else:
				show_notice("save_failed")
		"volume", "music_volume", "sfx_volume", "mute", "fullscreen", "reduced_motion", "vsync":
			var key := "muted" if command == "mute" else command
			settings[key] = value
			apply_settings()
			if not store.write_record("settings", settings):
				show_notice("save_failed")
		"quit": get_tree().quit()

func can_skip_room() -> bool:
	if flow.settings_parent != "pause" or in_epilogue or not flow.exists_at(flow.current):
		return false
	var next := flow.current + 1
	return flow.available(next) if flow.exists_at(next) else _should_enter_epilogue()

func skip_room() -> void:
	_pending_skip_index = flow.current
	var next := flow.current + 1
	if not flow.exists_at(next) or flow.chapter_of(next) != flow.chapter_of(flow.current):
		_finish_chapter(next)
	else:
		launch(next)
	if not switching:
		_pending_skip_index = -1

func recover_components() -> void:
	var room := get_tree().current_scene
	if not is_instance_valid(room):
		return
	var reset_box := false
	for box in get_tree().get_nodes_in_group("graybox_box"):
		# 实体箱子才登记为可复位机关。刚体在恢复物理运算后执行归位。
		if room.is_ancestor_of(box) and box.is_in_group("mechanism"):
			box.reset_mechanism()
			reset_box = true
	if is_instance_valid(view):
		view.set_notice(tr_copy("recover_components_pending" if reset_box else "recover_components_empty"))

func set_page(page: String) -> void:
	var prev := flow.page
	if page != prev:
		_developer_code_step = 0
	var from_home_to_tower := prev == "home" and page in ["levels", "chapter"]
	var from_tower_to_home := prev in ["levels", "chapter"] and page == "home"
	var use_iris := DisplayServer.get_name() != "headless" and prev != page \
		and (prev != "home" or from_home_to_tower) and (page != "home" or from_tower_to_home) \
		and not (prev == "game" and page == "pause") \
		and not (prev == "pause" and page == "game") \
		and not (prev == "pause" and page == "settings") \
		and not (prev == "settings" and page == "pause") \
		and not (prev in ["levels", "chapter"] and page in ["levels", "chapter"])
	if use_iris:
		switching = true
		var overlay := TransitionOverlay.new()
		add_child(overlay)
		overlay.tree_exited.connect(func(): switching = false, CONNECT_ONE_SHOT)
		var tint := _chapter_tint(flow.chapter if flow.current < 0 else flow.chapter_of(flow.current))
		overlay.play_iris(
			Vector2(0.5, 0.5),
			func():
				flow.page = page
				apply_pause(page == "pause" or (page == "settings" and flow.settings_parent == "pause"))
				redraw(),
			func(): return Vector2(0.5, 0.5),
			tint,
			settings.reduced_motion,
			Color.BLACK if from_home_to_tower or from_tower_to_home else TransitionOverlay.INK_BG
		)
		return
	flow.page = page
	apply_pause(page == "pause" or (page == "settings" and flow.settings_parent == "pause"))
	redraw()

func _open_first_face() -> void:
	flow.chapter = 0
	set_page("levels")

## 章节目录 → 该章的关卡列表。判据与目录卡片一致：没有可进入的房间就进不去，
## 否则一张 disabled 的卡片背后还藏着一条能走通的路（旧界面、脚本、手滑）。
func open_chapter(index: int) -> void:
	if index < 0 or index >= flow.chapter_count():
		return
	if int(flow.chapter_card(index).entry) < 0:
		return
	flow.chapter = index
	set_page("chapter")

func apply_pause(enabled: bool) -> void:
	if enabled and not get_tree().paused:
		get_tree().paused = true
		owns_pause = true
	elif not enabled and owns_pause:
		get_tree().paused = false
		owns_pause = false
	var music := get_node_or_null("/root/GameMusic")
	if music != null:
		music.set_paused(enabled)

func confirm(message: String, command: String) -> void:
	dialog_command = command
	dialog_focus = get_viewport().gui_get_focus_owner()
	dialog.reduced_motion = settings.reduced_motion
	dialog.dialog_text = tr_copy(message)
	if is_instance_valid(view):
		view.process_mode = Node.PROCESS_MODE_DISABLED
	dialog.popup_centered()

func restore_dialog_focus() -> void:
	if not dialog.visible:
		if is_instance_valid(view):
			view.process_mode = Node.PROCESS_MODE_INHERIT
		if is_instance_valid(dialog_focus):
			dialog_focus.grab_focus.call_deferred()

## `auto_advance` 只有「刚打完一间、顺序进下一间」这一条路会传 true。
## 其余入口（选关、重试、章节跳转、继续游戏）一律切黑——它们没有「空间连续」可言，
## 硬套滑动会变成「从右边走出去却从中间冒出来」，玩家会读成 bug。
func launch(index: int, clear_first := false, auto_advance := false, new_game := false) -> void:
	in_epilogue = false
	_target_epilogue = false
	var skipping_to_next := _pending_skip_index >= 0 and index == _pending_skip_index + 1 and flow.available(index)
	if not flow.playable(index) and not skipping_to_next:
		show_notice("load_failed")
		return
	var path := str(flow.levels[index].scene)
	var packed: PackedScene
	if ResourceLoader.exists(path, "PackedScene"):
		packed = load(path) as PackedScene
	var room := packed.instantiate() if packed != null else null
	# 合同校验在切换前完成，错误时保留原页面。
	if room == null or not has_completion_property(room):
		if room != null:
			room.free()
		show_notice("load_failed")
		return
	var previous_page := flow.page
	var from_index := flow.current
	var use_clock := previous_page not in ["levels", "chapter"] and _should_clock_turn(from_index, index)
	var kind := transition_kind(from_index, index) if auto_advance else "cut"
	if kind == "slide" and not use_clock:
		swap_room(room, index, clear_first, previous_page)
	else:
		cut_into_room(room, index, clear_first, previous_page, from_index, use_clock, new_game)

## 真正换场景。解暂停放在这里，切黑的那 0.20s 里旧房间仍保持暂停/静止。
func swap_room(room: Node, index: int, clear_first: bool, previous_page: String) -> void:
	apply_pause(false)
	if DisplayServer.get_name() != "headless":
		room.set_meta(&"frontend_entry_reveal", true)
	if get_tree().change_scene_to_node(room) != OK:
		room.free()
		_room_swap_failed(previous_page)
		return
	if clear_first:
		flow.clear_progress()
		flow.chapter = flow.chapter_of(index)
	target_index = index
	switching = true

func _room_swap_failed(previous_page: String) -> void:
	_pending_skip_index = -1
	_arrival_lock = 0.0
	switching = false
	apply_pause(previous_page == "pause" or (previous_page == "settings" and flow.settings_parent == "pause"))
	show_notice("load_failed")

func has_completion_property(room: Node) -> bool:
	for property in room.get_property_list():
		if property.name == catalog.completion_property and property.type == TYPE_BOOL:
			return true
	return false

func leave(page: String) -> void:
	if flow.current < 0:
		set_page(page)
		return
	if DisplayServer.get_name() != "headless" and page != "home":
		switching = true
		var from_uv := _player_screen_uv()
		var tint := _chapter_tint(flow.chapter_of(flow.current))
		var overlay := TransitionOverlay.new()
		add_child(overlay)
		overlay.play_iris(
			from_uv,
			func(): _swap_to_blank(page),
			func(): return Vector2(0.5, 0.5),
			tint,
			settings.reduced_motion
		)
		return
	_swap_to_blank(page)

func _swap_to_blank(page: String) -> void:
	var blank := Node.new()
	var previous_page := flow.page
	apply_pause(false)
	if get_tree().change_scene_to_node(blank) != OK:
		blank.free()
		_room_swap_failed(previous_page)
		return
	target_page = page
	switching = true

func _finish_chapter(next_index: int) -> void:
	var finale := not flow.exists_at(next_index)
	var next_chapter := flow.chapter_count() if finale else flow.chapter_of(next_index)
	if DisplayServer.get_name() == "headless":
		flow.chapter = next_chapter
		_swap_to_blank("levels")
		return
	switching = true
	var completed_chapter := flow.chapter_of(flow.current)
	var from_hour := _room_hour(flow.current)
	var to_hour := 9.0 if finale else _room_hour(next_index)
	if to_hour <= from_hour:
		to_hour += 24.0
	var overlay := TransitionOverlay.new()
	add_child(overlay)
	# 先从圆幕中露出刚通关的一面，等圆幕离场后再用楼体原有的转面动效。
	overlay.tree_exited.connect(func():
		if not switching and flow.page == "levels" and flow.chapter == completed_chapter and view is ChapterTower:
			(view as ChapterTower).turn_to_chapter(next_chapter)
	, CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	overlay.play_clock_turn(
		_player_screen_uv(),
		func():
			flow.chapter = completed_chapter
			_swap_to_blank("levels"),
		func(): return Vector2(0.5, 0.5),
		from_hour,
		to_hour,
		tr_copy("epilogue_title") if finale else tr_copy("chapter") % (next_chapter + 1),
		Color("#c7dce9") if finale else _chapter_tint(next_chapter),
		settings.reduced_motion,
		_music_black_duration()
	)

func _ending_face_available() -> bool:
	if not _should_enter_epilogue():
		return false
	var last := str(flow.levels.back().id)
	return flow.developer_mode or catalog.preview_unlock or flow.completed.has(last) or flow.skipped.has(last)

func _tower_face_available(chapter: int) -> bool:
	if chapter == flow.chapter_count():
		return _ending_face_available()
	return chapter >= 0 and chapter < flow.chapter_count() and int(flow.chapter_card(chapter).entry) >= 0

func _should_enter_epilogue() -> bool:
	var epi_path := str(catalog.get("epilogue_scene"))
	if epi_path.is_empty() or flow.levels.is_empty():
		return false
	var last_id := str(flow.levels[flow.levels.size() - 1].get("id", ""))
	if last_id != "level_20":
		return false
	return ResourceLoader.exists(epi_path, "PackedScene")


func launch_epilogue() -> void:
	var epi_path := str(catalog.get("epilogue_scene"))
	if epi_path.is_empty() or not ResourceLoader.exists(epi_path, "PackedScene"):
		show_notice("load_failed")
		return
	var packed := load(epi_path) as PackedScene
	var room := packed.instantiate() if packed != null else null
	if room == null or not has_completion_property(room):
		if room != null:
			room.free()
		show_notice("load_failed")
		return
	var music := get_node_or_null("/root/GameMusic")
	if music != null and music.has_method("stop_music"):
		music.stop_music()
	var previous_page := flow.page
	if DisplayServer.get_name() == "headless":
		swap_epilogue(room, previous_page)
		return
	switching = true
	var mask := ColorRect.new()
	mask.color = Color(EPILOGUE_MASK.r, EPILOGUE_MASK.g, EPILOGUE_MASK.b, 0.0)
	mask.z_index = 100
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(mask)
	mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mask.add_to_group("scene_transition")
	var fade_in := 0.50 if settings.reduced_motion else EPILOGUE_FADE_IN
	var hold_before := 0.45 if settings.reduced_motion else EPILOGUE_WHITE_HOLD_BEFORE
	var hold_after := 0.25 if settings.reduced_motion else EPILOGUE_WHITE_HOLD_AFTER
	var fade_out := 0.65 if settings.reduced_motion else EPILOGUE_FADE_OUT
	var fade := create_tween().set_trans(Tween.TRANS_SINE)
	fade.tween_property(mask, "color:a", 1.0, fade_in).set_ease(Tween.EASE_IN_OUT)
	fade.tween_interval(hold_before)
	fade.tween_callback(func():
		_arrival_lock = hold_after + fade_out * 0.6
		swap_epilogue(room, previous_page)
	)
	fade.tween_interval(hold_after)
	fade.tween_property(mask, "color:a", 0.0, fade_out).set_ease(Tween.EASE_OUT)
	fade.tween_callback(mask.queue_free)


func swap_epilogue(room: Node, previous_page: String) -> void:
	apply_pause(false)
	if get_tree().change_scene_to_node(room) != OK:
		room.free()
		_room_swap_failed(previous_page)
		return
	_target_epilogue = true
	target_index = -1
	switching = true


func scene_arrived() -> void:
	if not switching:
		return
	switching = false
	_apply_developer_flight()
	notice = ""
	var remember_skip: bool = _pending_skip_index >= 0 and not catalog.preview_unlock
	if remember_skip:
		flow.mark_skipped(_pending_skip_index)
	_pending_skip_index = -1
	if _target_epilogue:
		_target_epilogue = false
		in_epilogue = true
		flow.current = maxi(flow.levels.size() - 1, 0)
		flow.chapter = flow.chapter_count()
		flow.page = "game"
		var epi_room := get_tree().current_scene
		var epi_panel := epi_room.get_node_or_null(catalog.legacy_result_panel) as CanvasItem
		if epi_panel != null:
			epi_panel.modulate.a = 0.0
		lock_player(_arrival_lock)
		_arrival_lock = 0.0
		if remember_skip:
			save_progress()
	elif target_index >= 0:
		in_epilogue = false
		flow.begin(target_index)
		var room := get_tree().current_scene
		var panel := room.get_node_or_null(catalog.legacy_result_panel) as CanvasItem
		if panel != null:
			panel.modulate.a = 0.0
		lock_player(_arrival_lock)
		_arrival_lock = 0.0
		if outgoing_frame != null:
			slide_into_room()
		_stage_room_entrance(room)
		target_index = -1
		save_progress()
	else:
		in_epilogue = false
		flow.current = -1
		flow.page = target_page
		target_page = ""
		if remember_skip:
			save_progress()
	redraw()

## 时钟和普通切黑共用换曲停留时长。第一章第一关使用完整黑幕渐变。
func cut_into_room(room: Node, index: int, clear_first: bool, previous_page: String, from_index := -1, use_clock := false, new_game := false) -> void:
	if DisplayServer.get_name() == "headless":
		swap_room(room, index, clear_first, previous_page)
		return
	switching = true
	var from_uv := _player_screen_uv() if previous_page == "game" else Vector2(0.5, 0.5)
	var to_chapter := flow.chapter_of(index)
	var tint := _chapter_tint(to_chapter)
	var black_hold := _black_hold_for_transition(from_index, index)
	if use_clock:
		var from_hour := _room_hour(from_index) if from_index >= 0 else (_room_hour(index) - 1.0)
		var to_hour := _room_hour(index)
		if to_hour <= from_hour:
			to_hour += 12.0
		var title := str(flow.levels[index].get("title", tr_copy("chapter") % (to_chapter + 1)))
		var overlay := TransitionOverlay.new()
		add_child(overlay)
		var lock_secs := TransitionOverlay.clock_arrival_time(settings.reduced_motion) + black_hold
		overlay.play_clock_turn(
			from_uv,
			func():
				_arrival_lock = lock_secs
				swap_room(room, index, clear_first, previous_page),
			func(): return _player_screen_uv(),
			from_hour,
			to_hour,
			title,
			tint,
			settings.reduced_motion,
			black_hold
		)
		return
	# 第一章第一关用完整黑幕渐变承接长黑屏，避免圆幕揭开破坏入场节奏。
	if previous_page == "home" and new_game:
		var mask := ColorRect.new()
		mask.color = Color(Color.BLACK if index == 0 else CUT_MASK, 0.0)
		mask.position = Vector2.ZERO
		mask.size = get_viewport().get_visible_rect().size
		mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(mask)
		mask.add_to_group("scene_transition")
		var fade_in_time := FIRST_ROOM_FADE_IN_REDUCED if settings.reduced_motion else FIRST_ROOM_FADE_IN
		var fade := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		fade.tween_property(mask, "color:a", 1.0, CUT_FADE)
		fade.tween_callback(func():
			_arrival_lock = black_hold + fade_in_time
			swap_room(room, index, clear_first, previous_page)
		)
		fade.tween_interval(black_hold)
		fade.tween_property(mask, "color:a", 0.0, fade_in_time)
		fade.tween_callback(mask.queue_free)
		return
	var iris := TransitionOverlay.new()
	add_child(iris)
	var iris_lock := TransitionOverlay.iris_reveal_time(settings.reduced_motion) + black_hold
	iris.play_iris(
		from_uv,
		func():
			_arrival_lock = iris_lock
			swap_room(room, index, clear_first, previous_page),
		func(): return _player_screen_uv(),
		tint,
		settings.reduced_motion,
		Color.BLACK if new_game or black_hold > 0.0 else TransitionOverlay.INK_BG,
		black_hold
	)

func _should_clock_turn(from_index: int, to_index: int) -> bool:
	if not flow.exists_at(to_index):
		return false
	var to_ch := flow.chapter_of(to_index)
	if to_ch == 3:
		return true
	if from_index >= 0 and flow.exists_at(from_index) and flow.chapter_of(from_index) != to_ch:
		return true
	return false

func _chapter_tint(chapter: int) -> Color:
	return CHAPTER_TINTS[clampi(chapter, 0, CHAPTER_TINTS.size() - 1)]

func _room_hour(index: int) -> float:
	if not flow.exists_at(index):
		return 9.0
	var ch := flow.chapter_of(index)
	var slot := index % flow.ROOMS_PER_CHAPTER
	var base: float = CHAPTER_HOURS[clampi(ch, 0, CHAPTER_HOURS.size() - 1)]
	return base + float(slot) * (0.75 if ch == 3 else 0.5)

## 计算设置页右侧时钟应显示的时刻：前 3 章按章节记时，第 4 章按关卡记时。
func settings_clock_info() -> Dictionary:
	if in_epilogue:
		return {"hours": 9.0, "time_text": "09:00", "caption": tr_copy("epilogue_title"), "tint": Color("#c7dce9")}
	var idx: int = flow.current
	if idx < 0:
		var cont: int = flow.continue_index()
		var max_done: int = -1
		for i in flow.levels.size():
			if flow.completed.has(str(flow.levels[i].id)) or flow.skipped.has(str(flow.levels[i].id)):
				max_done = i
		var reached: int = mini(max_done + 1, flow.levels.size() - 1) if max_done >= 0 else 0
		idx = maxi(cont, reached)
	if not flow.exists_at(idx):
		idx = 0
	var ch: int = flow.chapter_of(idx)
	var slot: int = idx % flow.ROOMS_PER_CHAPTER
	var base_hour: float = float(CHAPTER_HOURS[clampi(ch, 0, CHAPTER_HOURS.size() - 1)])
	var hours: float = base_hour + float(slot) * 0.75 if ch == 3 else base_hour
	var total_minutes: int = int(round(fposmod(hours, 24.0) * 60.0)) % 1440
	@warning_ignore("integer_division")
	var hh: int = total_minutes / 60
	var mm: int = total_minutes % 60
	var time_text: String = "%02d:%02d" % [hh, mm]
	var chapter_text: String = tr_copy("chapter") % (ch + 1)
	var caption: String = "%s · 第 %d 关" % [chapter_text, slot + 1]
	return {
		"hours": hours,
		"time_text": time_text,
		"caption": caption,
		"chapter": ch,
		"slot": slot,
		"tint": _chapter_tint(ch),
	}

func _player_screen_uv() -> Vector2:
	if not is_inside_tree():
		return Vector2(0.5, 0.5)
	var vp := get_viewport().get_visible_rect().size
	if vp.x <= 1.0 or vp.y <= 1.0:
		return Vector2(0.5, 0.5)
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null or not is_instance_valid(player):
		return Vector2(0.5, 0.5)
	var pos := (player.get_global_transform_with_canvas() * Vector2(16.0, 22.0))
	return Vector2(clampf(pos.x / vp.x, 0.05, 0.95), clampf(pos.y / vp.y, 0.05, 0.95))

func _music_changes(from_index: int, to_index: int) -> bool:
	if not flow.exists_at(to_index):
		return false
	if not flow.exists_at(from_index):
		return true
	return GameMusicScript.room_track(flow.chapter_of(from_index), from_index) != \
		GameMusicScript.room_track(flow.chapter_of(to_index), to_index)

func _music_black_duration() -> float:
	return MUSIC_BLACK_HOLD_REDUCED if settings.reduced_motion else MUSIC_BLACK_HOLD

func _first_room_black_duration() -> float:
	return FIRST_ROOM_BLACK_HOLD_REDUCED if settings.reduced_motion else FIRST_ROOM_BLACK_HOLD

func _black_hold_for_transition(from_index: int, to_index: int) -> float:
	if to_index == 0:
		return _first_room_black_duration()
	return _music_black_duration() if _music_changes(from_index, to_index) else 0.0

## 同章顺序推进且沿用当前配乐时才滑动。
func transition_kind(from_index: int, to_index: int) -> String:
	if from_index < 0 or to_index != from_index + 1:
		return "cut"
	if not flow.exists_at(from_index) or not flow.exists_at(to_index):
		return "cut"
	if flow.chapter_of(from_index) != flow.chapter_of(to_index):
		return "cut"
	if str(flow.levels[from_index].get("link", "")) == "cut":
		return "cut"
	if _music_changes(from_index, to_index):
		return "cut"
	return "slide"

func transition_plan(from_index: int, to_index: int) -> Dictionary:
	if transition_kind(from_index, to_index) == "cut":
		var hold := _black_hold_for_transition(from_index, to_index)
		return {"kind": "cut", "dir": Vector2.RIGHT, "time": CUT_FADE * 2.0 + hold}
	return {"kind": "slide", "dir": slide_axis(from_index), "time": SLIDE_TIME}

## 滑动方向由「出口在哪一侧」决定。目录里给某关写 `"link": "h"` / `"v"` 可以强制轴。
func slide_axis(from_index: int) -> Vector2:
	var scene: Node = get_tree().current_scene if is_inside_tree() else null
	var dir := exit_direction(scene)
	var link := str(flow.levels[from_index].get("link", "")) if flow.exists_at(from_index) else ""
	if link == "h":
		return Vector2.RIGHT if dir.x >= 0.0 else Vector2.LEFT
	if link == "v":
		return Vector2.DOWN if dir.y >= 0.0 else Vector2.UP
	return dir

## 滑动或揭幕期间锁住玩家输入。
func lock_player(seconds: float) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_method("lock_input"):
		player.call("lock_input", seconds)

func exit_direction(room: Node) -> Vector2:
	if room != null:
		var configured := str(room.get_meta("web_exit_direction",""))
		var vectors := {"left":Vector2.LEFT,"right":Vector2.RIGHT,"up":Vector2.UP,"down":Vector2.DOWN}
		if vectors.has(configured):
			return vectors[configured]
	if room == null:
		return Vector2.RIGHT
	var player := get_tree().get_first_node_in_group("player") as Node2D
	if player == null:
		return Vector2.RIGHT
	var player_position := player.get_global_transform_with_canvas().origin
	var exit_position := player_position
	var nearest := INF
	for node in room.find_children("*", "Node2D", true, false):
		if node is Portal and node.active:
			var center: Vector2 = node.get_global_transform_with_canvas() * (node.block_size * 0.5)
			var distance := player_position.distance_squared_to(center)
			if distance < nearest:
				nearest = distance
				exit_position = center
	# 按视口宽高归一化，宽屏房间也能正确识别上下出口。
	var viewport_rect := get_viewport().get_visible_rect()
	var offset := (exit_position - viewport_rect.get_center()) / viewport_rect.size
	if absf(offset.y) > absf(offset.x):
		return Vector2.DOWN if offset.y > 0 else Vector2.UP
	return Vector2.LEFT if offset.x < 0 else Vector2.RIGHT

func slide_into_room() -> void:
	var previous := TextureRect.new()
	previous.texture = outgoing_frame
	outgoing_frame = null
	previous.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	previous.size = get_viewport().get_visible_rect().size
	previous.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(previous)
	previous.add_to_group("scene_transition")
	var camera := get_viewport().get_camera_2d()
	var slide := create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var travel := previous.size * slide_direction
	slide.tween_property(previous, "position", -travel, SLIDE_TIME)
	if camera != null:
		var resting_offset := camera.offset
		camera.offset -= travel / camera.zoom
		slide.tween_property(camera, "offset", resting_offset, SLIDE_TIME)
	slide.chain().tween_callback(previous.queue_free)
	lock_player(SLIDE_TIME)

func _stage_room_entrance(room: Node) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var entrance := room.get_node_or_null("WalkEntrance") as Marker2D
	var player := room.get_node_or_null("Player") as PlayerScript
	if entrance == null or player == null:
		return
	var key := "entrance_walk:" + str(flow.levels[flow.current].id)
	if flow.seen_dialogues.has(key):
		player.reset_to_spawn()
		return
	player.play_entrance_walk(entrance.global_position, func():
		flow.seen_dialogues.append(key)
		save_progress()
	)

func tr_copy(key: String) -> String:
	return str(copy.get(key, key))

func button(key: String, command: String, disabled := false, value: Variant = null) -> Dictionary:
	return {"text": tr_copy(key), "command": command, "disabled": disabled, "value": value}

func show_notice(key: String) -> void:
	notice = tr_copy(key)
	if is_instance_valid(view):
		view.set_notice(notice)

func _sync_music() -> void:
	var music := get_node_or_null("/root/GameMusic")
	if music == null:
		return
	if in_epilogue or _target_epilogue:
		if music.has_method("stop_music"):
			music.stop_music()
		return
	var chapter := flow.chapter_of(flow.current) if flow.current >= 0 else 0
	music.sync(flow.page, chapter, flow.current >= 0, flow.current)

func redraw() -> void:
	_sync_music()
	if flow.page not in ["levels", "chapter"]:
		_tower_ambience.fade_out()
	if legacy_hud != null:
		legacy_hud.visible = legacy_hud_visible and flow.current >= 0
	if is_instance_valid(view):
		if view.has_method("leave_echo") and not settings.reduced_motion:
			view.leave_echo(self)
		view.hide()
		view.queue_free()
		view = null
	if not PAGES.has(flow.page):
		return
	view = PAGES[flow.page].instantiate()
	view.requested.connect(request)
	if view is ChapterTower:
		(view as ChapterTower).ambience_blend_changed.connect(_tower_ambience.mix_faces)
	add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if is_instance_valid(dialog):
		dialog.move_to_front()
	view.present(page_model())

func page_model() -> Dictionary:
	var model := {"page": flow.page, "reduced_motion": settings.reduced_motion, "title": tr_copy(flow.page), "notice": notice}
	if flow.page in ["levels", "chapter"]:
		var recent := flow.continue_index()
		var selected := flow.chapter
		var floors: Array[Dictionary] = []
		for chapter in flow.chapter_count():
			var rooms: Array[Dictionary] = []
			var indices := flow.chapter_rooms(chapter)
			for index in indices:
				var state := flow.room_state(index)
				rooms.append({"index": index, "name": flow.room_label(index),
					"number": index - indices[0] + 1, "done": state == "done",
					"disabled": not flow.playable(index), "status": tr_copy(state), "state": state})
			var chapter_data := flow.chapter_card(chapter)
			floors.append({"name": tr_copy("chapter") % (chapter + 1), "rooms": rooms,
				"progress": "%d/%d" % [chapter_data.count, indices.size()],
				"locked": chapter_data.entry < 0, "locked_label": tr_copy("locked")})
		if _ending_face_available():
			floors.append({"locked": false, "name": tr_copy("epilogue_title"),
				"rooms": [{"number": 1, "done": false, "disabled": false, "finale": true}]})
		model.directory = floors
		model.selected_floor = selected
		model.recent_room = recent
	var buttons: Array[Dictionary] = []
	var footer: Array[Dictionary] = []
	model.buttons = buttons
	model.footer = footer
	match flow.page:
		"home":
			model.title = tr_copy("game_title")
			if flow.continue_index() >= 0:
				buttons.append(button("continue_game", "continue_game"))
			buttons.append_array([button("start", "new_game", not flow.playable(0)), button("level_list", "levels"), button("settings", "open_settings"), button("quit", "quit")])
		"levels":
			model.detail = tr_copy("progress") % [flow.completed.size(), flow.levels.size()]
			model.columns = 2
			model.cards = []
			for first in range(0, flow.levels.size(), flow.ROOMS_PER_CHAPTER):
				var chapter := flow.chapter_of(first)
				var data := flow.chapter_card(chapter)
				var card := button("", "chapter", data.entry < 0, chapter)
				var status := tr_copy("chapter_progress") % [data.count, flow.ROOMS_PER_CHAPTER]
				if card.disabled:
					status += " · " + tr_copy("locked" if flow.available(first) else "missing")
				card.text = "%s\n%s" % [tr_copy("chapter") % (chapter + 1), status]
				model.cards.append(card)
			footer.append(button("back", "go_back"))
		"chapter":
			var opened := flow.chapter_rooms(flow.chapter)
			var cleared := 0
			for index in opened:
				if flow.room_state(index) == "done":
					cleared += 1
			model.title = tr_copy("chapter") % (flow.chapter + 1)
			model.detail = tr_copy("chapter_progress") % [cleared, flow.ROOMS_PER_CHAPTER]
			model.columns = 1
			model.cards = []
			for index in opened:
				var state := flow.room_state(index)
				var card := button("", "choose", state == "locked" or state == "missing", index)
				card.text = "%s\n%s" % [flow.room_label(index), tr_copy(state)]
				model.cards.append(card)
			footer.append(button("back", "go_back"))
		"pause":
			model.overlay = true
			model.detail = tr_copy("epilogue_title") if in_epilogue else flow.levels[flow.current].title
			buttons.append_array([button("resume", "resume"), button("retry", "retry"), button("settings", "open_settings"), button("level_select", "pause_chapter"), button("menu", "home")])
		"settings":
			model.overlay = flow.settings_parent == "pause"
			model.settings = settings.merged({"volume_label": tr_copy("volume"), "mute_label": tr_copy("mute"), "fullscreen_label": tr_copy("fullscreen"), "keys": tr_copy("controls") + "\n" + tr_copy("keys")})
			model.clock = settings_clock_info()
			if model.overlay and flow.current >= 0:
				model.settings.recover_button = button("recover_components", "recover_components")
			if can_skip_room():
				model.settings.skip_button = button("skip_room", "skip_room")
			buttons.append(button("clear", "clear"))
			footer.append(button("back", "go_back"))
		"result":
			model.overlay = true
			var next_label := "next"
			if (flow.current + 1) % flow.ROOMS_PER_CHAPTER == 0:
				next_label = "next_chapter"
				model.title = tr_copy("chapter_done")
				model.detail = tr_copy("chapter") % (flow.chapter_of(flow.current) + 1)
			else:
				model.detail = tr_copy("completed_level") % flow.levels[flow.current].title
			buttons.append(button(next_label if flow.playable(flow.current + 1) else "missing", "next", not flow.playable(flow.current + 1)))
			buttons.append(button("retry", "retry"))
			footer.append_array([button("level_select", "leave_chapter"), button("menu", "home")])
		"finished":
			model.detail = tr_copy("finished_detail" if flow.skipped.is_empty() else "finished_with_skips")
			if _should_enter_epilogue():
				buttons.append(button("replay_epilogue", "epilogue"))
			buttons.append(button("retry", "retry"))
			footer.append_array([button("level_list", "levels"), button("menu", "home")])
	return model

func read_progress() -> void:
	var record := store.read_record("progress")
	if not record.ok or not flow.restore(record.data):
		flow.clear_progress()
		store.preserve_invalid("progress")
		notice = tr_copy("read_failed")

func save_progress() -> bool:
	if not store.write_record("progress", {"completed": flow.completed, "skipped": flow.skipped, "recent": flow.recent, "seen_dialogues": flow.seen_dialogues, "developer_mode": flow.developer_mode}):
		notice = tr_copy("save_failed")
		return false
	return true

func read_settings() -> void:
	var record := store.read_record("settings")
	var data: Dictionary = record.data
	var volume: Variant = data.get("volume", 100.0)
	var music_volume: Variant = data.get("music_volume", 100.0)
	var sfx_volume: Variant = data.get("sfx_volume",100.0)
	var muted: Variant = data.get("muted", false)
	var fullscreen: Variant = data.get("fullscreen", false)
	if record.ok and (sfx_volume is float or sfx_volume is int) and is_finite(float(sfx_volume)) and (volume is float or volume is int) and is_finite(float(volume)) and (music_volume is float or music_volume is int) and is_finite(float(music_volume)) and muted is bool and fullscreen is bool:
		settings = {"sfx_volume": clampf(sfx_volume,0,100), "volume": clampf(volume, 0, 100), "music_volume": clampf(music_volume, 0, 100), "muted": muted, "fullscreen": fullscreen, "reduced_motion": data.get("reduced_motion") == true, "vsync": data.get("vsync", true) == true}
	else:
		store.preserve_invalid("settings")
		notice = tr_copy("read_failed")
	apply_settings()

func apply_settings() -> void:
	get_node("/root/GameSfx").set_level(settings.sfx_volume)
	var music := get_node_or_null("/root/GameMusic")
	if music != null:
		music.set_level(settings.music_volume)
	var master := AudioServer.get_bus_index(&"Master")
	if master >= 0:
		AudioServer.set_bus_volume_linear(master, float(settings.volume) / 100.0)
		AudioServer.set_bus_mute(master, settings.muted)
	if DisplayServer.get_name() != "headless":
		var sync := DisplayServer.VSYNC_ENABLED if settings.vsync else DisplayServer.VSYNC_DISABLED
		if DisplayServer.window_get_vsync_mode() != sync:
			DisplayServer.window_set_vsync_mode(sync)
		var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if settings.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != mode:
			DisplayServer.window_set_mode(mode)
