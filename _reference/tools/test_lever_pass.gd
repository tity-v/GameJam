extends SceneTree
## 实际输入验证拉杆的单向通行、短推回弹、持续施力、虚影回放与复位。

const ROOM := "res://_reference/tools/fixtures/lever_pass_room.tscn"
const ECHO := preload("res://scenes/echo/echo.tscn")
## room_03 的杆在 (992,573)，地形顶 576；玩家 32×44，脚底贴地时 origin y = 532
const LEVER_X := 992.0
const START_X := 1040.0

var room: Node2D
var player: CharacterBody2D
var lever: Node2D
var actions := PackedVector2Array()
var capturing := false
var rec_origin := Vector2.ZERO
var rec_velocity := Vector2.ZERO
var rec_motion := PackedFloat32Array()


func _initialize() -> void:
	call_deferred("run")


func frames(count: int) -> void:
	for i in count:
		await physics_frame


func check(condition: bool, message: String) -> void:
	if not condition:
		push_error(message)
		quit(1)
		assert(condition, message)
	print("PASS ", message)


func _on_movement_input(axis: float, pressed: bool, released: bool) -> void:
	if capturing:
		actions.append(Vector2(axis, int(pressed) | (int(released) << 1)))


func build() -> void:
	if room != null and is_instance_valid(room):
		room.queue_free()
		room = null
	room = load(ROOM).instantiate()
	root.add_child(room)
	current_scene = room
	player = room.get_node("Player")
	lever = room.get_node("Mechanisms/Lever")
	player.hide()  # 先藏起来，避免未激活时被机关当成"站在那里的人"


func _blocks_from_right() -> bool:
	return player.test_move(Transform2D(0.0, Vector2(1030, 531.9)), Vector2(-60, 0))

func _blocks_from_left() -> bool:
	return player.test_move(Transform2D(0.0, Vector2(936, 531.9)), Vector2(80, 0))


func run() -> void:
	build()
	await frames(3)
	check(_blocks_from_right() and not _blocks_from_left(), "右倾时只在右侧提供推杆阻力")
	player.show()
	player.global_position = Vector2(936, 532)
	player.velocity = Vector2.ZERO
	Input.action_press("move_right")
	await frames(35)
	Input.action_release("move_right")
	check(not lever.active and player.global_position.x > LEVER_X + 30.0, "反向走过不绊脚，也不拨杆")

	player.global_position = Vector2(LEVER_X + 4.0, 532)
	player.velocity = Vector2.ZERO
	var arm := lever.get_node("Arm") as Node2D
	Input.action_press("move_left")
	await frames(3)
	var early_angle := arm.rotation
	await frames(3)
	var pushed_angle := arm.rotation
	check(not lever.active and 0.0 < pushed_angle and pushed_angle < early_angle and early_angle < PI / 4.0,
		"短推期间手柄逐步抬起，停在中线前")
	Input.action_release("move_left")
	await frames(3)
	check(pushed_angle < arm.rotation and arm.rotation < PI / 4.0, "松手中途的手柄角度平滑回到原侧")
	await frames(10)
	check(not lever.active and is_equal_approx(arm.rotation, PI / 4.0), "松手后手柄完全回到起始位置")

	player.global_position = Vector2(START_X, 532)
	player.velocity = Vector2.ZERO
	await frames(6)

	actions = PackedVector2Array()
	rec_origin = player.global_position
	rec_velocity = player.velocity
	rec_motion = player.capture_motion()
	capturing = true
	player.movement_input.connect(_on_movement_input)

	Input.action_press("move_left")
	var flipped_at := -1
	for f in 120:
		await physics_frame
		if lever.active and flipped_at < 0:
			flipped_at = f
		# 一直走到杆左侧 60px 以上，确实"穿过去了"
		if player.global_position.x < LEVER_X - 60.0:
			break
	Input.action_release("move_left")
	capturing = false
	await frames(6)

	check(flipped_at >= 0, "玩家推杆把杆拨过去了")
	check(player.global_position.x < LEVER_X - 40.0,
		"玩家穿到了杆左侧（x=%.1f，杆 %.0f）" % [player.global_position.x, LEVER_X])
	check(not _blocks_from_right() and _blocks_from_left(), "双向杆拨动后交换施力侧")

	await frames(30)
	check(not _blocks_from_right(), "玩家走远后，原方向仍可通行")

	# ---------- 4 虚影重放同一段能穿过去 ----------
	var passed := actions.size()
	player.hide()
	player.global_position = Vector2(100, 532)
	await frames(4)

	var ghost: Node2D = ECHO.instantiate()
	room.add_child(ghost)
	await physics_frame
	ghost.setup_actions(actions.duplicate(), rec_origin, rec_velocity, player, rec_motion)
	ghost.reset()
	await frames(1)
	for i in passed + 10:
		await physics_frame
		ghost.advance(1.0 / 60.0)
	check(ghost.global_position.x < LEVER_X - 40.0,
		"虚影重放同一段能穿过杆（停在 %.1f，玩家当时 %.1f）" % [
			ghost.global_position.x, player.global_position.x])
	check(lever.active, "虚影穿过时没有把杆误拨回去")

	lever.reset_mechanism()
	await frames(2)
	check(_blocks_from_right() and not _blocks_from_left(), "复位恢复初始方向")

	lever.latch_active = true
	ghost.reset()
	for i in passed:
		await physics_frame
		ghost.advance(1.0 / 60.0)
	await frames(2)
	check(lever.active and ghost.global_position.x < LEVER_X - 40.0, "虚影能自己持续施力拨动锁存杆并穿过")
	check(not _blocks_from_right() and not _blocks_from_left(), "锁存杆拨过去后双侧畅通")

	lever.latch_active = false
	lever.reset_mechanism()
	lever.scale.x = -1
	await frames(2)
	check(not _blocks_from_right() and _blocks_from_left(), "水平翻转同步交换碰撞方向")

	print("\nALL_LEVER_PASS_OK")
	quit()
