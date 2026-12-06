extends SceneTree
## 3-1 的验收：地形、随身照明、普通虚影和常开出口。

const ROOM := "res://scenes/levels/chapter_03_room_01.tscn"

var _pass := 0
var _fail := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var room := (load(ROOM) as PackedScene).instantiate()
	root.add_child(room)
	current_scene = room
	await _frames(8)

	var world := room.get_node("World") as TileMapLayer
	expect(world.get_cell_source_id(Vector2i(3, 18)) >= 0, "出生点下方有地形")

	var black := room.get_node("Blackout") as TileMapLayer
	expect(black.get_used_cells().size() == 880, "黑幕铺满 40×22")
	expect(black.personal_radii == Vector2(72, 100), "主角使用普通微光")

	expect(room.find_child("Specter", true, false) == null, "开局没有自动移动的虚影")
	expect(room.find_child("Gate", true, false) == null, "出口前已移除独立铁栅")
	var exit := room.get_node("Mechanisms/Exit")
	expect(exit.active, "出口常开")

	var p := room.get_node("Player") as CharacterBody2D
	expect(is_equal_approx(p.position.y, 532.0), "出生点站地面（576-44）")
	expect(p.is_on_floor(), "出生即落地")

	expect(p.carried_flashlight == null, "开局没有携带手电")
	expect(room.find_child("Pickup", true, false) == null, "3-1 没有可拾取的手电")

	# 不打火也能跳上 96px 台面（这一关的容错底线）
	p.position = Vector2(544, 532)
	await _frames(16)
	_key(KEY_D, true)
	await _frames(8)
	_key(KEY_SPACE, true)
	await _frames(12)
	_key(KEY_SPACE, false)
	await _frames(70)
	_key(KEY_D, false)
	expect(absf(p.position.y - 436.0) < 6.0, "裸跳能上 480 台面")
	expect(p.position.x > 608.0, "落点在台上（x>608）")

	_key(KEY_E, true)
	await _frames(2)
	_key(KEY_E, false)
	await _frames(95)
	expect(int(room.get_node("EchoManager").echo_count()) == 1, "E 仍能留下玩家虚影")

	p.position = Vector2(1080, 436)
	p.velocity = Vector2.ZERO
	await _frames(5)
	_key(KEY_D, true)
	await _frames(60)
	_key(KEY_D, false)
	expect(room.won, "走过原栅栏位置即可抵达出口（位置 %s）" % p.position)

	print("ROOM31 %d/%d" % [_pass, _pass + _fail])
	if _fail > 0:
		print("ROOM31_FAIL %d" % _fail)
	quit(1 if _fail else 0)


func expect(ok: bool, label: String) -> void:
	if ok:
		_pass += 1
		print("PASS ", label)
	else:
		_fail += 1
		print("FAIL ", label)


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _key(code: int, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.device = 0
	ev.physical_keycode = code
	ev.pressed = pressed
	Input.parse_input_event(ev)
