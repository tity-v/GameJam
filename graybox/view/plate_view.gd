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
	var w := sz.x
	var h := maxf(sz.y, 6.0)
	var base_y := sz.y
	var cx := w * 0.5
	var pal := ThemeUtil.palette(parent)

	var box_only: bool = (parent.get("accepts_boxes") == true) and (parent.get("accepts_player") == false)
	var badges := ThemeUtil.get_badges(parent, "switch")
	var strip_col: Color = Color("#f6c667") if box_only else pal.accent
	if not badges.is_empty():
		# 踏板光带略微呼应首个关联符文的颜色，一眼建立配对直觉。
		strip_col = strip_col.lerp(badges[0].color, 0.55)

	var breath := 0.88 + 0.12 * sin(_t * 3.0)
	var travel := 3.5 * (1.0 - _press)
	var pad_top := base_y - 5.5 - travel

	# 1. 激活时的柔和向上光幕与瞬间激活波纹
	if _press > 0.04:
		var glow_h := 16.0 * _press
		var glow_poly := PackedVector2Array([
			Vector2(5.0, pad_top), Vector2(w - 5.0, pad_top),
			Vector2(w - 1.0, pad_top - glow_h), Vector2(1.0, pad_top - glow_h),
		])
		draw_colored_polygon(glow_poly, Color(strip_col.r, strip_col.g, strip_col.b, 0.14 * _press * breath))
		draw_rect(Rect2(4.0, pad_top - 3.0, w - 8.0, 4.0), Color(strip_col.r, strip_col.g, strip_col.b, 0.24 * _press))

	if _pulse > 0.0:
		var spread := (1.0 - _pulse) * 14.0
		var py := pad_top - (1.0 - _pulse) * 9.0
		draw_line(
			Vector2(4.0 - spread * 0.5, py),
			Vector2(w - 4.0 + spread * 0.5, py),
			Color(1.0, 0.98, 0.92, _pulse * 0.72),
			1.5
		)

	# 2. 可活动踏板主体（带斜切倒角）
	var pad_pts := PackedVector2Array([
		Vector2(6.0, pad_top),
		Vector2(w - 6.0, pad_top),
		Vector2(w - 3.0, base_y - 2.0),
		Vector2(3.0, base_y - 2.0),
	])
	var pad_col: Color = pal.panel_base.lerp(strip_col, 0.22 * _press)
	draw_colored_polygon(pad_pts, pad_col)
	# 顶部高光能量条
	var lip_col: Color = pal.panel_hi.lerp(strip_col.lightened(0.28), 0.35 + 0.65 * _press)
	draw_line(Vector2(6.5, pad_top + 0.6), Vector2(w - 6.5, pad_top + 0.6), lip_col, 2.0)

	# 3. 贴地金属护座（压在最前方，稳稳接住地面）
	var housing := Rect2(0.0, base_y - 3.5, w, 4.5)
	draw_rect(housing, pal.frame_mid)
	draw_rect(Rect2(0.0, base_y - 5.5, 4.5, 6.5), pal.frame_mid)
	draw_rect(Rect2(w - 4.5, base_y - 5.5, 4.5, 6.5), pal.frame_mid)
	draw_rect(housing, pal.frame_dark, false, 1.0)
	draw_line(Vector2(1.0, base_y - 5.5), Vector2(4.0, base_y - 5.5), pal.frame_light, 1.0)
	draw_line(Vector2(w - 4.0, base_y - 5.5), Vector2(w - 1.0, base_y - 5.5), pal.frame_light, 1.0)

	# 若是「仅限箱子」压板，在底座左右肩部刻一对微小暖金箱角标识，替代旧版浮空方块
	if box_only and w >= 36.0:
		var bc := Color("#f6c667", 0.72 + 0.28 * _press)
		draw_rect(Rect2(7.0, base_y - 2.5, 4.0, 2.5), bc, false, 1.0)
		draw_rect(Rect2(w - 11.0, base_y - 2.5, 4.0, 2.5), bc, false, 1.0)

	# 4. 关联符文直接嵌在压板底座正中（略微凸起的精致铭牌凹槽）
	if not badges.is_empty():
		var r := 3.4
		var spacing := 9.5
		var badge_w := badges.size() * spacing + 5.0
		var badge_y := base_y - 1.0
		var plate := Rect2(cx - badge_w * 0.5, badge_y - r - 1.8, badge_w, r * 2.0 + 3.6)
		draw_rect(plate, Color(pal.frame_dark.r, pal.frame_dark.g, pal.frame_dark.b, 0.94))
		draw_rect(plate, Color(pal.frame_light.r, pal.frame_light.g, pal.frame_light.b, 0.5), false, 1.0)
		ThemeUtil.draw_badge_strip(self, Vector2(cx, badge_y), badges, r, spacing, false, _t)
