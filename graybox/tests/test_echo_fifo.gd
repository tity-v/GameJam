extends SceneTree

const ROOM := "res://scenes/levels/chapter_04_room_05.tscn"
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.get_node("Dialogue").set_process(false)
	if change_scene_to_file(ROOM) != OK:
		quit(1)
		return
	await scene_changed
	await frames(10)
	var player := current_scene.get_node("Player") as CharacterBody2D
	var manager := current_scene.get_node("EchoManager")
	check(manager.max_echoes() == 3, "第四章第五关上限是三个")
	for i in 3:
		await frames(8)
		player.die(true)
		await frames(20)
	if manager.echo_count() != 3:
		check(false, "三次正常死亡留下三个虚影")
		quit(1)
		return

	await frames(110)
	var gone: Node2D = manager._echoes[0]
	var next: Node2D = manager._echoes[1]
	var newest: Node2D = manager._echoes[2]
	check(gone.is_gone(), "最老的虚影已淡出画面")
	player.die(true)
	check(manager.echo_count() == 3 and manager._echoes[0] == next
		and manager._echoes[1] == newest and gone.is_queued_for_deletion(), "普通死亡会替换最早的一条录像")
	await frames(25)

	player.set_physics_process(false)
	var first_remaining: Node2D = manager._echoes[0]
	var retained_origin: Vector2 = manager._origin
	var retained_trail: PackedVector2Array = manager._trail.duplicate()
	var flag := current_scene.get_node("Mechanisms/Flag_Z2") as Area2D
	player.global_position = flag.global_position - Vector2(11, 30)
	await frames(5)
	check(manager._checkpoint == flag and retained_trail.size() >= 2
		and manager._trail.size() < 2, "实际触旗后新段尚不足两帧")
	player.die(true)
	var recorded: Node2D = manager._echoes.back()
	check(manager.echo_count() == 3 and first_remaining.is_queued_for_deletion()
		and recorded.frames == retained_trail and recorded._origin == retained_origin,
		"刚存档就死亡仍保留本轮有效录像，并替换最老虚影")

	player.respawn()
	player.set_physics_process(true)
	await frames(8)
	await tap_q()
	var previous: Array = manager._echoes.duplicate()
	check(manager.is_recording_paused(), "第一次短按 Q 暂停记录")
	await tap_q()
	await frames(8)
	check(manager.is_recording_paused() and manager._trail.is_empty() and manager._echoes == previous, "再次短按 Q 仍暂停记录，已有虚影保持原顺序")
	player.die(true)
	check(manager._echoes == previous, "暂停录像后的死亡保留现有三个虚影")
	await frames(24)
	check(not player.is_dead and manager.is_recording(), "复活后恢复正常记录")
	var oldest: Node2D = manager._echoes.front()
	player.die(true)
	check(manager.echo_count() == 3 and oldest.is_queued_for_deletion(), "复活后录下的新虚影正确替换最老虚影")
	await frames(22)

	await tap_q()
	var keep: Array = manager._echoes.slice(0, 2)
	q_key(true)
	await frames(37)
	q_key(false)
	await frames(2)
	check(manager._echoes == keep and manager.is_recording_paused(), "长按 Q 只移除最新虚影，暂停记录保持")
	manager.reset_all()
	check(manager.is_recording() and manager.echo_count() == 0, "重置本关清除虚影并恢复记录")
	print("ECHO_FIFO_FAILURES ", failures)
	quit(1 if failures else 0)

func tap_q() -> void:
	q_key(true)
	await frames(2)
	q_key(false)
	await frames(2)

func q_key(pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_Q
	event.physical_keycode = KEY_Q
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	failures += int(not ok)
