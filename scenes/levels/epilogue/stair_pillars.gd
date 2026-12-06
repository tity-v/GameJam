@tool
extends Node2D
## 终章阶梯底部的 2px 像素混凝土立柱与牛腿支撑（纯视觉结构，不参与碰撞）。

const STEP_FIRST_TX := 44
const STEP_WIDTH := 128.0
const STEP_RISE := 128.0
const STEP_COUNT := 18
const FLOOR_TOP_Y := 608.0


func _ready() -> void:
	z_index = -3
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	queue_redraw()


func _p2(x: float, y: float, w: float, h: float, col: Color) -> void:
	draw_rect(Rect2(floorf(x * 0.5) * 2.0, floorf(y * 0.5) * 2.0, maxf(2.0, floorf(w * 0.5) * 2.0), maxf(2.0, floorf(h * 0.5) * 2.0)), col)


func _band_palette(y: float) -> Dictionary:
	var climb := clampf((FLOOR_TOP_Y - y) / 2304.0, 0.0, 1.0)
	var t := smoothstep(0.42, 0.94, climb)
	var depth_fog := clampf((y - 420.0) / 300.0, 0.0, 1.0) * (1.0 - t * 0.5)
	var edge_col: Color = Color("#24313b").lerp(Color("#3b5a6e"), t)
	var lit_col: Color = Color("#5a6c77").lerp(Color("#8fb6cb"), t)
	var mid_col: Color = Color("#3b4953").lerp(Color("#5d8196"), t)
	var dark_col: Color = Color("#2a3740").lerp(Color("#47687d"), t)
	var fog_col := Color("#8fa1a8")
	return {
		"edge": edge_col.lerp(fog_col, depth_fog * 0.35),
		"lit": lit_col.lerp(fog_col, depth_fog * 0.35),
		"mid": mid_col.lerp(fog_col, depth_fog * 0.35),
		"dark": dark_col.lerp(fog_col, depth_fog * 0.35),
	}


func _draw_pillar(cx: float, top_y: float, bot_y: float) -> void:
	if bot_y <= top_y + 12.0:
		return
	var col_w := 24.0
	var x0 := floorf((cx - col_w * 0.5) * 0.5) * 2.0
	var top_pal := _band_palette(top_y)

	# 顶部 36x10 阶梯像素牛腿（贴合台阶底面承托）
	_p2(x0 - 6.0, top_y, col_w + 12.0, 6.0, top_pal.dark)
	_p2(x0 - 6.0, top_y, 6.0, 4.0, top_pal.lit)
	_p2(x0, top_y, col_w, 4.0, top_pal.mid)
	_p2(x0 - 6.0, top_y, col_w + 12.0, 2.0, top_pal.edge)
	_p2(x0 - 4.0, top_y + 6.0, col_w + 8.0, 4.0, top_pal.dark)
	_p2(x0 - 4.0, top_y + 6.0, 4.0, 4.0, top_pal.lit)
	_p2(x0, top_y + 6.0, col_w, 4.0, top_pal.mid)

	# 竖直柱身按 64px 分段（同步随高度渐变 + 水平浇筑暗缝）
	var cur_y := top_y + 10.0
	while cur_y < bot_y:
		var seg_h := minf(64.0, bot_y - cur_y)
		var pal := _band_palette(cur_y + seg_h * 0.5)
		_p2(x0, cur_y, col_w, seg_h, pal.mid)
		_p2(x0, cur_y, 2.0, seg_h, pal.edge)
		_p2(x0 + 2.0, cur_y, 4.0, seg_h, pal.lit)
		_p2(x0 + col_w - 6.0, cur_y, 4.0, seg_h, pal.dark)
		_p2(x0 + col_w - 2.0, cur_y, 2.0, seg_h, pal.edge)
		if seg_h >= 12.0:
			_p2(x0 + 2.0, cur_y, col_w - 4.0, 2.0, pal.dark)
			_p2(x0 + 2.0, cur_y + 2.0, col_w - 6.0, 2.0, pal.lit)
		cur_y += 64.0

	# 落在前景地板上的支柱画 32x6 柱脚墩
	if absf(bot_y - FLOOR_TOP_Y) < 4.0:
		var foot_pal := _band_palette(bot_y)
		_p2(x0 - 4.0, bot_y - 6.0, col_w + 8.0, 6.0, foot_pal.mid)
		_p2(x0 - 4.0, bot_y - 6.0, col_w + 8.0, 2.0, foot_pal.lit)
		_p2(x0 - 4.0, bot_y - 2.0, col_w + 8.0, 2.0, foot_pal.edge)


func _draw_tie_beam(x1: float, x2: float, beam_y: float) -> void:
	if x2 <= x1 + 8.0:
		return
	var pal := _band_palette(beam_y)
	_p2(x1, beam_y, x2 - x1, 10.0, pal.mid)
	_p2(x1, beam_y, x2 - x1, 2.0, pal.lit)
	_p2(x1, beam_y + 8.0, x2 - x1, 2.0, pal.edge)


func _draw() -> void:
	# 收集各立柱中心 x 与顶底 y：第 1,2,4,6,8,10,12,14,16 级 + 第 17 级（顶台左右两端）
	var pillars: Array[Dictionary] = []
	for k: int in [1, 2, 4, 6, 8, 10, 12, 14, 16]:
		var tx0 := STEP_FIRST_TX + k * 4
		var ty_top := 15 - k * 4
		var soffit_y := float(ty_top + 4) * 32.0
		var cx := float(tx0 + 3) * 32.0 - 8.0
		var bot_y := FLOOR_TOP_Y if cx < 64.0 * 32.0 else FLOOR_TOP_Y + 128.0
		pillars.append({"cx": cx, "top": soffit_y, "bot": bot_y, "k": k})

	# 顶层 10 格宽平台 (tx = 112..121, ty_top = -53, soffit_y = -49 * 32 = -1568)
	var top_tx0 := STEP_FIRST_TX + 17 * 4
	var top_soffit := float(15 - 17 * 4 + 4) * 32.0
	pillars.append({"cx": float(top_tx0 + 3) * 32.0 - 8.0, "top": top_soffit, "bot": FLOOR_TOP_Y + 128.0, "k": 17})
	pillars.append({"cx": float(top_tx0 + 9) * 32.0 - 12.0, "top": top_soffit, "bot": FLOOR_TOP_Y + 128.0, "k": 17})

	# 先画低中层柱间水平系梁，增强连贯建筑支撑感
	for idx in pillars.size() - 1:
		var a := pillars[idx]
		var b := pillars[idx + 1]
		if int(a.k) <= 10:
			var beam_y: float = maxf(float(a.top), float(b.top)) + 160.0
			if beam_y < FLOOR_TOP_Y - 40.0:
				_draw_tie_beam(float(a.cx) + 12.0, float(b.cx) - 12.0, beam_y)
			var lower_y: float = beam_y + 224.0
			if lower_y < FLOOR_TOP_Y - 40.0:
				_draw_tie_beam(float(a.cx) + 12.0, float(b.cx) - 12.0, lower_y)
	# 顶台左右柱间系梁
	var tl := pillars[pillars.size() - 2]
	var tr := pillars[pillars.size() - 1]
	_draw_tie_beam(float(tl.cx) + 12.0, float(tr.cx) - 12.0, float(tl.top) + 120.0)
	_draw_tie_beam(float(tl.cx) + 12.0, float(tr.cx) - 12.0, float(tl.top) + 380.0)

	# 后画全部竖向立柱叠在梁前
	for p in pillars:
		_draw_pillar(float(p.cx), float(p.top), float(p.bot))
