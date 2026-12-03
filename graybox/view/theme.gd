extends RefCounted
## 灰盒机关统一美术主题与「组件本体关联符文」绘制工具（纯视觉模块，零玩法逻辑）。
##
## 设计方向：
## - 贴合主菜单的手绘石板青/米白/淡薄荷气质，并随章节微调金属与石材基调，
##   让门、出口、压板、传送门、拉杆、箱子、平台、存档旗融入《蔚蓝》式的唯美像素氛围。
## - 关联标识采用「色 + 形」双编码（菱形 / 双环 / 尖角 / 四角星 / 六边形 / 竖棱），
##   嵌在组件本体的凹槽/额饰/底座上，开关触发时实时点亮并泛微光。

const ComponentEcho = preload("res://graybox/glue/component_echo.gd")

enum RuneShape { DIAMOND, RING, CHEVRON, STAR, HEX, BAR }

const CHAPTER_PALETTES := {
	# 默认 / 第 1 章：旧楼白天（手绘石板青 + 搪瓷米白 + 暖灰）
	1: {
		"frame_dark": Color("#1d2830"),
		"frame_mid": Color("#384955"),
		"frame_light": Color("#6e8491"),
		"panel_base": Color("#465865"),
		"panel_hi": Color("#8ca3af"),
		"accent": Color("#9fd4cb"),
		"warm": Color("#f3c87a"),
		"wood_dark": Color("#4b3e37"),
		"wood_mid": Color("#755f4f"),
		"wood_hi": Color("#9c836c"),
	},
	# 第 2 章：夜站（靛紫石板 + 冷银高光 + 冰青/淡紫微光）
	2: {
		"frame_dark": Color("#171728"),
		"frame_mid": Color("#33344f"),
		"frame_light": Color("#6d7196"),
		"panel_base": Color("#3f4061"),
		"panel_hi": Color("#8e92b8"),
		"accent": Color("#88e0ee"),
		"warm": Color("#f2c97e"),
		"wood_dark": Color("#3d3340"),
		"wood_mid": Color("#63525d"),
		"wood_hi": Color("#8b777d"),
	},
	# 第 3 章：黑楼（深苔铁灰 + 暗铜边 + 暖琥珀微光）
	3: {
		"frame_dark": Color("#121a19"),
		"frame_mid": Color("#2a3835"),
		"frame_light": Color("#5c736b"),
		"panel_base": Color("#334440"),
		"panel_hi": Color("#768f86"),
		"accent": Color("#86ccb8"),
		"warm": Color("#f5c16c"),
		"wood_dark": Color("#352f29"),
		"wood_mid": Color("#574b3e"),
		"wood_hi": Color("#7e6c58"),
	},
	# 第 4 章：落日废墟（暮紫深岩 + 暖铜金高光 + 淡薄荷点缀）
	4: {
		"frame_dark": Color("#1f1927"),
		"frame_mid": Color("#3f354a"),
		"frame_light": Color("#82708a"),
		"panel_base": Color("#4e4257"),
		"panel_hi": Color("#a992a6"),
		"accent": Color("#a7d8cf"),
		"warm": Color("#f6ba6f"),
		"wood_dark": Color("#493533"),
		"wood_mid": Color("#765649"),
		"wood_hi": Color("#a67f68"),
	},
}


static func chapter_of_node(node: Node) -> int:
	if node == null or not node.is_inside_tree():
		return 1
	var tree := node.get_tree()
	var scene := tree.current_scene if tree != null else null
	var path := scene.scene_file_path if scene != null else ""
	if path.contains("chapter_02") or path.contains("night_station"):
		return 2
	if path.contains("chapter_03") or path.contains("dark_building"):
		return 3
	if path.contains("chapter_04") or path.contains("sunset_ruins"):
		return 4
	return 1


static func palette(node: Node) -> Dictionary:
	return CHAPTER_PALETTES.get(chapter_of_node(node), CHAPTER_PALETTES[1])


## 返回当前节点相对父节点缩放的逆缩放，用于绘制不被拉伸的圆、线、符文。
static func visual_scale_inv(node: Node2D) -> Vector2:
	var p := node.get_parent() as Node2D
	var s: Vector2 = p.scale if p != null else Vector2.ONE
	return Vector2(
		1.0 / s.x if absf(s.x) > 0.001 else 1.0,
		1.0 / s.y if absf(s.y) > 0.001 else 1.0
	)


static func is_badge_lit(badge: Dictionary) -> bool:
	var src: Node = badge.get("state_node")
	if not is_instance_valid(src):
		return false
	var kind: String = badge.get("kind", "switch")
	if kind == "portal":
		return src.get("recorded_open") == true
	if "active" in src:
		return ComponentEcho.switch_on(src)
	if "opened" in src:
		return src.get("opened") == true
	return false


## 按类型过滤组件身上的关联标识（kind = "switch" / "portal" / "" 全部）。
static func get_badges(owner_node: Node, kind := "") -> Array:
	if owner_node == null or not owner_node.has_meta(&"link_badges"):
		return []
	var all: Array = owner_node.get_meta(&"link_badges")
	if kind.is_empty():
		return all
	var out: Array = []
	for item in all:
		if item.get("kind", "switch") == kind:
			out.append(item)
	return out


## 在指定位置绘制一整排/一列嵌入式符文凹槽（自带点亮光晕）。
static func draw_badge_strip(
	canvas: CanvasItem,
	center: Vector2,
	badges: Array,
	radius := 4.2,
	spacing := 11.0,
	vertical := false,
	pulse_t := 0.0
) -> void:
	if badges.is_empty():
		return
	var span := (badges.size() - 1) * spacing
	for i in badges.size():
		var offset := -span * 0.5 + i * spacing
		var pos := center + (Vector2(0.0, offset) if vertical else Vector2(offset, 0.0))
		draw_rune_socket(canvas, pos, badges[i], radius, pulse_t)


static func snap(v: Vector2, step := 1.0) -> Vector2:
	return Vector2(floorf(v.x / step) * step, floorf(v.y / step) * step)


static func draw_px_rect(canvas: CanvasItem, x: float, y: float, w: float, h: float, col: Color) -> void:
	canvas.draw_rect(Rect2(floorf(x), floorf(y), maxf(1.0, floorf(w)), maxf(1.0, floorf(h))), col)


static func draw_px_sparkle(
	canvas: CanvasItem,
	center: Vector2,
	arm: int,
	col: Color,
	core_col := Color(1.0, 0.99, 0.92, 0.95)
) -> void:
	var c := snap(center)
	if arm >= 1:
		canvas.draw_rect(Rect2(c.x - float(arm), c.y, float(arm * 2 + 1), 1.0), col)
		canvas.draw_rect(Rect2(c.x, c.y - float(arm), 1.0, float(arm * 2 + 1)), col)
	if arm >= 3:
		canvas.draw_rect(Rect2(c.x, c.y, 2.0, 2.0), core_col)
	else:
		canvas.draw_rect(Rect2(c.x, c.y, 1.0, 1.0), core_col)


static func draw_px_ring(
	canvas: CanvasItem,
	center: Vector2,
	radius: int,
	col: Color,
	pixel_size := 2
) -> void:
	if radius <= 1:
		return
	var c := snap(center)
	var pstep := float(maxi(1, pixel_size))
	var steps := maxi(16, radius * 4)
	var seen := {}
	for i in steps:
		var ang := float(i) * TAU / float(steps)
		var px := floorf((c.x + cos(ang) * float(radius)) / pstep) * pstep
		var py := floorf((c.y + sin(ang) * float(radius)) / pstep) * pstep
		var key := Vector2i(int(px), int(py))
		if seen.has(key):
			continue
		seen[key] = true
		canvas.draw_rect(Rect2(px, py, pstep, pstep), col)


static func draw_px_glow_box(
	canvas: CanvasItem,
	center: Vector2,
	rx: int,
	ry: int,
	col: Color
) -> void:
	if rx <= 1 or ry <= 1:
		return
	var c := snap(center)
	var cut := mini(2, mini(rx - 1, ry - 1))
	if cut >= 2:
		canvas.draw_rect(Rect2(c.x - float(rx - 2), c.y - float(ry), float((rx - 2) * 2), 1.0), col)
		canvas.draw_rect(Rect2(c.x - float(rx - 1), c.y - float(ry - 1), float((rx - 1) * 2), 1.0), col)
		canvas.draw_rect(Rect2(c.x - float(rx), c.y - float(ry - 2), float(rx * 2), float((ry - 2) * 2)), col)
		canvas.draw_rect(Rect2(c.x - float(rx - 1), c.y + float(ry - 2), float((rx - 1) * 2), 1.0), col)
		canvas.draw_rect(Rect2(c.x - float(rx - 2), c.y + float(ry - 1), float((rx - 2) * 2), 1.0), col)
	else:
		canvas.draw_rect(Rect2(c.x - float(rx - 1), c.y - float(ry), float((rx - 1) * 2), 1.0), col)
		canvas.draw_rect(Rect2(c.x - float(rx), c.y - float(ry - 1), float(rx * 2), float((ry - 1) * 2)), col)
		canvas.draw_rect(Rect2(c.x - float(rx - 1), c.y + float(ry - 1), float((rx - 1) * 2), 1.0), col)


static func draw_px_arc_dots(
	canvas: CanvasItem,
	center: Vector2,
	rx: float,
	ry: float,
	a0: float,
	a1: float,
	col: Color,
	pixel_size := 2
) -> void:
	var c := snap(center)
	var pstep := float(maxi(1, pixel_size))
	var steps := maxi(6, int(ceilf(absf(a1 - a0) * maxf(rx, ry) / pstep)) + 2)
	var seen := {}
	for i in steps + 1:
		var t := float(i) / float(steps)
		var ang := lerpf(a0, a1, t)
		var px := floorf((c.x + cos(ang) * rx) / pstep) * pstep
		var py := floorf((c.y + sin(ang) * ry) / pstep) * pstep
		var key := Vector2i(int(px), int(py))
		if seen.has(key):
			continue
		seen[key] = true
		canvas.draw_rect(Rect2(px, py, pstep, pstep), col)


static func draw_wood_plaque(
	canvas: CanvasItem,
	center: Vector2,
	badges: Array,
	pal: Dictionary,
	pulse_t := 0.0,
	anchor_bottom_y := 0.0
) -> void:
	if badges.is_empty():
		return
	var spacing := 11.0
	var inner_w := maxi(16, int(badges.size() * spacing) + 4)
	var pw := float(inner_w + 4)
	var ph := 14.0
	var c := snap(center)
	var x0 := floorf(c.x - pw * 0.5)
	var y0 := floorf(c.y - ph * 0.5)

	var f_dark: Color = pal.frame_dark
	var f_light: Color = pal.frame_light
	var w_dark: Color = pal.wood_dark
	var w_mid: Color = pal.wood_mid
	var w_hi: Color = pal.wood_hi

	var strap_top := y0 + ph - 1.0
	var strap_bot := anchor_bottom_y + 1.0
	if strap_bot > strap_top:
		var strap_h := strap_bot - strap_top
		for sx in [x0 + 3.0, x0 + pw - 5.0]:
			draw_px_rect(canvas, sx, strap_top, 2.0, strap_h, f_dark)
			draw_px_rect(canvas, sx, strap_top, 1.0, strap_h, Color(f_light.r, f_light.g, f_light.b, 0.72))

	var body_col := w_mid.lerp(w_hi, 0.28)
	draw_px_rect(canvas, x0 + 1.0, y0, pw - 2.0, ph, w_dark)
	draw_px_rect(canvas, x0, y0 + 1.0, pw, ph - 2.0, w_dark)
	draw_px_rect(canvas, x0 + 1.0, y0 + 1.0, pw - 2.0, ph - 2.0, body_col)
	draw_px_rect(canvas, x0 + 1.0, y0 + 1.0, pw - 2.0, 1.0, w_hi.lightened(0.12))
	draw_px_rect(canvas, x0 + 1.0, y0 + ph - 2.0, pw - 2.0, 1.0, w_dark.darkened(0.22))
	draw_px_rect(canvas, x0 + 2.0, y0 + floorf(ph * 0.5), pw - 4.0, 1.0, Color(w_dark.r, w_dark.g, w_dark.b, 0.24))
	draw_px_rect(canvas, x0 + 2.0, y0 + 2.0, 1.0, 1.0, f_light)
	draw_px_rect(canvas, x0 + pw - 3.0, y0 + 2.0, 1.0, 1.0, f_light)

	draw_badge_strip(canvas, Vector2(c.x, c.y), badges, 3.2, spacing, false, pulse_t)


static func draw_rune_socket(
	canvas: CanvasItem,
	pos: Vector2,
	badge: Dictionary,
	radius := 4.2,
	pulse_t := 0.0,
	draw_bezel := true
) -> void:
	var p := snap(pos)
	var col: Color = badge.get("color", Color("#f6c667"))
	var shape: int = int(badge.get("shape", 0)) % 6
	var lit := is_badge_lit(badge)
	var step_t := floorf(pulse_t * 10.0) / 10.0
	var breath_hi := sin(step_t * 3.2 + float(shape) * 1.1) > 0.0

	if draw_bezel:
		var hr := floorf(radius + 1.5)
		var rim_col := col.lerp(Color(0.55, 0.62, 0.68), 0.50) * Color(1.0, 1.0, 1.0, 0.92 if lit else 0.55)
		var bg_col := Color(0.07, 0.09, 0.13, 0.94)
		canvas.draw_rect(Rect2(p.x - hr + 1.0, p.y - hr, hr * 2.0 - 2.0, hr * 2.0), bg_col)
		canvas.draw_rect(Rect2(p.x - hr, p.y - hr + 1.0, hr * 2.0, hr * 2.0 - 2.0), bg_col)
		canvas.draw_rect(Rect2(p.x - hr + 1.0, p.y - hr, hr * 2.0 - 2.0, 1.0), rim_col)
		canvas.draw_rect(Rect2(p.x - hr + 1.0, p.y + hr - 1.0, hr * 2.0 - 2.0, 1.0), rim_col)
		canvas.draw_rect(Rect2(p.x - hr, p.y - hr + 1.0, 1.0, hr * 2.0 - 2.0), rim_col)
		canvas.draw_rect(Rect2(p.x + hr - 1.0, p.y - hr + 1.0, 1.0, hr * 2.0 - 2.0), rim_col)

	if lit:
		var halo_r := floorf(radius + (2.0 if breath_hi else 1.0))
		var halo_c := Color(col.r, col.g, col.b, 0.28)
		canvas.draw_rect(Rect2(p.x - halo_r, p.y - halo_r, halo_r * 2.0, 1.0), halo_c)
		canvas.draw_rect(Rect2(p.x - halo_r, p.y + halo_r - 1.0, halo_r * 2.0, 1.0), halo_c)
		canvas.draw_rect(Rect2(p.x - halo_r, p.y - halo_r, 1.0, halo_r * 2.0), halo_c)
		canvas.draw_rect(Rect2(p.x + halo_r - 1.0, p.y - halo_r, 1.0, halo_r * 2.0), halo_c)
		draw_rune_glyph(canvas, p, shape, radius * 0.85, col.lightened(0.24), true)
		canvas.draw_rect(Rect2(p.x, p.y, 1.0, 1.0), Color(1.0, 0.98, 0.92, 0.92))
	else:
		var dim := col.lerp(Color(0.30, 0.35, 0.42), 0.25)
		draw_rune_glyph(canvas, p, shape, radius * 0.82, Color(dim.r, dim.g, dim.b, 0.90), false)
		canvas.draw_rect(Rect2(p.x, p.y, 1.0, 1.0), Color(col.r, col.g, col.b, 0.65))


static func draw_rune_glyph(
	canvas: CanvasItem,
	pos: Vector2,
	shape: int,
	r: float,
	col: Color,
	filled := false
) -> void:
	var p := snap(pos)
	var w := maxf(1.0, floorf(r * 0.34))
	match shape % 6:
		RuneShape.DIAMOND:
			var pts := PackedVector2Array([
				p + Vector2(0, -r), p + Vector2(r * 0.82, 0),
				p + Vector2(0, r), p + Vector2(-r * 0.82, 0),
			])
			if filled:
				canvas.draw_colored_polygon(pts, col)
			else:
				pts.append(pts[0])
				canvas.draw_polyline(pts, col, w, false)
		RuneShape.RING:
			canvas.draw_arc(p, r * 0.82, 0.0, TAU, 12, col, w, false)
			if filled:
				canvas.draw_rect(Rect2(p.x - 1.0, p.y - 1.0, 2.0, 2.0), col)
		RuneShape.CHEVRON:
			var pts := PackedVector2Array([
				p + Vector2(0, -r * 0.92),
				p + Vector2(r * 0.88, r * 0.72),
				p + Vector2(-r * 0.88, r * 0.72),
			])
			if filled:
				canvas.draw_colored_polygon(pts, col)
			else:
				pts.append(pts[0])
				canvas.draw_polyline(pts, col, w, false)
		RuneShape.STAR:
			var pts := PackedVector2Array([
				p + Vector2(0, -r),
				p + Vector2(r * 0.28, -r * 0.28),
				p + Vector2(r, 0),
				p + Vector2(r * 0.28, r * 0.28),
				p + Vector2(0, r),
				p + Vector2(-r * 0.28, r * 0.28),
				p + Vector2(-r, 0),
				p + Vector2(-r * 0.28, -r * 0.28),
			])
			if filled:
				canvas.draw_colored_polygon(pts, col)
			else:
				pts.append(pts[0])
				canvas.draw_polyline(pts, col, w * 0.9, false)
		RuneShape.HEX:
			var pts := PackedVector2Array()
			for k in 6:
				var a := -PI * 0.5 + k * TAU / 6.0
				pts.append(p + Vector2(cos(a), sin(a)) * r * 0.9)
			if filled:
				canvas.draw_colored_polygon(pts, col)
			else:
				pts.append(pts[0])
				canvas.draw_polyline(pts, col, w, false)
		RuneShape.BAR:
			var rect := Rect2(floorf(p.x - r * 0.42), floorf(p.y - r * 0.88), maxf(2.0, floorf(r * 0.84)), maxf(3.0, floorf(r * 1.76)))
			if filled:
				canvas.draw_rect(rect, col)
			else:
				canvas.draw_rect(rect, col, false, w)
