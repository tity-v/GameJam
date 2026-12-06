@tool
extends Node2D
## 压力板的独立视觉与动效层（踩踏检测与信号仍在 plate.gd / pressure_plate.gd）。
## 外观：低矮贴地的石板金属底座 + 可平滑下压回弹的踏板 + 顶部微光能量条 + 触发瞬时波纹；
## 区分箱子专用板（暖琥珀刻纹）与人/影通用板（淡薄荷青刻纹）；
## 关联标识直接嵌在压板正面底座中央凹槽内，踩下时随机关同步点亮。

const ThemeUtil = preload("res://graybox/view/theme.gd")

var _t := 0.0
var _press := 0.0
var _pulse := 0.0
var _was_active := false


func _ready() -> void:
	var parent := get_parent()
	if parent != null:
		parent.set_meta(&"renders_own_badges", true)
		_was_active = parent.get("active") == true
		_press = 1.0 if _was_active else 0.0
		if not Engine.is_editor_hint():
			var patch := parent.get_node_or_null("Patch") as CanvasItem
			if patch != null:
				patch.visible = false


func _process(delta: float) -> void:
	_t += delta
	var parent := get_parent()
	var is_on: bool = false if Engine.is_editor_hint() else (parent != null and parent.get("active") == true)
	if is_on and not _was_active:
		_pulse = 1.0
	_was_active = is_on
	var target := 1.0 if is_on else 0.0
	var spd := 12.0 if is_on else 7.5
	_press = lerpf(_press, target, 1.0 - exp(-delta * spd))
	if _pulse > 0.0:
		_pulse = maxf(0.0, _pulse - delta * 2.6)
	queue_redraw()


func _draw() -> void:
	var parent := get_parent() as Node2D
	if parent == null or not "block_size" in parent:
		return
	var sz: Vector2 = parent.block_size
	var w := floorf(sz.x)
	var base_y := floorf(sz.y)
	var cx := floorf(w * 0.5)
	var pal := ThemeUtil.palette(parent)

	var box_only: bool = (parent.get("accepts_boxes") == true) and (parent.get("accepts_player") == false)
	var badges := ThemeUtil.get_badges(parent, "switch")
	var strip_col: Color = Color("#f6c667") if box_only else pal.accent
	if not badges.is_empty():
		# 踏板光带略微呼应首个关联符文的颜色，一眼建立配对直觉。
		strip_col = strip_col.lerp(badges[0].color, 0.55)

	var step_t := floorf(_t * 12.0) / 12.0
	var breath := 0.88 + 0.12 * sin(step_t * 3.0)
	var travel := roundf(4.0 * (1.0 - _press))
	var pad_top := base_y - 6.0 - travel

	# 1. 激活时的像素梯级光帘、上浮微尘与瞬间波纹
	if _press > 0.04 and w >= 14.0:
		var glow_h := floorf(14.0 * _press)
		for layer in 4:
			var lh := maxf(2.0, floorf(glow_h * (1.0 - float(layer) * 0.22)))
			var lpad := 4.0 + float(layer)
			ThemeUtil.draw_px_rect(self, lpad, pad_top - lh, maxf(2.0, w - lpad * 2.0), lh, Color(strip_col.r, strip_col.g, strip_col.b, 0.055 * _press * breath))
		ThemeUtil.draw_px_rect(self, 4.0, pad_top - 2.0, w - 8.0, 2.0, Color(strip_col.r, strip_col.g, strip_col.b, 0.28 * _press))
		for i in 2:
			var ph := fmod(step_t * 0.55 + float(i) * 0.5, 1.0)
			var mx := floorf(lerpf(8.0, maxf(9.0, w - 10.0), 0.3 + float(i) * 0.4))
			var my := floorf(pad_top - 2.0 - ph * 10.0)
			ThemeUtil.draw_px_rect(self, mx, my, 2.0, 2.0, Color(1.0, 0.98, 0.92, sin(ph * PI) * 0.65 * _press))

	if _pulse > 0.0:
		var spread := floorf((1.0 - _pulse) * 14.0)
		var py := floorf(pad_top - (1.0 - _pulse) * 9.0)
		ThemeUtil.draw_px_rect(self, 4.0 - spread * 0.5, py, maxf(4.0, w - 8.0 + spread), 2.0, Color(1.0, 0.98, 0.92, _pulse * 0.72))

	# 2. 像素阶梯切角活动踏板主体
	var pad_h := maxf(3.0, base_y - 2.0 - pad_top)
	var pad_col: Color = pal.panel_base.lerp(strip_col, 0.22 * _press)
	var lip_col: Color = pal.panel_hi.lerp(strip_col.lightened(0.28), 0.35 + 0.65 * _press)
	ThemeUtil.draw_px_rect(self, 5.0, pad_top - 1.0, maxf(4.0, w - 10.0), 1.0, pal.frame_dark)
	ThemeUtil.draw_px_rect(self, 3.0, pad_top, maxf(4.0, w - 6.0), pad_h, pal.frame_dark)
	ThemeUtil.draw_px_rect(self, 4.0, pad_top + 1.0, maxf(2.0, w - 8.0), maxf(1.0, pad_h - 1.0), pad_col)
	# 顶部 2px 发光能量条
	ThemeUtil.draw_px_rect(self, 6.0, pad_top, maxf(4.0, w - 12.0), 2.0, lip_col)
	# 中央防滑纹理像素点
	if w >= 24.0 and pad_h >= 4.0:
		for tx in range(10, int(w) - 10, 8):
			ThemeUtil.draw_px_rect(self, float(tx), pad_top + 3.0, 2.0, 1.0, Color(pal.frame_dark.r, pal.frame_dark.g, pal.frame_dark.b, 0.50))

	# 3. 贴地像素金属护座（压在最前方，稳稳接住地面）
	ThemeUtil.draw_px_rect(self, 0.0, base_y - 4.0, w, 5.0, pal.frame_dark)
	ThemeUtil.draw_px_rect(self, 1.0, base_y - 3.0, w - 2.0, 3.0, pal.frame_mid)
	ThemeUtil.draw_px_rect(self, 0.0, base_y - 6.0, 5.0, 7.0, pal.frame_dark)
	ThemeUtil.draw_px_rect(self, 1.0, base_y - 5.0, 3.0, 5.0, pal.frame_mid)
	ThemeUtil.draw_px_rect(self, 1.0, base_y - 5.0, 3.0, 1.0, pal.frame_light)
	ThemeUtil.draw_px_rect(self, w - 5.0, base_y - 6.0, 5.0, 7.0, pal.frame_dark)
	ThemeUtil.draw_px_rect(self, w - 4.0, base_y - 5.0, 3.0, 5.0, pal.frame_mid)
	ThemeUtil.draw_px_rect(self, w - 4.0, base_y - 5.0, 3.0, 1.0, pal.frame_light)

	# 若是「仅限箱子」压板，在底座左右肩部刻一对 4x3 像素暖金箱角标识
	if box_only and w >= 36.0:
		var bc := Color("#f6c667", 0.78 + 0.22 * _press)
		ThemeUtil.draw_px_rect(self, 7.0, base_y - 3.0, 4.0, 1.0, bc)
		ThemeUtil.draw_px_rect(self, 7.0, base_y - 1.0, 4.0, 1.0, bc)
		ThemeUtil.draw_px_rect(self, 7.0, base_y - 3.0, 1.0, 3.0, bc)
		ThemeUtil.draw_px_rect(self, 10.0, base_y - 3.0, 1.0, 3.0, bc)
		ThemeUtil.draw_px_rect(self, w - 11.0, base_y - 3.0, 4.0, 1.0, bc)
		ThemeUtil.draw_px_rect(self, w - 11.0, base_y - 1.0, 4.0, 1.0, bc)
		ThemeUtil.draw_px_rect(self, w - 11.0, base_y - 3.0, 1.0, 3.0, bc)
		ThemeUtil.draw_px_rect(self, w - 8.0, base_y - 3.0, 1.0, 3.0, bc)

	# 4. 关联符文直接嵌在压板底座正中（整像素精致铭牌）
	if not badges.is_empty():
		var r := 3.4
		var spacing := 9.0
		var badge_w := floorf(badges.size() * spacing + 6.0)
		var badge_y := floorf(base_y - 1.0)
		var px0 := floorf(cx - badge_w * 0.5)
		var py0 := floorf(badge_y - 5.0)
		var ph := 10.0
		var rim := Color(pal.frame_light.r, pal.frame_light.g, pal.frame_light.b, 0.56)
		ThemeUtil.draw_px_rect(self, px0, py0, badge_w, ph, Color(pal.frame_dark.r, pal.frame_dark.g, pal.frame_dark.b, 0.94))
		ThemeUtil.draw_px_rect(self, px0, py0, badge_w, 1.0, rim)
		ThemeUtil.draw_px_rect(self, px0, py0 + ph - 1.0, badge_w, 1.0, rim)
		ThemeUtil.draw_px_rect(self, px0, py0, 1.0, ph, rim)
		ThemeUtil.draw_px_rect(self, px0 + badge_w - 1.0, py0, 1.0, ph, rim)
		ThemeUtil.draw_badge_strip(self, Vector2(cx, badge_y), badges, r, spacing, false, _t)
