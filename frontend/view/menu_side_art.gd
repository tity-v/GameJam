extends Control
## 菜单插画沿用关卡的灰蓝墙面与深色描边，少量干笔刻画框边和掉漆。

const DARK := Color("#141d24")
const EDGE := Color("#6f8288")
const WALL := Color("#34454e")
const GLASS := Color("#576f79")

var is_window := false
var opening := 0.0:
	set(value):
		opening = value
		queue_redraw()

func _ready() -> void:
	custom_minimum_size = Vector2(224, 270)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	brush([Vector2(14, 225), Vector2(204, 229), Vector2(217, 234), Vector2(6, 239)], DARK)
	if is_window:
		_draw_window()
	else:
		_draw_door()

func _draw_window() -> void:
	brush([Vector2(25, 61), Vector2(200, 58), Vector2(195, 203), Vector2(22, 209)], DARK)
	brush([Vector2(34, 70), Vector2(190, 68), Vector2(188, 193), Vector2(32, 196)], GLASS)
	brush([Vector2(34, 154), Vector2(70, 141), Vector2(86, 145), Vector2(117, 121),
		Vector2(141, 131), Vector2(163, 119), Vector2(189, 138), Vector2(188, 193), Vector2(32, 196)], WALL)
	brush([Vector2(38, 101), Vector2(70, 88), Vector2(149, 78), Vector2(107, 94), Vector2(46, 117)],
		Color("#778c92"))
	brush([Vector2(106, 67), Vector2(115, 66), Vector2(115, 198), Vector2(104, 197)], DARK)
	brush([Vector2(32, 127), Vector2(192, 122), Vector2(191, 133), Vector2(32, 136)], DARK)
	brush([Vector2(23, 196), Vector2(199, 192), Vector2(205, 208), Vector2(18, 211)], WALL)
	brush([Vector2(25, 61), Vector2(122, 60), Vector2(147, 63), Vector2(27, 66)], EDGE)
	brush([Vector2(23, 198), Vector2(88, 197), Vector2(110, 199), Vector2(22, 202)], EDGE)

func _draw_door() -> void:
	brush([Vector2(50, 18), Vector2(177, 15), Vector2(181, 227), Vector2(46, 229)], DARK)
	brush([Vector2(56, 22), Vector2(172, 21), Vector2(174, 224), Vector2(51, 226)], WALL)
	brush([Vector2(61, 28), Vector2(166, 27), Vector2(168, 221), Vector2(59, 222)],
		Color("#1c2b34").lerp(Color("#647e84"), opening))
	brush([Vector2(65, 219), Vector2(166, 220), Vector2(200, 246), Vector2(102, 250)],
		Color(0.46, 0.58, 0.60, opening * 0.25))
	var end_x := lerpf(166.0, 96.0, opening)
	brush([Vector2(62, 29), Vector2(end_x, 27 + opening * 18.0),
		Vector2(end_x + 1, 220 + opening * 12.0), Vector2(60, 221)], DARK)
	brush([Vector2(66, 32), Vector2(end_x - 4, 31 + opening * 18.0),
		Vector2(end_x - 3, 216 + opening * 12.0), Vector2(64, 217)], Color("#40515a"))
	var slit := lerpf(77.0, 69.0, opening)
	brush([Vector2(slit, 60), Vector2(end_x - 13, 59 + opening * 14.0),
		Vector2(end_x - 13, 72 + opening * 14.0), Vector2(slit, 74)], DARK)
	var latch := Vector2(end_x - 14.0, 131.0 + opening * 10.0)
	draw_line(latch - Vector2(6, 0), latch + Vector2(3, -1), EDGE, 3.0, true)
	brush([Vector2(50, 18), Vector2(134, 16), Vector2(161, 19), Vector2(51, 22)], EDGE)
	brush([Vector2(65, 186), Vector2(69, 184), Vector2(67, 212), Vector2(64, 214)], EDGE)

func brush(points: PackedVector2Array, color: Color) -> void:
	draw_colored_polygon(points, color)
