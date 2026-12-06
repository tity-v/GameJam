extends SceneTree
## 植被改动冒烟：四章各挑一关加载，确认脚本无报错、草叶数正常、窗口裁剪不把整关画空。

const SCENES := [
	"res://scenes/levels/chapter_01_room_01.tscn",
	"res://scenes/levels/chapter_02_room_03.tscn",
	"res://scenes/levels/chapter_03_room_02.tscn",
	"res://scenes/levels/chapter_04_room_01.tscn",
	"res://scenes/levels/chapter_04_room_05.tscn",
]

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var bad := 0
	for path in SCENES:
		var room: Node = load(path).instantiate()
		root.add_child(room)
		for i in 20:
			await process_frame
		var world := room.get_node_or_null("World")
		var f := world.get_node_or_null("FoliageSway") if world != null else null
		if f == null:
			print("SKIP  %s 无植被层" % path.get_file())
			room.queue_free()
			await process_frame
			continue
		var blades: int = f._blades.size()
		var win: Rect2 = f._drawn_win
		var visible_drawn := 0
		for b in f._blades:
			var bx: float = b["x"]
			if bx >= win.position.x and bx <= win.end.x:
				visible_drawn += 1
		var ok := blades > 0 and visible_drawn > 0 and win.size.x < 20000.0
		print("%s  %-28s 草叶 %4d  窗口内 %4d  窗口宽 %.0f" % [
			"PASS" if ok else "FAIL", path.get_file(), blades, visible_drawn, win.size.x])
		if not ok:
			bad += 1
		room.queue_free()
		await process_frame
	print("SMOKE %d/%d" % [SCENES.size() - bad, SCENES.size()])
	quit(1 if bad else 0)
