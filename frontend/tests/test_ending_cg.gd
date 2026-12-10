extends SceneTree

const Session = preload("res://frontend/glue/session.gd")
const LAST_ROOM := "res://scenes/levels/chapter_04_room_05.tscn"
const EPILOGUE := "res://scenes/levels/epilogue/final_stairs.tscn"
const THANKS := "res://assets/story/final_stairs_start.json"
const STORIES := [
	"res://assets/story/chapter_04_room_05.json",
	"res://assets/story/final_stairs.json",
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
	var dialogue := root.get_node("Dialogue")
	dialogue._story_store = store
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
	if not check(await wait_for(func(): return (session.flow.page == "levels"
			and session.view._floor == session.flow.chapter_count() and session.view._doors.size() == 1
			and not has_group("scene_transition"))), "第四章通关后转回第一面结局入口"):
		quit(1)
		return
	check(not session.view._can_show(session.view._floor + 1)
		and session.view._can_show(session.view._floor - 1), "结局入口只可往回转")
	session.view._doors[0].pressed.emit()
	if not check(await arrives_at(EPILOGUE), "点击高楼黑门载入终章"):
		quit(1)
		return
	var final_room := current_scene
	var trigger := final_room.get_node("DialogueStart") as Node2D
	var player := final_room.get_node("Player") as CharacterBody2D
	player.global_position.x = trigger.global_position.x - 11.0
	if not check(await wait_for(func(): return dialogue.visible and dialogue._stage.active),
			"走到终章入口时开启实机对话"):
		quit(1)
		return
	var sprite := player.get_node("Sprite") as Sprite2D
	check(paused and sprite.texture.resource_path.ends_with("/surprised.png"), "第一句暂停操作并显示惊讶小人")
	var original_zoom: Vector2 = dialogue._stage._camera_zoom
	await create_timer(0.70).timeout
	check(is_equal_approx(root.get_camera_2d().zoom.x, original_zoom.x * 1.75), "终章对话放大至 1.75 倍")
	await advance_dialogue()
	check(dialogue._index == 1 and sprite.texture.resource_path.ends_with("/thinking.png"),
		"第二句切到思考小人")
	await advance_dialogue()
	check(await wait_for(func(): return not dialogue.is_open()) and not paused
		and root.get_camera_2d().zoom.is_equal_approx(original_zoom), "终章对话后恢复镜头与操作")
	var cg := current_scene.get_node_or_null("EndingCG") as CanvasLayer
	var thanks_trigger := final_room.get_node("DialogueTrigger") as Node2D
	player.global_position = thanks_trigger.global_position - Vector2(11, 22)
	if not check(await wait_for(func(): return dialogue.visible and dialogue._stage.active),
			"登顶时在原有触发点播放实机致谢"):
		quit(1)
		return
	check(not cg.visible and dialogue._lines[0].text == "谢谢。" and session.flow.seen_dialogues.has(THANKS),
		"致谢留在实机场景中")
	for line in dialogue._lines.size():
		await advance_dialogue()
	check(await wait_for(func(): return not dialogue.is_open()), "致谢结束后恢复实机")

	await touch_final_door()
	if not check(cg != null and cg.visible, "碰到终章黑门后自动显示 CG"):
		quit(1)
		return
	check(session.flow.page == "game", "关闭 CG 前等待结算")
	var overlay := cg.get_node("Root/Overlay") as Control
	await create_timer(2.0).timeout
	press_key(KEY_ESCAPE)
	check(cg.visible and not overlay.visible, "初始两秒只展示 CG，按键不会提前退出")
	if not check(await wait_for(func(): return overlay.visible), "CG 展示后显示制作名单与退出提示"):
		quit(1)
		return
	var illustration := cg.get_node("Root/Cg") as TextureRect
	check(illustration.texture != null and float(illustration.material.get_shader_parameter("fade")) >= 0.99, "结局图片完成淡入")
	var names := overlay.get_node("CreditsWindow/Credits") as RichTextLabel
	var hint := overlay.get_node("Hint") as Label
	check(not dialogue.is_open() and "mintio" in names.text and "Eternity" in names.text
		and hint.text == "按任意键退出", "CG 上直接显示主创名单与退出提示")
	var credit_text := names.get_parsed_text()
	check("Reverie" in credit_text and "CC BY 4.0" in credit_text
		and "pocket-se.info" in credit_text and "Freesound" in credit_text and "SIL Open Font License" in credit_text,
		"滚动名单包含音乐作者、链接、许可、环境声和字体")
	var roll_y := names.position.y
	await create_timer(1.0).timeout
	check(is_equal_approx(roundf(roll_y - names.position.y), 28.0), "名单持续缓慢向上滚动")
	press_key(KEY_X)
	check(await wait_for(func(): return session.flow.page == "finished") and not cg.visible
		and not session.view.has_node("EndingCredits"), "退出 CG 后进入结算，不重复显示名单")

	session.free()
	var result := change_scene_to_file(EPILOGUE)
	if not check(result == OK and await arrives_at(EPILOGUE), "单独加载终章场景"):
		quit(1)
		return
	await touch_final_door()
	cg = current_scene.get_node("EndingCG") as CanvasLayer
	check(cg.visible, "单独运行终章也能显示 CG")
	check(await wait_for(func(): return cg._can_dismiss) and not dialogue.is_open(), "单独运行时照常显示制作名单")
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
	return await wait_for(func(): return (current_scene != null and current_scene.scene_file_path == path
		and not has_group("scene_transition")))

func wait_for(predicate: Callable) -> bool:
	for i in 850:
		await process_frame
		if predicate.call():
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
	var release := event.duplicate() as InputEventKey
	release.pressed = false
	Input.parse_input_event(release)
	Input.flush_buffered_events()

func advance_dialogue() -> void:
	var dialogue := root.get_node("Dialogue")
	var index: int = dialogue._index
	for i in 12:
		if dialogue._closing or not dialogue.is_open() or dialogue._index != index:
			return
		press_key(KEY_ENTER)
		await frames(2)

func check(ok: bool, label: String) -> bool:
	print("PASS " if ok else "FAIL ", label)
	failures += int(not ok)
	return ok
