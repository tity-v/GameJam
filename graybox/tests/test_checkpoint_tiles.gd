extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func check(condition: bool, message: String) -> bool:
	if not condition:
		push_error(message)
		quit(1)
	return condition

func run() -> void:
	var room = preload("res://graybox/base_level.tscn").instantiate()
	var world: TileMapLayer = room.get_node("World")
	world.set_cell(Vector2i(7, 17), 3, Vector2i.ZERO, 2)
	world.set_cell(Vector2i(11, 17), 3, Vector2i.ZERO, 1)
	root.add_child(room)
	current_scene = room
	await frames(5)
	var actor = room.get_node("Player")
	var manager = room.get_node("EchoManager")
	var initial: Vector2 = actor.respawn_position
	Input.action_press("move_right")
	for i in 130:
		await physics_frame
		if actor.is_dead:
			break
	Input.action_release("move_right")
	var saved: Vector2 = actor.respawn_position
	if not check(actor.is_dead and saved.x > initial.x and saved.x < 256, "先触发瓦片存档旗，再碰到尖刺死亡"):
		return
	if not check(manager.echo_count() == 1, "尖刺死亡生成虚影"):
		return
	var first_origin: Vector2 = manager._echoes[0]._origin
	# 虚影按触旗后实际录制的位置回放，玩家的安全出生点离地 1px。
	if not check(first_origin.distance_to(saved) <= 1.0, "第一条虚影从存档旗附近开始录制"):
		return
	for frame in 120:
		await physics_frame
		if not actor.is_dead:
			break
	if not check(not actor.is_dead and actor.global_position == saved and manager._echoes[0].global_position == first_origin, "玩家从旗复活，虚影从录制起点重放"):
		return
	await frames(8)
	actor.die()
	if not check(manager.echo_count() == 2 and manager._echoes[1]._origin == saved, "第二条虚影从玩家本轮重生点开始录制"):
		return
	manager.reset_all()
	if not check(actor.global_position == initial and manager.echo_count() == 0, "R 复位出生点并清除虚影"):
		return
	print("PASS 瓦片存档、尖刺死亡、两次虚影起点、R 复位")
	quit()
