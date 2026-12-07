@tool
extends Node2D
## 主角出生点叙事背景组件（精致无黑框进入口门洞 / 营地篝火帐篷）。
## 仅作纯背景装饰，不参与碰撞与第三章光照系统。
## 原点约定：节点 position 落在出生点脚下实心砖顶面 (x, floor_y)，所有像素向上绘制 (y <= 0)。

@export_enum("旧楼入口", "夜站入口", "神庙入口", "废墟入口", "营地篝火帐篷") var style := 0:
	set(value):
		style = clampi(value, 0, 4)
		queue_redraw()

@export_enum("旧楼", "夜站", "暗厂房", "夕阳废墟") var chapter := 0:
	set(value):
		chapter = clampi(value, 0, 3)
		queue_redraw()

@export var compact := false:
	set(value):
		compact = value
		queue_redraw()

var _anim_accum := 0.0
var _flame_frame := 0


func _ready() -> void:
	z_index = -2
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if Engine.is_editor_hint():
		set_process(false)
	else:
		set_process(style == 4)


func _process(delta: float) -> void:
	if style != 4:
		return
	_anim_accum += delta
	if _anim_accum >= 0.24:
		_anim_accum = fmod(_anim_accum, 0.24)
		_flame_frame = (_flame_frame + 1) % 3
		queue_redraw()


func _p2(ax: int, ay: int, w_art: int, h_art: int, col: Color) -> void:
	draw_rect(Rect2(float(ax * 2), float(ay * 2), float(w_art * 2), float(h_art * 2)), col)


func _draw() -> void:
	match style:
		0:
			_draw_ch1_doorway()
		1:
			_draw_ch2_doorway()
		2:
			_draw_ch3_doorway()
		3:
			_draw_ch4_doorway()
		4:
			_draw_campsite()


func _draw_ch1_doorway() -> void:
	# 旧楼工业入口（无硬黑框，柔和混泥土门槛+钢过梁+暗走廊双开铁门纵深）
	var c_amb := Color(0.24, 0.30, 0.35, 0.45)
	var c_sh := Color("#3a4854")
	var c_mid := Color("#4f616f")
	var c_lit := Color("#6b7f8c")
	var c_hi := Color("#8497a2")
	var c_void1 := Color("#232d36")
	var c_void2 := Color("#192128")
	var c_door := Color("#323f4b")
	var c_door_l := Color("#445462")

	# 环境投影与石门槛
	_p2(-14, -29, 28, 29, c_amb)
	# 顶部工字钢过梁与左右门柱（由主体色彩塑造体积，不用黑外框）
	_p2(-13, -29, 26, 5, c_mid)
	_p2(-13, -29, 26, 1, c_hi)
	_p2(-13, -25, 26, 1, c_sh)
	_p2(-12, -24, 3, 24, c_mid)
	_p2(-12, -24, 1, 24, c_lit)
	_p2(9, -24, 3, 24, c_sh)
	_p2(9, -24, 1, 24, c_mid)

	# 深走廊分层 + 对开铁门
	_p2(-9, -24, 18, 24, c_void1)
	_p2(-8, -23, 16, 23, c_void2)
	_p2(-8, -22, 7, 22, c_door)
	_p2(1, -22, 7, 22, c_door)
	_p2(-8, -22, 1, 22, c_door_l)
	_p2(1, -22, 1, 22, c_door_l)
	# 磨砂视窗与门把手
	_p2(-6, -18, 3, 4, c_mid)
	_p2(3, -18, 3, 4, c_mid)
	_p2(-3, -11, 1, 2, c_lit)
	_p2(2, -11, 1, 2, c_lit)
	# 熄灭小信号灯与踢脚门槛
	_p2(-2, -28, 4, 2, c_sh)
	_p2(-1, -28, 2, 1, c_lit)
	_p2(-14, -1, 28, 1, c_sh)


func _draw_ch2_doorway() -> void:
	# 夜站塔楼尖拱石门（平滑 2px 像素拱顶曲线+拱券石分割+深蓝暗走廊）
	var c_sh := Color("#1c1a32")
	var c_mid := Color("#2e2b4d")
	var c_lit := Color("#403c64")
	var c_hi := Color("#534f78")
	var c_void1 := Color("#131122")
	var c_void2 := Color("#0c0b17")

	# 平滑尖拱轮廓（无台阶硬方块）
	var arch_half_widths := [12, 12, 11, 10, 8, 5, 2] # y from -24 down/up
	for i in arch_half_widths.size():
		var hw: int = arch_half_widths[i]
		var ay := -24 - i
		_p2(-hw, ay, hw * 2, 1, c_mid)
		if hw >= 3:
			_p2(-hw, ay, 2, 1, c_lit)
			_p2(hw - 2, ay, 2, 1, c_sh)
			if i >= 4:
				_p2(-hw + 1, ay, hw * 2 - 2, 1, c_hi if i == 6 else c_lit)
	# 两侧厚石柱（与背景墙自然衔接）
	_p2(-12, -23, 3, 23, c_mid)
	_p2(-12, -23, 1, 23, c_lit)
	_p2(9, -23, 3, 23, c_sh)
	# 石柱分缝
	for sy in [-17, -11, -5]:
		_p2(-12, sy, 3, 1, c_sh)
		_p2(9, sy, 3, 1, c_void1)
	# 内部拱洞纵深
	var inner_hw := [9, 9, 8, 7, 5, 3]
	for i in inner_hw.size():
		var hw: int = inner_hw[i]
		_p2(-hw, -22 - i, hw * 2, 1, c_void1)
	_p2(-9, -22, 18, 22, c_void1)
	_p2(-7, -21, 14, 21, c_void2)
	# 拱券钥石徽章
	_p2(-1, -29, 2, 3, c_hi)
	_p2(-13, -1, 26, 1, c_sh)


func _draw_ch3_doorway() -> void:
	# 神庙梯形浮雕石门（温和青灰层次，全通道严格 < 0.38）
	var c_sh := Color("#081110")
	var c_mid := Color("#152622")
	var c_lit := Color("#213831")
	var c_hi := Color("#2d473e")
	var c_brass := Color("#46422b")
	var c_void1 := Color("#060c0b")
	var c_void2 := Color("#030606")

	# 阶梯顶楣
	_p2(-11, -31, 22, 3, c_mid)
	_p2(-11, -31, 22, 1, c_hi)
	_p2(-13, -28, 26, 5, c_mid)
	_p2(-13, -28, 26, 1, c_lit)
	# 神庙暗浮雕凹槽 + 微青铜徽记
	_p2(-9, -27, 18, 3, c_sh)
	_p2(-7, -26, 14, 1, c_lit)
	_p2(-2, -27, 4, 3, c_brass)
	# 双柱与内凹神庙走廊
	_p2(-12, -23, 3, 23, c_mid)
	_p2(-12, -23, 1, 23, c_lit)
	_p2(9, -23, 3, 23, c_sh)
	for sy in [-18, -12, -6]:
		_p2(-12, sy, 3, 1, c_sh)
		_p2(9, sy, 3, 1, c_void1)
	_p2(-9, -23, 18, 23, c_void1)
	_p2(-7, -21, 14, 21, c_void2)
	_p2(-14, -1, 28, 1, c_sh)


func _draw_ch4_doorway() -> void:
	# 夕阳废墟残破圆拱石门（自然块石切弧，无硬黑边框）
	var c_sh := Color("#221c30")
	var c_mid := Color("#392e49")
	var c_lit := Color("#4f4060")
	var c_hi := Color("#655272")
	var c_void1 := Color("#161121")
	var c_void2 := Color("#0f0b17")

	if compact:
		# 32px 窄台精致圆拱小石门 (-8..+8 art)
		var chws := [8, 8, 7, 6, 4]
		for i in chws.size():
			var hw: int = chws[i]
			_p2(-hw, -22 - i, hw * 2, 1, c_mid)
			_p2(-hw, -22 - i, 2, 1, c_lit)
		_p2(-8, -21, 2, 21, c_mid)
		_p2(-8, -21, 1, 21, c_lit)
		_p2(6, -21, 2, 21, c_sh)
		for i in [0, 1, 2, 3]:
			var ihw := 6 if i < 2 else (5 if i == 2 else 3)
			_p2(-ihw, -21 - i, ihw * 2, 1, c_void1)
		_p2(-6, -21, 12, 21, c_void1)
		_p2(-4, -19, 8, 19, c_void2)
		return

	# 标准平滑圆拱石门 + 右上轻微风化缺角
	var hws := [12, 12, 11, 10, 8, 5]
	for i in hws.size():
		var hw: int = hws[i]
		var rw := hw * 2 - (2 if i >= 4 else 0) # 右侧略微风化斜肩
		_p2(-hw, -23 - i, rw, 1, c_mid)
		_p2(-hw, -23 - i, 2, 1, c_lit)
		if i >= 4:
			_p2(-hw + 1, -23 - i, rw - 2, 1, c_hi)
	_p2(-12, -22, 3, 22, c_mid)
	_p2(-12, -22, 1, 22, c_lit)
	_p2(9, -22, 3, 22, c_sh)
	_p2(-12, -13, 3, 1, c_sh)
	_p2(9, -15, 3, 1, c_void1)
	var ihws := [9, 9, 8, 6, 4]
	for i in ihws.size():
		var hw: int = ihws[i]
		_p2(-hw, -22 - i, hw * 2, 1, c_void1)
	_p2(-9, -22, 18, 22, c_void1)
	_p2(-7, -20, 14, 20, c_void2)
	_p2(-13, -1, 26, 1, c_sh)
	_p2(-14, -2, 2, 2, c_mid)


func _draw_campsite() -> void:
	# 放大版无黑框营地组合 [-21..+21 art = 86px 宽]：帆布帐篷 + 石圈篝火（底部严格齐平 ay = -1，紧贴实心砖顶面）
	var tent_sh := Color("#232142")
	var tent_mid := Color("#3a3763")
	var tent_lit := Color("#54507a")
	var tent_in := Color("#121022")
	var wood_c := Color("#523f49")
	var stone_d := Color("#2c2947")
	var stone_l := Color("#4d4a6e")
	var ember_c := Color("#784840")
	var flame_o := Color("#82563e")
	var flame_i := Color("#88704a")

	if chapter == 2:
		tent_sh = Color("#12221f")
		tent_mid = Color("#203832")
		tent_lit = Color("#2f4f45")
		tent_in = Color("#08100f")
		wood_c = Color("#3a2e22")
		stone_d = Color("#172926")
		stone_l = Color("#2d4942")
		ember_c = Color("#583824")
		flame_o = Color("#624628")
		flame_i = Color("#685832")
	elif chapter == 3:
		tent_sh = Color("#2b2136")
		tent_mid = Color("#4a3852")
		tent_lit = Color("#6a5068")
		tent_in = Color("#16101e")
		wood_c = Color("#5e3f44")
		stone_d = Color("#302840")
		stone_l = Color("#544662")
		ember_c = Color("#864d3e")
		flame_o = Color("#966246")
		flame_i = Color("#9c7a52")

	# 1. 左侧无硬框斜脊帆布帐篷 (-20..+5 art = 52px 宽，高 48px)
	for row in range(22):
		var ay := -1 - row
		var inset := int(float(row * 12) / 21.0)
		var x0 := -20 + inset
		var w := 26 - inset * 2
		if w <= 0:
			break
		_p2(x0, ay, w, 1, tent_mid)
		var edge_w := 3 if (row < 11 and w >= 6) else 2
		if w >= edge_w * 2:
			_p2(x0, ay, edge_w, 1, tent_lit)
			_p2(x0 + w - edge_w, ay, edge_w, 1, tent_sh)
		elif w >= 2:
			_p2(x0, ay, 1, 1, tent_lit)
			_p2(x0 + w - 1, ay, 1, 1, tent_sh)
		if row >= 4 and row <= 16 and w >= 10:
			_p2(-2, ay, 1, 1, tent_sh)
	# 顶部支撑木桩与门洞暗部
	_p2(-8, -24, 2, 3, wood_c)
	for row in range(14):
		var ay := -1 - row
		var dw := 14 - row
		if dw > 0:
			var dx := -7 - int(float(dw) * 0.5)
			_p2(dx, ay, dw, 1, tent_in)
			if row < 5:
				_p2(dx - 1, ay, 1, 1, tent_lit)
				_p2(dx + dw, ay, 1, 1, tent_sh)
	_p2(-21, -2, 1, 2, wood_c)
	_p2(6, -2, 1, 2, wood_c)

	# 2. 右侧石圈篝火 (+10..+21 art = +20..+44px，火焰最高至 -26px)
	_p2(11, -3, 10, 2, wood_c)
	_p2(13, -4, 6, 1, wood_c)
	_p2(12, -2, 8, 1, wood_c)
	_p2(10, -2, 2, 2, stone_d)
	_p2(12, -2, 2, 2, stone_l)
	_p2(14, -2, 3, 2, stone_d)
	_p2(17, -2, 2, 2, stone_l)
	_p2(19, -2, 2, 2, stone_d)
	_p2(11, -3, 2, 1, stone_l)
	_p2(18, -3, 2, 1, stone_d)
	_p2(13, -4, 6, 2, ember_c)
	_p2(14, -5, 4, 1, ember_c)

	match _flame_frame:
		0:
			_p2(13, -8, 6, 4, flame_o)
			_p2(14, -10, 4, 2, flame_o)
			_p2(15, -12, 2, 2, flame_o)
			_p2(14, -7, 4, 3, flame_i)
			_p2(15, -10, 2, 3, flame_i)
			_p2(16, -13, 1, 1, flame_i)
		1:
			_p2(13, -8, 6, 4, flame_o)
			_p2(14, -11, 4, 3, flame_o)
			_p2(16, -12, 1, 1, flame_o)
			_p2(14, -8, 3, 4, flame_i)
			_p2(15, -10, 2, 2, flame_i)
			_p2(14, -13, 1, 1, flame_i)
		2:
			_p2(13, -8, 6, 4, flame_o)
			_p2(14, -10, 3, 2, flame_o)
			_p2(16, -11, 2, 3, flame_o)
			_p2(15, -8, 3, 4, flame_i)
			_p2(15, -10, 2, 2, flame_i)
			_p2(17, -13, 1, 1, flame_i)
