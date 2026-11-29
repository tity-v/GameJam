@tool
extends Node2D
## 出口（exit / open_exit）的独立视觉与动效层（通关触发逻辑仍在 open_exit.gd / level_exit.gd）。
## 外观：呼应通关门插画（ui_result_door）的拱顶石板门框；
## 未开启时呈深沉百叶暗门，开启后溢散出温润奶白薄荷/微金色柔光、地面斜向光影与缓升光尘。

const ThemeUtil = preload("res://graybox/view/theme.gd")

var _t := 0.0
var _open_blend := 0.0


func _ready() -> void:
	var parent := get_parent()
	if parent != null:
		parent.set_meta(&"renders_own_badges", true)
		_open_blend = 1.0 if parent.get("active") == true else 0.0
		if not Engine.is_editor_hint():
			var patch := parent.get_node_or_null("Patch") as CanvasItem
			if patch != null:
				patch.visible = false


func _process(delta: float) -> void:
	_t += delta
	var parent := get_parent()
	var is_open: bool = true if Engine.is_editor_hint() else (parent != null and parent.get("active") == true)
	_open_blend = move_toward(_open_blend, 1.0 if is_open else 0.0, delta * 3.2)
	queue_redraw()


func _draw() -> void:
	var parent := get_parent() as Node2D
	if parent == null or not "block_size" in parent:
		return
	var sz: Vector2 = parent.block_size
	var w := sz.x
	var h := sz.y
	var cx := w * 0.5
	var pal := ThemeUtil.palette(parent)
	var breath := 0.88 + 0.12 * sin(_t * 2.4)
	var lit := _open_blend

	# 1. 开启时的柔和外溢环境光晕 + 脚底微光池（极具邀请感）
	if lit > 0.02:
		var glow_col: Color = pal.accent.lerp(Color("#fff2cf"), 0.52)
		draw_circle(Vector2(cx, h * 0.52), maxf(w, h) * 0.72 * breath, Color(glow_col.r, glow_col.g, glow_col.b, 0.09 * lit))
		draw_circle(Vector2(cx, h * 0.55), maxf(w, h) * 0.44 * breath, Color(glow_col.r, glow_col.g, glow_col.b, 0.15 * lit))
		# 门槛向外洒出的梯形柔光带
		var spill := PackedVector2Array([
			Vector2(4.0, h), Vector2(w - 4.0, h),
			Vector2(w + 10.0, h + 6.0), Vector2(-10.0, h + 6.0),
		])
		draw_colored_polygon(spill, Color(glow_col.r, glow_col.g, glow_col.b, 0.18 * lit * breath))

	# 2. 外建筑门框（石板青/章节岩色 + 顶楣石阶 + 细腻描边）
	var frame := Rect2(-2.0, -3.0, w + 4.0, h + 3.0)
	draw_rect(frame, pal.frame_mid)
	# 顶部檐帽
	draw_rect(Rect2(-4.0, -5.0, w + 8.0, 4.0), pal.frame_light)
	draw_line(Vector2(-4.0, -5.0), Vector2(w + 4.0, -5.0), Color(pal.panel_hi, 0.8), 1.0)
	draw_rect(frame, pal.frame_dark, false, 1.2)
	# 左右柱脚底座
	draw_rect(Rect2(-3.5, h - 5.0, 6.0, 5.0), pal.frame_dark)
	draw_rect(Rect2(w - 2.5, h - 5.0, 6.0, 5.0), pal.frame_dark)

	# 3. 门洞内部（微拱顶矩形）
	var inset := Rect2(4.0, 4.0, maxf(4.0, w - 8.0), maxf(8.0, h - 4.0))
	var dark_in: Color = pal.frame_dark.darkened(0.25)
	draw_rect(inset, dark_in)

	if lit < 0.99:
		# 锁定态：深色百叶暗门板 + 水平折痕
		var shut_a := 1.0 - lit
		var slat_col := Color(pal.panel_base.r, pal.panel_base.g, pal.panel_base.b, 0.55 * shut_a)
		draw_rect(inset.grow(-1.0), slat_col)
		var y := inset.position.y + 8.0
		while y < inset.end.y - 4.0:
			draw_line(Vector2(inset.position.x + 2.0, y), Vector2(inset.end.x - 2.0, y), Color(dark_in, 0.7 * shut_a), 1.2)
			y += 9.0

	if lit > 0.02:
		# 开启态：分层竖向柔光渐变（上层淡石板薄荷、底层温润奶金，柔和不刺眼）
		var top_col: Color = pal.accent.lerp(Color("#d9ece6"), 0.38)
		var bot_col: Color = Color("#f6e7c4").lerp(pal.warm, 0.25)
		var bands := 7
		for i in bands:
			var t0 := float(i) / float(bands)
			var t1 := float(i + 1) / float(bands)
			var col := top_col.lerp(bot_col, t0)
			var br := Rect2(
				inset.position.x + 1.0,
				lerpf(inset.position.y, inset.end.y, t0),
				inset.size.x - 2.0,
				(t1 - t0) * inset.size.y + 0.5
			)
			draw_rect(br, Color(col.r, col.g, col.b, (0.64 + 0.18 * breath) * lit))
		# 门洞中心柔和高光竖带
		var core_w := maxf(4.0, inset.size.x * 0.44)
		draw_rect(
			Rect2(cx - core_w * 0.5, inset.position.y + 5.0, core_w, inset.size.y - 5.0),
			Color(1.0, 0.98, 0.92, 0.30 * lit * breath)
		)
		# 门内缓缓上升的微光尘埃（4 颗）
		for i in 4:
			var ph := fmod(_t * 0.38 + i * 0.27, 1.0)
			var mx := cx + sin(_t * 1.4 + i * 2.1) * (inset.size.x * 0.28)
			var my := lerpf(inset.end.y - 4.0, inset.position.y + 6.0, ph)
			var ma := sin(ph * PI) * 0.85 * lit
			draw_circle(Vector2(mx, my), 1.35, Color(1.0, 0.99, 0.92, ma))

	# 4. 顶楣中央菱形檐徽（未开启呈暗银，开启呈明亮薄荷金星）
	var crest := Vector2(cx, -1.0)
	draw_circle(crest, 4.2, pal.frame_dark)
	var crest_col: Color = pal.frame_light.lerp(Color("#fff3d1"), lit)
	if lit > 0.1:
		draw_circle(crest, 7.5 * breath, Color(crest_col.r, crest_col.g, crest_col.b, 0.22 * lit))
	ThemeUtil.draw_rune_glyph(self, crest, ThemeUtil.RuneShape.STAR, 3.2, crest_col, lit > 0.5)

	# 门槛微光底线
	draw_line(Vector2(2.0, h - 0.5), Vector2(w - 2.0, h - 0.5), pal.panel_hi.lerp(Color("#fff7df"), lit), 1.5)
