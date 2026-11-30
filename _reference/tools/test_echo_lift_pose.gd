extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func _frames(count: int) -> void:
	for i in count:
		await physics_frame

func run() -> void:
	var room: Node2D = load("res://scenes/levels/complete_room.tscn").instantiate()
	root.add_child(room)
	current_scene = room
	await _frames(10)
	var player := room.get_node("Player") as CharacterBody2D
	var manager: Node = room.get_node("EchoManager")
	# 让录完的虚影原地停留，避免淡出状态让托举失效。
	manager.echo_hold_duration = 10.0
	player.die()
	await _frames(90)
	assert(manager.echo_count() == 1)
	var echo := manager.get_child(0) as Node2D
	var body := echo.get_node("Body") as Sprite2D
	assert(body.texture.resource_path.begins_with("res://assets/echo/echo_move_"))
	assert(not body.texture.resource_path.ends_with("echo_move_20.png"))

	# 真实踩头：把玩家放到虚影头顶上方，让重力与单向碰撞触发 _refresh_support。
	var head := echo.global_position
	player.global_position = Vector2(head.x, head.y - 52.0)
	player.velocity = Vector2.ZERO
	await _frames(12)
	assert(echo.is_supporting_actor())
	assert(body.texture.resource_path.ends_with("echo_move_20.png"))

	# 离开头顶后恢复待机/行走/跳跃序列。
	player.global_position = Vector2(head.x + 100.0, head.y - 52.0)
	player.velocity = Vector2.ZERO
	await _frames(12)
	assert(not echo.is_supporting_actor())
	assert(not body.texture.resource_path.ends_with("echo_move_20.png"))
	print("ECHO_LIFT_POSE_PASS")
	quit()
