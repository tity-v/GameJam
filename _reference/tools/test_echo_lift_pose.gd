extends SceneTree

func _initialize() -> void:
	call_deferred("run")

func _visual_center_x(body: Sprite2D) -> float:
	var tex := body.texture
	var img := tex.get_image()
	var used := img.get_used_rect()
	var raw_cx := float(used.position.x) + float(used.size.x) * 0.5
	var local_cx := float(tex.get_width()) - raw_cx if body.flip_h else raw_cx
	return body.global_position.x + local_cx * absf(body.scale.x)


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
	var lift_path: String = body.texture.resource_path
	assert(lift_path.begins_with("res://assets/echo/lift_idle/") or lift_path.ends_with("echo_move_20.png"))

	# 持续托举 120 帧：渲染视觉中心应与虚影中心稳定对齐（<0.5px），且不会 6Hz 狂闪。
	var switches := 0
	var prev_path := lift_path
	var prev_cx := _visual_center_x(body)
	for i in 120:
		await physics_frame
		assert(echo.is_supporting_actor())
		var cur_path := body.texture.resource_path
		if cur_path != prev_path:
			switches += 1
			prev_path = cur_path
		var cur_cx := _visual_center_x(body)
		assert(absf(cur_cx - (echo.global_position.x + 11.0)) < 0.5)
		assert(absf(cur_cx - prev_cx) < 0.5)
		prev_cx = cur_cx
	assert(switches <= 2)

	# 离开头顶后恢复待机/行走/跳跃序列。
	player.global_position = Vector2(head.x + 100.0, head.y - 52.0)
	player.velocity = Vector2.ZERO
	await _frames(12)
	assert(not echo.is_supporting_actor())
	assert(body.texture.resource_path.begins_with("res://assets/echo/echo_move_"))
	assert(not body.texture.resource_path.ends_with("echo_move_20.png"))
	print("ECHO_LIFT_POSE_PASS")
	quit()
