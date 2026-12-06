extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func check(condition: bool, message: String) -> bool:
	if not condition:
		push_error(message)
		quit(1)
	return condition

func wait_for_respawn(player: CharacterBody2D) -> bool:
	for frame in 120:
		await physics_frame
		if not player.is_dead:
			return true
	return false

func run() -> void:
	var room = preload("res://graybox/base_level.tscn").instantiate()
	var world: TileMapLayer = room.get_node("World")
	world.set_cell(Vector2i(7, 17), 3, Vector2i.ZERO, 2)
	root.add_child(room)
	current_scene = room
	for i in 5:
		await physics_frame
	var player = room.get_node("Player")
	var manager = room.get_node("EchoManager")
	Input.action_press("move_right")
	for i in 95:
		await physics_frame
	Input.action_release("move_right")
	if not check(player.respawn_position.x > 200, "玩家经过第一面存档旗"):
		return
	var first_flag = manager._checkpoint
	player.die()
	if not check(manager.echo_count() == 1, "死亡后生成一条虚影"):
		return
	# 录像已生成后再放第二面旗，确保只有虚影会经过它。
	world.set_cell(Vector2i(9, 17), 3, Vector2i.ZERO, 2)
	if not check(await wait_for_respawn(player), "玩家从第一面旗复活"):
		return
	var first_spawn: Vector2 = player.global_position
	var reached := false
	for i in 100:
		await physics_frame
		if player.respawn_position.x > first_spawn.x + 32:
			reached = true
			break
	# 重生点在地面上方留了 1px，站稳时只会下落这段距离。
	if not check(reached and player.global_position.distance_to(first_spawn) <= 1.0, "虚影触旗应更新存档，玩家留在原地"):
		return
	var saved: Vector2 = player.respawn_position
	var first_flag_reactivated := [false]
	first_flag.activated.connect(func(): first_flag_reactivated[0] = true)
	player.die()
	if not check(await wait_for_respawn(player), "玩家从第二面旗复活"):
		return
	if not check(player.global_position.is_equal_approx(saved), "本体应从虚影激活的旗帜重生"):
		return
	for i in 8:
		await physics_frame
	if not check(not first_flag_reactivated[0] and player.respawn_position.is_equal_approx(saved), "从第一面旗出发的虚影重放时不能把存档改回出生旗"):
		return
	manager.reset_all()
	print("PASS 虚影触旗存档与本体重生")
	quit()
