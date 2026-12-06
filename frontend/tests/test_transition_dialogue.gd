extends SceneTree
## 覆盖时钟动画、整屏揭幕和同一房间重试时的开场对话顺序。

const Overlay = preload("res://frontend/view/transition_overlay.gd")
const Session = preload("res://frontend/glue/session.gd")
const ROOM := "res://scenes/levels/chapterlevels/chapter_04_room_01.tscn"
var failures := 0
var swapped := false
var swapped_in_black := false
class TestStore extends "res://frontend/glue/store.gd":
	var data := {}
	func read_record(_name: String) -> Dictionary:
		return {"ok": true, "data": data.duplicate(true)}
	func write_record(_name: String, record: Dictionary) -> bool:
		data = record.duplicate(true)
		return true

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var dialogue := root.get_node("Dialogue")
	var previous_store = dialogue._story_store
	var test_store := TestStore.new()
	dialogue._story_store = test_store
	var session := Session.new()
	session.flow.setup(session.catalog.levels)
	for index in range(session.flow.levels.size() - 1):
		check(session.transition_kind(index, index + 1) == "cut", "关卡 %d 顺序切黑" % (index + 1))
	check(session.transition_plan(2, 2).kind == "cut", "重试切黑")
	session.free()

	for reduced in [false, true]:
		test_store.data.clear()
		swapped = false
		swapped_in_black = false
		var overlay := Overlay.new()
		root.add_child(overlay)
		overlay.play_clock_turn(Vector2(0.5, 0.5), swap_room.bind(overlay), Callable(), 2.0, 4.5, "测试", Color.WHITE, reduced)
		var clock_frames := 0
		while is_instance_valid(overlay):
			check(not dialogue.is_open(), "时钟和揭幕期间对话保持关闭", false)
			if swapped: clock_frames += 1
			await process_frame
		check(swapped_in_black and clock_frames > (25 if reduced else 60), "黑幕下换场且完整播完时钟")
		await wait_for_dialogue(dialogue)
		check(dialogue.is_open(), "时钟完成后播放开场对话")
		dialogue._close()
		# 两种时钟模式各自从未读状态开始。

	var fade := Overlay.new()
	root.add_child(fade)
	swapped_in_black = false
	fade.play_fade(swap_room.bind(fade))
	while is_instance_valid(fade):
		check(not dialogue.is_open(), "普通黑幕揭开前对话保持关闭", false)
		await process_frame
	check(swapped_in_black, "普通换关在整屏黑幕下完成")
	await wait_for_dialogue(dialogue)
	check(not dialogue.is_open(), "重试同一场景不会重播已读对话")
	dialogue._story_store = previous_store
	print("TRANSITION_DIALOGUE_FAILURES ", failures)
	quit(1 if failures else 0)

func swap_room(overlay: Control) -> void:
	swapped_in_black = overlay._iris_rect.material == null and is_equal_approx(overlay._iris_rect.modulate.a, 1.0)
	swapped = true
	change_scene_to_file(ROOM)

func wait_for_dialogue(dialogue: CanvasLayer) -> void:
	for i in 240:
		if dialogue.is_open(): return
		await process_frame

func check(ok: bool, message: String, print_success := true) -> void:
	if ok:
		if print_success: print("PASS ", message)
	else:
		if failures < 10: print("FAIL ", message)
		failures += 1
