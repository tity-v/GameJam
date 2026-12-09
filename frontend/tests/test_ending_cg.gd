extends SceneTree

const Session = preload("res://frontend/glue/session.gd")
const LAST_ROOM := "res://scenes/levels/chapter_04_room_05.tscn"
const EPILOGUE := "res://scenes/levels/epilogue/final_stairs.tscn"
const STORIES := [
	"res://assets/story/chapter_04_room_05.json",
	"res://assets/story/final_stairs.json",
	"res://assets/story/final_stairs_start.json",
	"res://assets/story/epilogue_final_stairs.json",
]

class TestStore extends "res://frontend/glue/store.gd":
	var records := {}

	func read_record(name: String) -> Dictionary:
		return {"ok": true, "data": records.get(name, {}).duplicate(true)}

	func write_record(name: String, data: Dictionary) -> bool:
		records[name] = data.duplicate(true)
		return true

var failures := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var store := TestStore.new()
	store.records["progress"] = {"seen_dialogues": STORIES}
	root.get_node("Dialogue")._story_store = store
	var shell := Node.new()
	root.add_child(shell)
	current_scene = shell
	var session := Session.new()
	session.store = store
	root.add_child(session)
	session.start(shell)
	session.flow.unlock_all = true
	session.launch(session.flow.levels.size() - 1)
	if not check(await arrives_at(LAST_ROOM), "正式入口加载第四章第五关"):
		quit(1)
		return
	current_scene.complete()
	await frames(5)
	if not check(session.flow.page == "levels" and session.view._floor == session.flow.chapter_count()
			and session.view._doors.size() == 1, "第四章通关后转回第一面结局入口"):
		quit(1)
		return
	check(not session.view._can_show(session.view._floor + 1)
		and session.view._can_show(session.view._floor - 1), "结局入口只可往回转")
	session.view._doors[0].pressed.emit()
	if not check(await arrives_at(EPILOGUE), "点击高楼黑门载入终章"):
		quit(1)
		return
	await touch_final_door()
	var cg := current_scene.get_node_or_null("EndingCG") as CanvasLayer
	if not check(cg != null and cg.visible, "碰到终章黑门后自动显示 CG"):
		quit(1)
		return
	check(session.flow.page == "game", "关闭 CG 前等待结算")
	await create_timer(2.35).timeout
	var illustration := cg.get_node("Root/Cg") as TextureRect
	check(illustration.texture != null and float(illustration.material.get_shader_parameter("fade")) >= 0.99, "结局图片完成淡入")
	press_key(KEY_ESCAPE)
	await frames(4)
	check(not cg.visible and session.flow.page == "finished", "Esc 关闭 CG 后进入结算，按键不穿透")

	session.free()
	var result := change_scene_to_file(EPILOGUE)
	if not check(result == OK and await arrives_at(EPILOGUE), "单独加载终章场景"):
		quit(1)
		return
	await touch_final_door()
	cg = current_scene.get_node("EndingCG") as CanvasLayer
	check(cg.visible, "单独运行终章也能显示 CG")
	press_key(KEY_X)
	await frames(3)
	check(not cg.visible and current_scene.get_node("UI/Win").visible, "普通按键关闭 CG 后露出关卡结算")
	print("ENDING_CG_FAILURES ", failures)
	quit(1 if failures else 0)

func touch_final_door() -> void:
	var player := current_scene.get_node("Player") as CharacterBody2D
	var door := current_scene.get_node("Mechanisms/Exit") as Node2D
	player.global_position = door.global_position - Vector2(11, 44)
	await frames(5)

func arrives_at(path: String) -> bool:
	for i in 600:
		await process_frame
		if current_scene != null and current_scene.scene_file_path == path:
			return true
	return false

func frames(count: int) -> void:
	for i in count:
		await process_frame

func press_key(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func check(ok: bool, label: String) -> bool:
	print("PASS " if ok else "FAIL ", label)
	failures += int(not ok)
	return ok
