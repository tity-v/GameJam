@tool
extends RichTextEffect
## 逐字弹出：[dpop]…[/dpop]。reveal 由 dialogue.gd 每帧推进（单位：字）。
## 新字从上方 8px 落下并按 4 档透明度阶梯淡入，位移吸附到 2px（=像素字体 1 像素）。

var bbcode := "dpop"
var reveal := 1.0e9
const SPAN := 3.0

func _process_custom_fx(fx: CharFXTransform) -> bool:
	var age := reveal - float(fx.relative_index)
	if age <= 0.0:
		fx.visible = false
		return true
	var t := clampf(age / SPAN, 0.0, 1.0)
	if t >= 1.0:
		return true
	var k := (1.0 - t) * (1.0 - t)
	fx.offset.y += roundf(-8.0 * k / 2.0) * 2.0
	fx.color.a *= ceilf(t * 4.0) / 4.0
	return true
