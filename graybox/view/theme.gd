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


## 绘制单个嵌入式符文凹槽：深色金属嵌框 + 几何符文 + 激活时双层柔光。
static func draw_rune_socket(
	canvas: CanvasItem,
	pos: Vector2,
	badge: Dictionary,
	radius := 4.2,
	pulse_t := 0.0,
	draw_bezel := true
) -> void:
	var col: Color = badge.get("color", Color("#f6c667"))
	var shape: int = int(badge.get("shape", 0)) % 6
	var lit := is_badge_lit(badge)
	var breath := 0.88 + 0.12 * sin(pulse_t * 3.2 + float(shape) * 1.1)

	if draw_bezel:
		# 凹槽外圈（金属框）+ 内底
		canvas.draw_circle(pos, radius + 1.6, Color(0.07, 0.09, 0.13, 0.92))
		canvas.draw_arc(pos, radius + 1.4, 0.0, TAU, 16, col.lerp(Color(0.55, 0.62, 0.68), 0.55) * Color(1, 1, 1, 0.55 if not lit else 0.9), 1.0, true)

	if lit:
		# 点亮态：双层柔和外晕 + 明亮主色 + 奶白高光芯
		canvas.draw_circle(pos, radius * 2.15 * breath, Color(col.r, col.g, col.b, 0.14))
		canvas.draw_circle(pos, radius * 1.35, Color(col.r, col.g, col.b, 0.28))
		draw_rune_glyph(canvas, pos, shape, radius * 0.86, col.lightened(0.22), true)
		draw_rune_glyph(canvas, pos, shape, radius * 0.45, Color(1.0, 0.98, 0.92, 0.85), true)
	else:
		# 待机态：柔和半暗符文线框，清晰可辨配对关系但不刺眼
		var dim := col.lerp(Color(0.30, 0.35, 0.42), 0.25)
		draw_rune_glyph(canvas, pos, shape, radius * 0.84, Color(dim.r, dim.g, dim.b, 0.88), false)
		canvas.draw_circle(pos, radius * 0.24, Color(col.r, col.g, col.b, 0.55))


## 纯几何符文绘制（无底托，可用于传送门冠饰、落点光阵等）。
static func draw_rune_glyph(
	canvas: CanvasItem,
	pos: Vector2,
	shape: int,
	r: float,
	col: Color,
	filled := false
) -> void:
	var w := maxf(1.2, r * 0.34)
	match shape % 6:
		RuneShape.DIAMOND:
			var pts := PackedVector2Array([
				pos + Vector2(0, -r), pos + Vector2(r * 0.82, 0),
				pos + Vector2(0, r), pos + Vector2(-r * 0.82, 0),
			])
			if filled:
				canvas.draw_colored_polygon(pts, col)
			else:
				pts.append(pts[0])
				canvas.draw_polyline(pts, col, w, true)
		RuneShape.RING:
			canvas.draw_arc(pos, r * 0.82, 0.0, TAU, 18, col, w, true)
			if filled:
				canvas.draw_circle(pos, r * 0.38, col)
		RuneShape.CHEVRON:
			var pts := PackedVector2Array([
				pos + Vector2(0, -r * 0.92),
				pos + Vector2(r * 0.88, r * 0.72),
				pos + Vector2(-r * 0.88, r * 0.72),
			])
			if filled:
				canvas.draw_colored_polygon(pts, col)
			else:
				pts.append(pts[0])
				canvas.draw_polyline(pts, col, w, true)
		RuneShape.STAR:
			var pts := PackedVector2Array([
				pos + Vector2(0, -r),
				pos + Vector2(r * 0.28, -r * 0.28),
				pos + Vector2(r, 0),
				pos + Vector2(r * 0.28, r * 0.28),
				pos + Vector2(0, r),
				pos + Vector2(-r * 0.28, r * 0.28),
				pos + Vector2(-r, 0),
				pos + Vector2(-r * 0.28, -r * 0.28),
			])
			if filled:
				canvas.draw_colored_polygon(pts, col)
			else:
				pts.append(pts[0])
				canvas.draw_polyline(pts, col, w * 0.85, true)
		RuneShape.HEX:
			var pts := PackedVector2Array()
			for k in 6:
				var a := -PI * 0.5 + k * TAU / 6.0
				pts.append(pos + Vector2(cos(a), sin(a)) * r * 0.9)
			if filled:
				canvas.draw_colored_polygon(pts, col)
			else:
				pts.append(pts[0])
				canvas.draw_polyline(pts, col, w, true)
		RuneShape.BAR:
			var rect := Rect2(pos - Vector2(r * 0.42, r * 0.88), Vector2(r * 0.84, r * 1.76))
			if filled:
				canvas.draw_rect(rect, col)
			else:
				canvas.draw_rect(rect, col, false, w)
