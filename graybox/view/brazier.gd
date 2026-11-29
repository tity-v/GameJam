@tool
extends Node2D

const IRON := Color("#3b4a46")
const EDGE := Color("#6d8078")
const COAL := Color("#5a2a1e")
const SPARK := Color("#ffd9a0")
const WARM := Color("#f2c785")
const FLAME := Color("#ff9a3c")
var _t := 0.0
var _fade := 0.0

func _process(delta: float) -> void:
	_t += delta
	_fade = get_parent().flame
	queue_redraw()

func _draw() -> void:
	# ---- 支撑：三根铁腿（盆不放在地上，架起来才好塞柴） ----
	for side in [-1.0, 0.0, 1.0]:
		draw_line(Vector2(side * 9.0, -6.0), Vector2(side * 13.0, 0.0), IRON, 2.0)

	# ---- 盆体：上宽下窄的梯形，加一道高光边 ----
	var bowl := PackedVector2Array([
		Vector2(-14.0, -18.0), Vector2(14.0, -18.0),
		Vector2(9.0, -6.0), Vector2(-9.0, -6.0),
	])
	draw_colored_polygon(bowl, IRON)
	draw_polyline(PackedVector2Array([
		Vector2(-14.0, -18.0), Vector2(-9.0, -6.0),
		Vector2(9.0, -6.0), Vector2(14.0, -18.0),
	]), EDGE, 1.0)
	# 盆口的内沿（暗），让"盆里装着东西"读得出来
	draw_line(Vector2(-13.0, -17.0), Vector2(13.0, -17.0), COAL, 2.0)

	# ---- 盆里的炭：未燃时是一层冷灰，燃着时是暗红余烬 ----
	var ember := COAL.lerp(FLAME, _fade * 0.55)
	for i in 3:
		draw_circle(Vector2(-6.0 + i * 6.0, -16.0), 2.4, ember)

	if _fade <= 0.001:
		# 没点着：只在盆口放一点将熄的红，暗示「这里能点」
		draw_circle(Vector2(0.0, -18.0), 3.0, Color(COAL.r, COAL.g, COAL.b, 0.55))
		return

	# ---- 火焰：三层，外层最宽最透明，内层最亮最小 ----
	# 抖动用 _t 的三个不同频率，避免三层同步摆（同步会像整体缩放，不像火）。
	var h := 26.0 * _fade
	var w := 10.0 * _fade
	var layers := [
		[1.00, FLAME, 0.32],
		[0.68, WARM, 0.55],
		[0.38, SPARK, 0.95],
	]
	for i in layers.size():
		var s: float = layers[i][0]
		var col: Color = layers[i][1]
		var a: float = layers[i][2]
		var sway := sin(_t * (7.0 + i * 2.3)) * 2.2 * _fade
		# 火苗是上尖下宽的水滴形：底三点 + 顶点
		draw_colored_polygon(PackedVector2Array([
			Vector2(-w * s + sway * 0.4, -18.0),
			Vector2(w * s + sway * 0.4, -18.0),
			Vector2(w * s * 0.42 + sway, -18.0 - h * s),
			Vector2(-w * s * 0.42 + sway, -18.0 - h * s * 0.86),
		]), Color(col.r, col.g, col.b, a))

	# ---- 光晕：两圈，只在点燃时给，让它在黑幕里像个真光源 ----
	draw_circle(Vector2(0.0, -20.0), 26.0 * _fade, Color(WARM.r, WARM.g, WARM.b, 0.10 * _fade))
	draw_circle(Vector2(0.0, -20.0), 13.0 * _fade, Color(WARM.r, WARM.g, WARM.b, 0.16 * _fade))
	# 飞散的火星：三颗，相位错开，往上飘
	for i in 3:
		var ph := fmod(_t * 0.8 + i * 0.33, 1.0)
		var pos := Vector2(sin(ph * 9.0 + i) * 5.0, -22.0 - ph * 22.0)
		draw_circle(pos, 1.2 * (1.0 - ph), Color(SPARK.r, SPARK.g, SPARK.b, (1.0 - ph) * 0.8 * _fade))
