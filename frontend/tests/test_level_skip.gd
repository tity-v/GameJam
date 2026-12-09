extends SceneTree

const Session = preload("res://frontend/glue/session.gd")
const Flow = preload("res://frontend/systems/flow.gd")

class TestStore extends "res://frontend/glue/store.gd":
	var records := {}

	func read_record(name: String) -> Dictionary:
		return {"ok": true, "data": records.get(name, {}).duplicate(true)}

	func write_record(name: String, data: Dictionary) -> bool:
		records[name] = data.duplicate(true)
		return true

var session: CanvasLayer
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var store := TestStore.new()
	var stories: Array[String] = []
	for file in DirAccess.get_files_at("res://assets/story"):
		if file.ends_with(".json"):
			stories.append("res://assets/story/" + file)
	store.records["progress"] = {"seen_dialogues": stories}
	var shell := Node.new()
	root.add_child(shell)
	current_scene = shell
	session = Session.new()
	var catalog = session.catalog.duplicate(true)
	catalog.unlock_all_rooms = false
	session.catalog = catalog
	session.store = store
	root.add_child(session)
	session.start(shell)

	session.handle("open_settings", null)
	check(find_button("跳过关卡") == null, "主菜单设置没有跳关入口")
	session.handle("go_back", null)
	session.handle("levels", null)
	await frames(12)
	check(not session.flow.unlock_all and session.view._doors.size() == 5
		and not session.view._doors[0].disabled and session.view._doors[1].disabled
		and not session.view._can_show(1), "新档只开放第一关，锁定的门仍显示在高楼")
	session.handle("choose", 1)
	check(current_scene == shell and session.flow.current == -1, "锁定关卡不能绕过目录直接进入")
	session.handle("choose", 0)
	if not await arrive(0):
		quit(1)
		return

	await open_skip_dialog()
	check(session.dialog.visible and paused, "关内设置按钮打开跳关确认")
	session.dialog._cancel_btn.pressed.emit()
	await frames(4)
	check(session.flow.current == 0 and session.flow.skipped.is_empty(), "取消跳关保留当前场景与存档")
	await press_skip_button()
	session.dialog._ok_btn.pressed.emit()
	if not await arrive(1):
		quit(1)
		return
	var saved: Dictionary = store.records.progress
	check(saved.skipped == ["level_01"] and saved.completed.is_empty() and saved.recent == "level_02",
		"确认跳到下一关并单独保存跳过状态")
	var restored := Flow.new()
	restored.setup(catalog.levels)
	check(restored.restore(saved) and restored.room_state(0) == "skipped"
		and restored.continue_index() == 1 and restored.room_state(2) == "locked", "重载存档只解锁跳过后的下一关")
	restored.begin(0)
	restored.mark_complete()
	check(restored.room_state(0) == "done" and restored.skipped.is_empty(), "补玩后更新为已完成")

	var normal_scene: String = session.flow.levels[2].scene
	session.flow.levels[2].scene = "res://missing_skip_target.tscn"
	await open_skip_dialog()
	session.dialog._ok_btn.pressed.emit()
	await frames(4)
	check(session.flow.current == 1 and paused and session.flow.skipped == ["level_01"], "目标场景加载失败保留原暂停和进度")
	session.flow.levels[2].scene = normal_scene

	# 预置已走到章末的存档，验证跳关使用真实跨章转场。
	for index in range(1, 4):
		session.flow.mark_skipped(index)
	session.launch(4)
	if not await arrive(4):
		quit(1)
		return
	await open_skip_dialog()
	session.dialog._ok_btn.pressed.emit()
	if not await arrive(5):
		quit(1)
		return
	check(session.flow.room_state(4) == "skipped" and session.flow.chapter_card(1).entry == 5, "跳过章末后开放下一章")

	for index in range(5, 19):
		session.flow.mark_skipped(index)
	session.launch(19)
	if not await arrive(19):
		quit(1)
		return
	await open_skip_dialog()
	session.dialog._ok_btn.pressed.emit()
	if not await arrive(19, true):
		quit(1)
		return
	check(store.records.progress.skipped.has("level_20"), "跳过最后一关进入终章并储存跳过状态")
	session.set_page("pause")
	session.handle("open_settings", null)
	check(find_button("跳过关卡") == null, "终章设置没有下一关可跳")
	print("LEVEL_SKIP_FAILURES ", failures)
	quit(1 if failures else 0)

func open_skip_dialog() -> void:
	session.set_page("pause")
	session.handle("open_settings", null)
	await press_skip_button()

func press_skip_button() -> void:
	session.view.tabs.current_tab = 2
	await frames(2)
	var button := find_button("跳过关卡")
	if check(button != null and button.is_visible_in_tree(), "操作页显示可用的跳过关卡"):
		button.pressed.emit()
	await frames(3)

func find_button(label: String) -> Button:
	for child in session.view.find_children("*", "Button", true, false):
		if child.text == label:
			return child as Button
	return null

func arrive(index: int, epilogue := false) -> bool:
	var path: String = session.catalog.epilogue_scene if epilogue else session.flow.levels[index].scene
	for i in 650:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == path and not session.switching and not has_group("scene_transition"):
			return check(session.flow.current == index and session.in_epilogue == epilogue and session.flow.page == "game", "进入 " + path.get_file())
	return check(false, "等候换场超时 " + path)

func frames(count: int) -> void:
	for i in count:
		await process_frame

func check(ok: bool, label: String) -> bool:
	print("PASS " if ok else "FAIL ", label)
	failures += int(not ok)
	return ok
