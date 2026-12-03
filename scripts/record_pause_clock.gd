extends Node2D
## 主角头顶像素简笔画暂停时钟：点按 Q 暂停本次录制时弹出呼吸与微停摆动效，下次死亡或重置恢复录制时淡出消失。

enum State { HIDDEN, ENTERING, ACTIVE, EXITING }

const ENTER_TIME := 0.22
const EXIT_TIME := 0.18
const TICK_INTERVAL := 1.65
const TICK_DURATION := 0.15

const OUTLINE_RING: Array[Vector2i] = [
	Vector2i(-2, -6), Vector2i(-1, -6), Vector2i(0, -6), Vector2i(1, -6), Vector2i(2, -6),
	Vector2i(-4, -5), Vector2i(-3, -5), Vector2i(3, -5), Vector2i(4, -5),
	Vector2i(-5, -4), Vector2i(-4, -4), Vector2i(4, -4), Vector2i(5, -4),
	Vector2i(-5, -3), Vector2i(5, -3),
	Vector2i(-6, -2), Vector2i(6, -2),
	Vector2i(-6, -1), Vector2i(6, -1),
	Vector2i(-6, 0), Vector2i(6, 0),
	Vector2i(-6, 1), Vector2i(6, 1),
	Vector2i(-6, 2), Vector2i(6, 2),
	Vector2i(-5, 3), Vector2i(5, 3),
	Vector2i(-5, 4), Vector2i(-4, 4), Vector2i(4, 4), Vector2i(5, 4),
	Vector2i(-4, 5), Vector2i(-3, 5), Vector2i(3, 5), Vector2i(4, 5),
	Vector2i(-2, 6), Vector2i(-1, 6), Vector2i(0, 6), Vector2i(1, 6), Vector2i(2, 6),
]

const RIM_RING: Array[Vector2i] = [
	Vector2i(-2, -5), Vector2i(-1, -5), Vector2i(0, -5), Vector2i(1, -5), Vector2i(2, -5),
	Vector2i(-3, -4), Vector2i(3, -4),
	Vector2i(-4, -3), Vector2i(4, -3),
	Vector2i(-5, -2), Vector2i(5, -2),
	Vector2i(-5, -1), Vector2i(5, -1),
	Vector2i(-5, 0), Vector2i(5, 0),
	Vector2i(-5, 1), Vector2i(5, 1),
	Vector2i(-5, 2), Vector2i(5, 2),
	Vector2i(-4, 3), Vector2i(4, 3),
	Vector2i(-3, 4), Vector2i(3, 4),
	Vector2i(-2, 5), Vector2i(-1, 5), Vector2i(0, 5), Vector2i(1, 5), Vector2i(2, 5),
]

## 分章节泛光安全配色（通道严格低于各章 grade.gdshader 的 glow_threshold：0.72 / 0.52 / 0.40 / 0.62）
const CHAPTER_PALETTES := [
	{
		"ink": Color("#98aab3"),
		"accent": Color("#aeb5a2"),
		"outline": Color("#1e252e"),
		"fill": Color(0.14, 0.18, 0.22, 0.80),
	},
	{
		"ink": Color("#747b84"),
		"accent": Color("#7e7c82"),
		"outline": Color("#12111d"),
		"fill": Color(0.10, 0.10, 0.16, 0.84),
	},
	{
		"ink": Color("#56635e"),
		"accent": Color("#616358"),
		"outline": Color("#080e0e"),
		"fill": Color(0.05, 0.08, 0.08, 0.88),
	},
	{
		"ink": Color("#8f949a"),
		"accent": Color("#9c8f84"),
		"outline": Color("#171322"),
		"fill": Color(0.12, 0.10, 0.18, 0.82),
	},
]

var state: int = State.HIDDEN

var _player: Node2D
var _base_pos := Vector2(11.0, -18.0)
var _chapter_idx := 0
var _t := 0.0
var _idle_t := 0.0
var _tick_timer := 0.0
var _crown_press := 0.0
var _ring_p := -1.0
var _jitter := Vector2.ZERO
var _pause_pulse := 1.0


func _ready() -> void:
	_player = get_parent() as Node2D
	_base_pos = position
	z_index = 22
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	visible = false
	_detect_chapter()


func _detect_chapter() -> void:
	var scene := get_tree().current_scene if get_tree() != null else null
	var p := scene.scene_file_path if scene != null else ""
	if "chapter_02" in p or "night_station" in p:
		_chapter_idx = 1
	elif "chapter_03" in p or "dark_building" in p:
		_chapter_idx = 2
	elif "chapter_04" in p or "sunset_ruins" in p:
		_chapter_idx = 3
	else:
		_chapter_idx = 0


func _is_reduced_motion() -> bool:
	var fe := get_tree().get_first_node_in_group("frontend") if get_tree() != null else null
	if fe != null and fe.has_method("reduced_motion_enabled"):
		return bool(fe.call("reduced_motion_enabled"))
	var store := preload("res://frontend/glue/store.gd").new()
	var res := store.read_record("settings")
	if res.ok and res.data is Dictionary:
		return bool((res.data as Dictionary).get("reduced_motion", false))
	return false


func _query_should_show() -> bool:
	if get_tree() == null or not is_instance_valid(_player):
		return false
	if bool(_player.get("is_dead")):
		return false
	var em := get_tree().get_first_node_in_group("echo_manager")
	if em == null:
		return false
	if em.has_method("is_recording_paused"):
		return bool(em.call("is_recording_paused"))
	return bool(em.get("recording_paused"))


func _process(delta: float) -> void:
	var should_show := _query_should_show()
	var reduced := _is_reduced_motion()

	if should_show:
		if state == State.HIDDEN or state == State.EXITING:
			state = State.ENTERING
			_t = 0.0
			_idle_t = 0.0
			_tick_timer = 0.45
			_ring_p = -1.0 if reduced else 0.0
			visible = true
	else:
		if state == State.ENTERING or state == State.ACTIVE:
			state = State.EXITING
			_t = 0.0

	if state == State.HIDDEN:
		return

	_t += delta
	match state:
		State.ENTERING:
			var p := clampf(_t / ENTER_TIME, 0.0, 1.0)
			if reduced:
				position = _base_pos
				scale = Vector2.ONE
				modulate.a = p
				_crown_press = 0.0
				_ring_p = -1.0
			else:
				var overshoot := sin(p * PI) * 0.14 * (1.0 - p * 0.35)
				var s := lerpf(0.35, 1.0, 1.0 - pow(1.0 - p, 3.0)) + overshoot
				scale = Vector2.ONE * s
				position = _base_pos + Vector2(0.0, roundf((1.0 - p) * 4.0))
				modulate.a = clampf(p * 1.6, 0.0, 1.0)
				_crown_press = 1.0 if (p > 0.15 and p < 0.65) else 0.0
				_ring_p = p
			_jitter = Vector2.ZERO
			_pause_pulse = 1.0
			if p >= 1.0:
				state = State.ACTIVE
				_t = 0.0
				_ring_p = -1.0
				_crown_press = 0.0
				scale = Vector2.ONE
				modulate.a = 1.0
			queue_redraw()
		State.ACTIVE:
			_idle_t += delta
			scale = Vector2.ONE
			modulate.a = 1.0
			_crown_press = 0.0
			_ring_p = -1.0
			if reduced:
				position = _base_pos
				_jitter = Vector2.ZERO
				_pause_pulse = 1.0
			else:
				var bob_y := roundf(sin(_idle_t * 2.8) * 1.5)
				_tick_timer += delta
				_jitter = Vector2.ZERO
				if _tick_timer >= TICK_INTERVAL:
					var tick_t := _tick_timer - TICK_INTERVAL
					if tick_t < TICK_DURATION:
						var phase := int(floorf(tick_t / 0.05))
						_jitter = Vector2(1.0 if phase % 2 == 0 else -1.0, 0.0)
						_crown_press = 1.0 if phase == 0 else 0.0
					else:
						_tick_timer = 0.0
				position = _base_pos + Vector2(0.0, bob_y) + _jitter
				_pause_pulse = 0.85 + 0.15 * sin(_idle_t * 3.4)
			queue_redraw()
		State.EXITING:
			var p := clampf(_t / EXIT_TIME, 0.0, 1.0)
			_jitter = Vector2.ZERO
			_ring_p = -1.0
			if reduced:
				position = _base_pos
				scale = Vector2.ONE
				modulate.a = 1.0 - p
				_crown_press = 0.0
			else:
				_crown_press = 1.0 if p < 0.4 else 0.0
				position = _base_pos + Vector2(0.0, roundf(-3.0 * p))
				scale = Vector2.ONE * lerpf(1.0, 0.45, p * p)
				modulate.a = 1.0 - p
			if p >= 1.0:
				state = State.HIDDEN
				visible = false
				scale = Vector2.ONE
				position = _base_pos
				modulate.a = 1.0
				_crown_press = 0.0
			queue_redraw()


func _draw() -> void:
	var pal: Dictionary = CHAPTER_PALETTES[clampi(_chapter_idx, 0, CHAPTER_PALETTES.size() - 1)]
	var col_ink: Color = pal["ink"]
	var col_accent: Color = pal["accent"]
	var col_outline: Color = pal["outline"]
	var col_fill: Color = pal["fill"]

	# 入场瞬间的 1px 扩散微环
	if _ring_p >= 0.0 and _ring_p < 1.0:
		var ring_alpha := (1.0 - _ring_p) * 0.55
		var ring_r := roundf(lerpf(7.0, 11.0, _ring_p))
		draw_arc(Vector2.ZERO, ring_r, 0.0, TAU, 16, Color(col_accent, ring_alpha), 1.0)

	# 表盘底面（十字椭圆内填，柔和不糊）
	draw_rect(Rect2(-4, -5, 9, 11), col_fill)
	draw_rect(Rect2(-5, -3, 11, 7), col_fill)

	# 表冠按压与表颈（手绘怀表头）
	var cy := -8.0 + _crown_press
	draw_rect(Rect2(-2, cy - 1, 5, 3), col_outline)
	draw_rect(Rect2(-1, cy, 3, 1), col_accent)
	draw_rect(Rect2(0, -6, 1, 1), col_ink)

	# 1px 深色外描边，保证在亮/暗背景上清晰可辨
	for pt in OUTLINE_RING:
		draw_rect(Rect2(pt.x, pt.y, 1, 1), col_outline)

	# 像素简笔画手绘表圈
	for pt in RIM_RING:
		draw_rect(Rect2(pt.x, pt.y, 1, 1), col_ink)

	# 左上微高光弧点，增强像素质感
	draw_rect(Rect2(-3, -3, 1, 1), col_accent)

	# 简笔表盘四向小刻度点（12/3/6/9）
	draw_rect(Rect2(0, -4, 1, 1), col_ink)
	draw_rect(Rect2(0, 4, 1, 1), col_ink)
	draw_rect(Rect2(-4, 0, 1, 1), col_ink)
	draw_rect(Rect2(4, 0, 1, 1), col_ink)

	# 表盘中央清晰的像素暂停双竖杠 `||`（外加 1px 深底对比）
	var pause_col := Color(col_accent.r * _pause_pulse + col_ink.r * (1.0 - _pause_pulse),
		col_accent.g * _pause_pulse + col_ink.g * (1.0 - _pause_pulse),
		col_accent.b * _pause_pulse + col_ink.b * (1.0 - _pause_pulse), 1.0)
	draw_rect(Rect2(-4, -3, 4, 7), col_outline)
	draw_rect(Rect2(0, -3, 4, 7), col_outline)
	draw_rect(Rect2(-3, -2, 2, 5), pause_col)
	draw_rect(Rect2(1, -2, 2, 5), pause_col)
