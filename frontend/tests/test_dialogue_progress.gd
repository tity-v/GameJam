extends SceneTree

const Session = preload("res://frontend/glue/session.gd")
const Story := "res://assets/story/chapter_03_room_05.json"
var failures := 0
var session: CanvasLayer
var directory: String

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	directory = "res://build/gamejam-dialogue-test-%s" % Time.get_ticks_usec()
	var shell := Node.new()
	root.add_child(shell)
	current_scene = shell
	await make_session(shell)
	session.flow.unlock_all = true
	session.launch(14)
	await scene_changed
	await wait_for_dialogue()
	var dialogue := root.get_node("Dialogue")
	check(dialogue.is_open() and session.flow.seen_dialogues.has(Story), "第一次出现即写入已读")
	var progress: Dictionary = session.store.read_record("progress")
	check(progress.ok and progress.data.get("seen_dialogues", []).has(Story), "已读记录落盘")
	var manager = current_scene.get_node("EchoManager")
	check(manager.max_echoes() == 2, "3-5 保持两个虚影的上限")
	for i in 3:
		manager._add_echo(PackedVector2Array([Vector2.ZERO, Vector2.ZERO]))
	check(manager.echo_count() == 2, "超过两个虚影替换最早的一条")

	escape()
	await frames(2)
	var line: int = dialogue._index
	check(dialogue._skip_confirm.visible and dialogue.is_open() and paused, "Esc 显示跳过确认框并保持暂停")
	escape()
	await frames(2)
	check(not dialogue._skip_confirm.visible and dialogue.is_open() and dialogue._index == line, "取消回到原台词")
	escape()
	dialogue._skip_confirm._ok_btn.pressed.emit()
	check(not dialogue.visible, "确认后立即收起对话")
	await wait_for_dialogue(false)
	check(not dialogue.is_open() and not paused and session.flow.page == "game", "镜头回位后交回操作")
	session.launch(14)
	await scene_changed
	await frames(50)
	check(not dialogue.is_open(), "重试关卡不会重播已读对话")
	var saved_recent: String = session.flow.recent
	session.free()
	await make_session(current_scene)
	check(session.flow.recent == saved_recent and session.flow.seen_dialogues.has(Story), "重启前端保留进度与已读记录")
	dialogue.play_file(Story)
	check(not dialogue.is_open(), "重新启动后也不会重播")
	session.flow.unlock_all = true
	session.launch(0, true)
	await scene_changed
	await wait_for_dialogue()
	check(dialogue.is_open() and not session.flow.seen_dialogues.has(Story), "新游戏清空旧已读并播放第一关对话")
	dialogue.skip()
	await wait_for_dialogue(false)
	dialogue.play_file(Story)
	check(dialogue.is_open(), "新档允许之前看过的对话重新出现")
	dialogue.skip()
	await wait_for_dialogue(false)
	session.free()
	# F6 直接启动关卡使用同一存档格式。
	var previous_store = dialogue._story_store
	dialogue._story_store = preload("res://frontend/glue/store.gd").new()
	dialogue._story_store.directory = directory
	dialogue.play_file(Story)
	check(not dialogue.is_open(), "F6 入口也识别同一份已读记录")
	dialogue._story_store = previous_store
	for name in ["progress", "settings"]:
		var file := directory.path_join(name + ".cfg")
		if FileAccess.file_exists(file): DirAccess.remove_absolute(file)
	DirAccess.remove_absolute(directory)
	print("DIALOGUE_PROGRESS_FAILURES ", failures)
	quit(1 if failures else 0)

func make_session(entry: Node) -> void:
	session = Session.new()
	session.store.directory = directory
	root.add_child(session)
	session.start(entry)
	await frames(2)

func escape() -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_ESCAPE
	event.keycode = KEY_ESCAPE
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	var release := InputEventKey.new()
	release.physical_keycode = KEY_ESCAPE
	release.keycode = KEY_ESCAPE
	Input.parse_input_event(release)

func wait_for_dialogue(open := true) -> void:
	for i in 120:
		if root.get_node("Dialogue").is_open() == open: return
		await process_frame

func frames(count: int) -> void:
	for i in count: await process_frame

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok: failures += 1
