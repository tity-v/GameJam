extends SceneTree
## 4-5 卡顿定位 v5：机关与植被逐项独立关闭（每次测量后恢复），算出各自耗时。

const SCENE := "res://scenes/levels/chapter_04_room_05.tscn"
const FRAMES := 150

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

	var base := await _m("① 原样")
	print("   ↑ 基准 %.2fms，下面各项是「只关这一项」的差" % base)

	await _diff("植被·只停更新", base, func(v):
		var f := room.get_node("World/FoliageSway")
		f.set_physics_process(v))
	await _diff("植被·只停绘制", base, func(v):
		room.get_node("World/FoliageSway").visible = v)
	await _diff("植被·全关", base, func(v):
		var f := room.get_node("World/FoliageSway")
		f.set_physics_process(v)
		f.visible = v)

	for entry in [
		["存档旗", "res://graybox/glue/checkpoint.gd"],
		["门", "res://graybox/glue/door.gd"],
		["压力板", "res://graybox/glue/pressure_plate.gd"],
		["传送门", "res://graybox/glue/portal.gd"],
		["光感应板", "res://scenes/levels/chapter_03/light_sensor.gd"],
		["光束", "res://graybox/glue/sunbeam.gd"],
		["拉杆", "res://graybox/glue/lever.gd"],
		["箱子", "res://graybox/glue/box.gd"],
		["回声墙", "res://graybox/glue/echo_wall.gd"],
	]:
		await _diff("机关·%s" % entry[0], base, func(v): _toggle(entry[1], v))

	await _diff("虚影管理器", base, func(v):
		room.get_node("EchoManager").process_mode = Node.PROCESS_MODE_INHERIT if v else Node.PROCESS_MODE_DISABLED)
	quit(0)


func _toggle(script_path: String, on: bool) -> void:
	var count := 0
	for n in room.get_node("Mechanisms").get_children():
		var s: Variant = n.get_script()
		if s != null and s.resource_path == script_path:
			n.set_physics_process(on)
			n.set_process(on)
			count += 1
	return


func _m(label: String, off := Callable()) -> float:
	if off.is_valid():
		off.call()
	for i in 25:
		await process_frame
	meter.wall.clear()
	meter.active = true
	for i in FRAMES:
		await process_frame
	meter.active = false
	var s := meter.wall.duplicate()
	if s.is_empty():
		return 0.0
	s.sort()
	var sum := 0.0
	for v in s:
		sum += v
	var avg := sum / s.size()
	print("%-22s 平均 %5.2f  p50 %5.2f  → %4.0f fps" % [label, avg, s[int(s.size() * 0.5)], 1000.0 / avg])
	return avg


func _diff(label: String, base: float, toggle: Callable) -> void:
	toggle.call(false)
	var avg := await _m(label)
	toggle.call(true)
	for i in 10:
		await process_frame
	print("   └ 省下 %.2fms" % (base - avg))
