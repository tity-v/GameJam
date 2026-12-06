@tool
extends PanelContainer
## 像素风底板（对话框 / 头像框共用）。
## 所有图形都画在 px 屏幕像素一格的网格上：阶梯圆角、外描边、亮边、内暗缝、底部抖动阴影。
## 子节点照常由 PanelContainer 排版，内边距交给 StyleBoxEmpty 的 content_margin。

@export var px := 4:
	set(v):
		px = maxi(1, v)
		queue_redraw()
@export var fill := Color(0.055, 0.075, 0.115, 0.96)
@export var edge := Color(0.56, 0.68, 0.82, 1)
@export var edge_hi := Color(0.84, 0.91, 0.98, 1)
@export var outline := Color(0.016, 0.022, 0.035, 1)
@export var drop_shadow := true
@export var dither_rows := 3

## 由 dialogue.gd 每帧设置（只有主对话框用）
var chip_target: Control
var chip_fill := Color(0.12, 0.16, 0.24, 1)
var chip_accent := Color(0.86, 0.76, 0.52, 1)
var arrow_visible := false
var arrow_bounce := 0

func _draw() -> void:
	var w := int(size.x / px)
	var h := int(size.y / px)
	if w < 8 or h < 8:
		return
	if drop_shadow:
		_notched(Rect2i(1, 2, w, h), 2, Color(0, 0, 0, 0.42))
	_notched(Rect2i(0, 0, w, h), 2, outline)
	_notched(Rect2i(1, 1, w - 2, h - 2), 2, edge)
	_cells(Rect2i(3, 1, w - 6, 1), edge_hi)          # 顶部高光
	_cells(Rect2i(1, 3, 1, h - 6), edge_hi.lerp(edge, 0.5))  # 左侧次高光
	_notched(Rect2i(2, 2, w - 4, h - 4), 1, outline)
	_notched(Rect2i(3, 3, w - 6, h - 6), 1, fill)
	_cells(Rect2i(4, 3, w - 8, 1), fill.lightened(0.07))  # 内顶微亮
	# 底部棋盘抖动，越往下越密
	var dark := fill.darkened(0.45)
	for r in dither_rows:
		var y := h - 4 - r
		var step := 2 if r == 0 else 4
		for x in range(4 + (r % 2), w - 4, step):
			_cells(Rect2i(x, y, 1, 1), dark)
	_draw_chip()
	_draw_arrow(w, h)

## 名字小标签：贴在名字 Label 背后，吸附到像素网格
func _draw_chip() -> void:
	if chip_target == null or not chip_target.is_visible_in_tree():
		return
	var inv := get_global_transform().affine_inverse()
	var p: Vector2 = inv * chip_target.global_position
	var x0 := int(floor(p.x / px)) - 3
	var y0 := int(floor(p.y / px))
	var cw := int(ceil(chip_target.size.x / px)) + 6
	var ch := int(ceil(chip_target.size.y / px))
	_notched(Rect2i(x0, y0, cw, ch), 1, chip_fill)
	_cells(Rect2i(x0, y0 + 1, 1, ch - 2), chip_accent)
	_cells(Rect2i(x0 + 2, y0 + ch, cw - 3, 1), chip_fill.darkened(0.5))

## 右下角跳动的继续箭头（5-3-1 像素三角）
func _draw_arrow(w: int, h: int) -> void:
	if not arrow_visible:
		return
	var x := w - 11
	var y := h - 9 + arrow_bounce
	_cells(Rect2i(x, y + 1, 5, 1), outline)
	_cells(Rect2i(x, y, 5, 1), edge_hi)
	_cells(Rect2i(x + 1, y + 1, 3, 1), edge_hi)
	_cells(Rect2i(x + 2, y + 2, 1, 1), edge_hi)
	_cells(Rect2i(x + 1, y + 2, 1, 1), outline)
	_cells(Rect2i(x + 3, y + 2, 1, 1), outline)
	_cells(Rect2i(x + 2, y + 3, 1, 1), outline)

func _cells(r: Rect2i, c: Color) -> void:
	if r.size.x <= 0 or r.size.y <= 0:
		return
	draw_rect(Rect2(Vector2(r.position * px), Vector2(r.size * px)), c)

## 阶梯圆角矩形：第 i 行（i < n）两侧各缩进 n - i 格
func _notched(r: Rect2i, n: int, c: Color) -> void:
	if r.size.x <= n * 2 or r.size.y <= n * 2:
		_cells(r, c)
		return
	for i in n:
		var inset := n - i
		_cells(Rect2i(r.position.x + inset, r.position.y + i, r.size.x - inset * 2, 1), c)
		_cells(Rect2i(r.position.x + inset, r.end.y - 1 - i, r.size.x - inset * 2, 1), c)
	_cells(Rect2i(r.position.x, r.position.y + n, r.size.x, r.size.y - n * 2), c)
