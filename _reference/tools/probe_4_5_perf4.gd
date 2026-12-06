extends SceneTree
## 4-5 卡顿定位 v4：静置状态下逐项独立关闭，判断瓶颈在 CPU 还是填充率。

const SCENE := "res://scenes/levels/chapter_04_room_05.tscn"
const FRAMES := 200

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
	print("屏幕刷新率 %.1fHz  视口 %s" % [
		DisplayServer.screen_get_refresh_rate(), str(root.get_visible_rect().size)])
	room = load(SCENE).instantiate()
	root.add_child(room)
	meter = FrameMeter.new()
	root.add_child(meter)
	for i in 120:
		await process_frame

	await _m("① 原样")
	await _m("② 只关植被", func(): _foliage().set_physics_process(false); _foliage().visible = false)
	await _m("③ 只关机关", func(): room.get_node("Mechanisms").process_mode = Node.PROCESS_MODE_DISABLED)
	await _m("④ 只关黑幕", func(): room.get_node("Blackout").visible = false)
	await _m("⑤ 只关氛围", func(): room.get_node("Atmosphere").visible = false)
	await _m("⑥ 关掉所有装饰", func():
		room.get_node("BackgroundProps").visible = false
		room.get_node("EdgeDressing").visible = false
		room.get_node("Decor").visible = false)
	await _m("⑦ 内部渲染降到 640×352", func(): root.content_scale_size = Vector2i(640, 352))
	await _m("⑧ 再降 320×176", func(): root.content_scale_size = Vector2i(320, 176))
	quit(0)


func _foliage() -> Node:
	return room.get_node("World").get_node_or_null("FoliageSway")


func _m(label: String, off := Callable()) -> void:
	if off.is_valid():
		off.call()
	for i in 30:
		await process_frame
	meter.wall.clear()
	meter.active = true
	for i in FRAMES:
		await process_frame
	meter.active = false
	var s := meter.wall.duplicate()
	if s.is_empty():
		return
	s.sort()
	var sum := 0.0
	for v in s:
		sum += v
	print("%-22s 平均 %5.2f  p50 %5.2f  p95 %5.2f  → %4.0f fps" % [
		label, sum / s.size(), s[int(s.size() * 0.5)], s[int(s.size() * 0.95)], 1000.0 / (sum / s.size())])
