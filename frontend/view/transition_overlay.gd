extends Control
## 切场过场层：黑圆缩扩（play_iris）与时钟拨转（play_clock_turn）。

const IRIS_SHADER = preload("res://frontend/view/iris_transition.gdshader")
const CLOCK_SHADER = preload("res://frontend/view/clock_paint.gdshader")
const TITLE_FONT = preload("res://frontend/db/ui_font.tres")
const NUM_FONT = preload("res://frontend/assets/fusion-pixel-12px-monospaced-latin.otf")
const INK_BG := Color(0.038, 0.047, 0.068, 1.0)
const INK_TEXT := Color("#d9e0e3")
const DIAL_SIZE := 272.0

var _iris_rect: ColorRect
var _iris_mat: ShaderMaterial
var _dial_rect: ColorRect
var _clock_mat: ShaderMaterial
var _title_label: Label
var _time_label: Label

var _clock_alpha := 0.0
var _clock_sweep := 0.0
var _current_hour := 9.0
var _trail_hour := 9.0
var _arrive_ripple := 0.0
var _accent := Color("#a5c9c3")
var _running := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("scene_transition")
	z_index = 60
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_iris_rect = ColorRect.new()
	_iris_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_iris_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_iris_mat = ShaderMaterial.new()
	_iris_mat.shader = IRIS_SHADER
	_iris_mat.set_shader_parameter("bg_color", Vector3(INK_BG.r, INK_BG.g, INK_BG.b))
	_iris_mat.set_shader_parameter("radius", 1.45)
	_iris_rect.material = _iris_mat
	add_child(_iris_rect)

	_dial_rect = ColorRect.new()
	_dial_rect.size = Vector2(DIAL_SIZE, DIAL_SIZE)
	_dial_rect.pivot_offset = Vector2(DIAL_SIZE * 0.5, DIAL_SIZE * 0.5)
	_dial_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dial_rect.z_index = 2
	_clock_mat = ShaderMaterial.new()
	_clock_mat.shader = CLOCK_SHADER
	_clock_mat.set_shader_parameter("alpha", 0.0)
	_clock_mat.set_shader_parameter("sweep", 0.0)
	_dial_rect.material = _clock_mat
	add_child(_dial_rect)

	_title_label = Label.new()
	_title_label.visible = false
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_title_label)

	_time_label = Label.new()
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_time_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_time_label.add_theme_font_override("font", NUM_FONT)
	_time_label.add_theme_font_size_override("font_size", 16)
	_time_label.add_theme_color_override("font_color", Color(INK_TEXT, 0.88))
	_time_label.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_time_label.modulate.a = 0.0
	_time_label.z_index = 3
	add_child(_time_label)

	_sync_layout()
	resized.connect(_sync_layout)


func _sync_layout() -> void:
	var vp := get_viewport_rect().size
	if vp.x <= 1.0 or vp.y <= 1.0:
		vp = Vector2(1280, 704)
	if _iris_mat != null:
		_iris_mat.set_shader_parameter("aspect", vp.x / vp.y)
	var cy := vp.y * 0.47
	if _dial_rect != null:
		_dial_rect.position = Vector2(vp.x * 0.5 - DIAL_SIZE * 0.5, cy - DIAL_SIZE * 0.5)
	if _time_label != null:
		_time_label.position = Vector2(0.0, cy + DIAL_SIZE * 0.40)
		_time_label.size = Vector2(vp.x, 26.0)


func _set_iris(radius: float, uv := Vector2(-1, -1)) -> void:
	if _iris_mat == null:
		return
	_iris_mat.set_shader_parameter("radius", radius)
	if uv.x >= 0.0:
		_iris_mat.set_shader_parameter("center", uv)


func _sync_clock_uniforms() -> void:
	if _clock_mat == null:
		return
	_clock_mat.set_shader_parameter("alpha", _clock_alpha)
	_clock_mat.set_shader_parameter("sweep", _clock_sweep)
	_clock_mat.set_shader_parameter("accent_tint", Vector3(_accent.r, _accent.g, _accent.b))
	set_clock_hands(_clock_mat, _current_hour, _trail_hour)
	_clock_mat.set_shader_parameter("arrive_ripple", _arrive_ripple)

static func set_clock_hands(material: ShaderMaterial, hour: float, trail: float) -> void:
	material.set_shader_parameter("hour_angle", -PI * 0.5 + (hour / 12.0) * TAU)
	material.set_shader_parameter("minute_angle", -PI * 0.5 + hour * TAU)
	material.set_shader_parameter("trail_hour_angle", -PI * 0.5 + (trail / 12.0) * TAU)
	material.set_shader_parameter("trail_minute_angle", -PI * 0.5 + trail * TAU)


static func iris_reveal_time(reduced: bool) -> float:
	return 0.12 if reduced else 0.24

static func clock_pre_hold_time(reduced: bool) -> float:
	return 0.05 if reduced else 0.14

static func clock_turn_time(reduced: bool) -> float:
	return 0.24 if reduced else 0.68

static func clock_hold_time(reduced: bool) -> float:
	return 0.24 if reduced else 0.52

static func clock_open_time(reduced: bool) -> float:
	return 0.18 if reduced else 0.33

static func clock_arrival_time(reduced: bool) -> float:
	return clock_pre_hold_time(reduced) + clock_turn_time(reduced) + clock_hold_time(reduced) + clock_open_time(reduced)

func play_iris(
	from_uv: Vector2,
	swap_cb: Callable,
	to_uv_cb: Callable,
	tint := Color("#a5c9c3"),
	reduced_motion := false,
	mask_color := INK_BG,
	closed_hold := 0.0
) -> void:
	if _running:
		return
	_running = true
	_accent = tint
	_sync_layout()
	_iris_mat.set_shader_parameter("bg_color", Vector3(mask_color.r, mask_color.g, mask_color.b))
	_iris_mat.set_shader_parameter("rim_color", Vector3(tint.r, tint.g, tint.b))
	_iris_mat.set_shader_parameter("rim_strength", 0.34)
	_set_iris(1.42, from_uv)

	var close_t := 0.10 if reduced_motion else 0.21
	var open_t := iris_reveal_time(reduced_motion)

	var tw_close := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw_close.tween_method(func(r: float): _set_iris(r), 1.42, 0.0, close_t).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	await tw_close.finished

	if swap_cb.is_valid():
		swap_cb.call()
	await get_tree().process_frame
	await get_tree().process_frame
	if closed_hold > 0.0:
		await get_tree().create_timer(closed_hold).timeout
	var open_uv := from_uv
	if to_uv_cb.is_valid():
		var resolved = to_uv_cb.call()
		if resolved is Vector2:
			open_uv = resolved
	_set_iris(0.0, open_uv)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var tw_open := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw_open.tween_method(func(r: float): _set_iris(r), 0.0, 1.42, open_t).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await tw_open.finished
	queue_free()


func play_clock_turn(
	from_uv: Vector2,
	swap_cb: Callable,
	to_uv_cb: Callable,
	from_hour: float,
	to_hour: float,
	title_text: String,
	tint := Color("#e8c391"),
	reduced_motion := false,
	closed_hold := 0.0
) -> void:
	if _running:
		return
	_running = true
	_accent = tint
	_current_hour = from_hour
	_trail_hour = from_hour
	_clock_alpha = 0.0
	_clock_sweep = 0.0
	_arrive_ripple = 0.0
	_title_label.text = title_text
	_time_label.text = _format_clock(from_hour)
	_clock_mat.set_shader_parameter("motion", 0.0 if reduced_motion else 1.0)
	_sync_layout()
	_sync_clock_uniforms()
	_iris_mat.set_shader_parameter("rim_color", Vector3(tint.r, tint.g, tint.b))
	_iris_mat.set_shader_parameter("rim_strength", 0.36)
	_set_iris(1.42, from_uv)

	var close_t := 0.15 if reduced_motion else 0.30
	var pre_hold_t := clock_pre_hold_time(reduced_motion)
	var turn_t := clock_turn_time(reduced_motion)
	var hold_t := clock_hold_time(reduced_motion)
	var open_t := clock_open_time(reduced_motion)

	_dial_rect.scale = Vector2(0.94, 0.94)
	var tw_close := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel(true)
	tw_close.tween_method(func(r: float): _set_iris(r), 1.42, 0.0, close_t).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw_close.tween_method(func(v: float):
		_clock_sweep = v
		_set_clock_alpha(minf(1.0, v * 1.2))
	, 0.0, 1.0, close_t * 0.95).set_delay(close_t * 0.26).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw_close.tween_property(_dial_rect, "scale", Vector2.ONE, close_t * 0.95).set_delay(close_t * 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await tw_close.finished

	if swap_cb.is_valid():
		swap_cb.call()

	await get_tree().create_timer(pre_hold_t + closed_hold).timeout

	var tw_turn := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel(true)
	tw_turn.tween_method(func(p: float):
		_current_hour = lerpf(from_hour, to_hour, p)
		_time_label.text = _format_clock(_current_hour)
		_sync_clock_uniforms()
	, 0.0, 1.0, turn_t * 0.88).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	tw_turn.tween_method(func(p: float):
		_trail_hour = lerpf(from_hour, to_hour, p)
		_sync_clock_uniforms()
	, 0.0, 1.0, turn_t * 0.86).set_delay(turn_t * 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await tw_turn.finished

	var tw_ring := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw_ring.tween_method(func(v: float):
		_arrive_ripple = v
		_sync_clock_uniforms()
	, 0.001, 1.0, hold_t + 0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await get_tree().create_timer(hold_t, true).timeout

	var open_uv := Vector2(0.5, 0.5)
	if to_uv_cb.is_valid():
		var resolved = to_uv_cb.call()
		if resolved is Vector2:
			open_uv = resolved
	_set_iris(0.0, open_uv)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var tw_open := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_parallel(true)
	tw_open.tween_method(func(v: float):
		_clock_sweep = v
		_set_clock_alpha(v)
	, 1.0, 0.0, open_t * 0.72).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw_open.tween_property(_dial_rect, "scale", Vector2.ONE if reduced_motion else Vector2(1.025, 1.025), open_t * 0.72).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw_open.tween_method(func(r: float): _set_iris(r), 0.0, 1.42, open_t).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await tw_open.finished
	queue_free()


func _set_clock_alpha(a: float) -> void:
	_clock_alpha = a
	_title_label.modulate.a = a * 0.92
	_time_label.modulate.a = a * 0.92
	_sync_clock_uniforms()


static func _format_clock(hours: float) -> String:
	var h_wrap := fposmod(hours, 24.0)
	var hh := int(floor(h_wrap))
	var mm := int(floor((h_wrap - float(hh)) * 60.0))
	return "TURN  ·  %02d:%02d" % [hh, mm]
