extends SceneTree
## 植被改动验收：走动帧时间 + 草叶是否仍会被踩动。

const SCENE := "res://scenes/levels/chapter_04_room_05.tscn"
const FRAMES := 300

var room: Node
var meter: FrameMeter


class FrameMeter:
	extends Node
	var wall: Array[float] = []
	var active := false
	var _last := 0

	func _process(_d: float) -> void:
		var now := Time.get_ticks_usec()
		if active and _last > 0:
			wall.append(float(now - _last) / 1000.0)
		_last = now


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	room = load(SCENE).instantiate()
	root.add_child(room)
	meter = FrameMeter.new()
	root.add_child(meter)
	for i in 120:
		await process_frame

	await _m("静置", false)
	await _m("走动", true)
	_foliage().set_physics_process(false)
	await _m("走动·关植被", true)
	_foliage().set_physics_process(true)
	_check_bend()
	quit(0)


func _foliage() -> Node:
	return room.get_node("World/FoliageSway")


func _m(label: String, walk: bool) -> void:
	for i in 20:
		await process_frame
	if walk:
		Input.action_press("move_right")
	meter.wall.clear()
	meter.active = true
	for i in FRAMES:
		if walk and i % 60 == 30:
			Input.action_release("move_right")
		elif walk and i % 60 == 0:
			Input.action_press("move_right")
		await process_frame
	meter.active = false
	if walk:
		Input.action_release("move_right")

	var s := meter.wall.duplicate()
	s.sort()
	var sum := 0.0
	var over := 0
	for v in s:
		sum += v
		if v > 16.9:
			over += 1
	print("%-6s 平均 %5.2f  p50 %5.2f  p95 %5.2f  最差 %5.2f  掉帧 %3d/%d" % [
		label, sum / s.size(), s[int(s.size() * 0.5)], s[int(s.size() * 0.95)],
		s[s.size() - 1], over, s.size()])
	var line := ""
	for i in mini(150, meter.wall.size()):
		var v: float = meter.wall[i]
		line += "." if v < 9.0 else ("o" if v < 12.2 else ("O" if v < 16.9 else "#"))
	print("   " + line)


## 走完之后，玩家附近的草叶应该有非零 bend（说明踩踏仍然生效）。
func _check_bend() -> void:
	var f := _foliage()
	var player := room.get_node("Player") as Node2D
	var px := player.global_position.x
	var hit := 0
	var peak := 0.0
	for b in f._blades:
		var bx: float = b["x"]
		if absf(bx - px) < 120.0:
			hit += 1
			peak = maxf(peak, absf(float(b["bend"])))
	print("玩家附近草叶 %d 片，最大摆幅 %.2f  → %s" % [
		hit, peak, "PASS 仍在摆动" if peak > 0.0 else "FAIL 冻住了"])
	# 远处应当冻结（省算力的前提）
	var far := 0
	for b in f._blades:
		var bx: float = b["x"]
		if absf(bx - px) > 2400.0 and absf(float(b["bend"])) > 0.0:
			far += 1
	print("2400px 外仍在摆的草叶 %d 片 → %s" % [far, "PASS 已冻结" if far == 0 else "注意：有残留"])
