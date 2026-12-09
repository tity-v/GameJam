extends Control
## 右上角虚影槽、第 4 章虚影上限缩减过场与轻提示（autoload：Hud）。

signal echo_limit_intro_started(limit: int)
signal echo_limit_intro_finished(limit: int)

const FLASH_DURATION := 1.5
const MAX_SLOTS := 5
const SLOT_W := 25.0
const SLOT_H := 28.0
const SLOT_GAP := 7.0
const SLOT_STEP := SLOT_W + SLOT_GAP
const GROUP_W := (MAX_SLOTS - 1) * SLOT_STEP + SLOT_W

const INTRO_DELAY := 0.24
const RELEASE_DELAY := 0.12
const LIFT_TIME := 0.54
const HOLD_TIME := 0.34
const SHATTER_TIME := 0.92
const SHATTER_HIT := 0.24
const RETURN_TIME := 0.62
const HOLD_SHAKE_DEADZONE := 0.14
const REMOVE_FALL_TIME := SHATTER_TIME - SHATTER_HIT
const CENTER_SCALE := 1.18

const ECHO_ICON = preload("res://assets/actors/office_character/idle.png")

const COL_ACTIVE := Color(0.57, 0.79, 0.76, 0.88)
const COL_SLOT := Color(0.57, 0.79, 0.76, 0.40)
const COL_EMPTY := Color(0.58, 0.65, 0.67, 0.24)
const COL_SHOW := Color(0.68, 0.85, 0.82, 0.84)
const COL_DISSOLVE := Color(0.92, 0.58, 0.48, 0.82)
const COL_CORE := Color(1.0, 0.91, 0.76, 0.92)
const SCRIM_COLOR := Color(0.035, 0.038, 0.052, 0.34)
const SCRIM_FADE_IN := 0.38
const SCRIM_FADE_OUT := 0.44

enum Phase { NONE, LIFT, HOLD, SHATTER, RETURN }

var _flash_time := 0.0
var _echo_total := -1
var _echo_max := MAX_SLOTS
var _icons: Array[TextureRect] = []
var _lift_start_colors: Array[Color] = []
var _slot_root: Control
var _fx_layer: Control

var _bound_em: WeakRef = null
var _phase := Phase.NONE
var _t := 0.0
var _intro_pending := false
var _intro_manual_waiting := false
var _intro_wait := 0.0
var _intro_limit := MAX_SLOTS
var _intro_use_pause := true
var _intro_use_scrim := true
var _intro_locked_by_hud := false
var _headless_fast_finish := false
var _defer_tokens: Dictionary = {}

var _from := Vector2.ZERO
var _mid := Vector2.ZERO
var _arc_ctrl := Vector2.ZERO
var _crack := 0.0
var _glow_alpha := 0.0
var _hit_done := false
var _shards: Array[Dictionary] = []
var _obs_resume := false
var _scrim: ColorRect
var _scrim_tween: Tween
var _hold_shake_idx := -1
var _hold_shake_t := 0.0
var _remove_fx: Array[Dictionary] = []
var _remove_shards: Array[Dictionary] = []

@onready var _count: Label = $Count
@onready var _flash: Label = $Flash


func _ready() -> void:
	add_to_group("hud")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 常驻 ALWAYS：观察暂停（开局暂停）会在 scene_changed 时先把树暂停，
	# 如果 HUD 是 PAUSABLE，连「检测到新房间、收掉那层灰化」都做不到。
	process_mode = Node.PROCESS_MODE_ALWAYS
	_flash.modulate.a = 0.0
	$BarBg.hide()
	$Hints.hide()
	_count.hide()
	_flash.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_flash.position = Vector2(get_viewport_rect().size.x - 360, 68)

	_scrim = ColorRect.new()
	_scrim.name = "PauseScrim"
	add_child(_scrim)
	_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scrim.color = SCRIM_COLOR
	_scrim.modulate.a = 0.0
	_scrim.visible = false
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_slot_root = Control.new()
	_slot_root.name = "EchoSlots"
	_slot_root.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_slot_root.position = _home_position()
	_slot_root.size = Vector2(GROUP_W + SLOT_GAP, SLOT_H)
	_slot_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_slot_root)

	for index in MAX_SLOTS:
		var icon := TextureRect.new()
		icon.texture = ECHO_ICON
		# 顺序要紧：先 IGNORE_SIZE/stretch，再设 size；反过来 size 会被纹理最小尺寸顶到 380x400。
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size = Vector2(SLOT_W, SLOT_H)
		icon.position = Vector2(index * SLOT_STEP, 0.0)
		icon.pivot_offset = Vector2(SLOT_W * 0.5, SLOT_H * 0.5)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_slot_root.add_child(icon)
		_icons.append(icon)
		_lift_start_colors.append(COL_EMPTY)

	_fx_layer = Control.new()
	_fx_layer.name = "IntroFx"
	_fx_layer.position = Vector2.ZERO
	_fx_layer.size = Vector2(GROUP_W, SLOT_H)
	_fx_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_layer.draw.connect(_draw_intro_fx)
	_slot_root.add_child(_fx_layer)

	resized.connect(_on_resized)
	update_icons(0)


func _on_resized() -> void:
	if _phase == Phase.NONE and _slot_root != null:
		_slot_root.position = _home_position()
		if _flash != null:
			_flash.position = Vector2(get_viewport_rect().size.x - 360, 68)


func _process(delta: float) -> void:
	if _flash_time > 0.0:
		_flash_time = maxf(0.0, _flash_time - delta)
		var t := 1.0 - _flash_time / FLASH_DURATION
		_flash.modulate.a = 1.0 - clampf((t - 0.6) / 0.4, 0.0, 1.0)

	_sync_room_echo_manager()

	if _headless_fast_finish:
		_headless_fast_finish = false
		_echo_total = _count_echoes()
		update_icons(_echo_total)
		echo_limit_intro_finished.emit(_intro_limit)
		return

	if _phase != Phase.NONE:
		_advance_intro(delta)
		return

	if _intro_pending:
		if _is_transition_active() or _is_intro_deferred():
			_intro_wait = RELEASE_DELAY if _is_intro_deferred() and not _is_transition_active() else INTRO_DELAY
		else:
			_intro_wait -= delta
			if _intro_wait <= 0.0:
				_intro_use_pause = true
				_intro_use_scrim = true
				_begin_intro()
		return

	if _intro_manual_waiting:
		return

	var total := _count_echoes()
	if total != _echo_total:
		_echo_total = total
		update_icons(total)
	_update_q_hold_and_remove_fx(delta)


func _exit_tree() -> void:
	_clear_remove_fx()


func _sync_room_echo_manager() -> void:
	var em := get_tree().get_first_node_in_group("echo_manager")
	var current_bound: Node = _bound_em.get_ref() if _bound_em != null else null
	if em == current_bound:
		return

	if current_bound != null and current_bound.has_signal("echo_removed_by_hold") and current_bound.is_connected("echo_removed_by_hold", _on_echo_removed_by_hold):
		current_bound.disconnect("echo_removed_by_hold", _on_echo_removed_by_hold)

	_abort_intro()
	_clear_remove_fx()
	_bound_em = weakref(em) if em != null else null

	if em == null:
		_echo_max = MAX_SLOTS
		_echo_total = -1
		update_icons(0)
		return

	if em.has_signal("echo_removed_by_hold") and not em.is_connected("echo_removed_by_hold", _on_echo_removed_by_hold):
		em.connect("echo_removed_by_hold", _on_echo_removed_by_hold)

	var limit := MAX_SLOTS
	if em.has_method("max_echoes"):
		limit = clampi(int(em.max_echoes()), 1, MAX_SLOTS)
	_echo_max = limit
	_echo_total = int(em.echo_count()) if em.has_method("echo_count") else 0

	if limit < MAX_SLOTS and DisplayServer.get_name() != "headless":
		_intro_limit = limit
		_show_five_slot_preview()
		if _is_manual_intro(em):
			_intro_manual_waiting = true
			_intro_pending = false
		else:
			_intro_pending = true
			_intro_manual_waiting = false
			_intro_wait = INTRO_DELAY
	else:
		update_icons(_echo_total)
		_fx_layer.queue_redraw()


func _show_five_slot_preview() -> void:
	for i in MAX_SLOTS:
		_icons[i].visible = true
		_icons[i].position = Vector2(i * SLOT_STEP, 0.0)
		_icons[i].rotation = 0.0
		_icons[i].scale = Vector2.ONE
		_icons[i].modulate = COL_EMPTY
	if _fx_layer != null:
		_fx_layer.queue_redraw()


func _frontend() -> Node:
	return get_tree().get_first_node_in_group("frontend")


func _is_reduced_motion() -> bool:
	var frontend := _frontend()
	if frontend == null:
		return false
	var settings = frontend.get("settings")
	return settings is Dictionary and settings.get("reduced_motion", false) == true


func _phase_scale() -> float:
	return 0.6 if _is_reduced_motion() else 1.0


func _is_transition_active() -> bool:
	if get_tree().has_group(&"room_entrance"):
		return true
	var frontend := _frontend()
	if frontend == null:
		return false
	if frontend.get("switching") == true:
		return true
	for child in frontend.get_children():
		# TransitionOverlay 是 Control（不是 CanvasLayer），时钟/iris 过场必须一并挡住开场。
		if child.get_script() != null:
			var sp: String = str(child.get_script().resource_path)
			if sp.ends_with("transition_overlay.gd"):
				return true
	return false


func _is_intro_deferred() -> bool:
	if not _defer_tokens.is_empty():
		return true
	if not get_tree().get_nodes_in_group("dialogue_blocking").is_empty():
		return true
	if get_tree().root.get_meta(&"dialogue_active", false) == true:
		return true
	return false


func _is_manual_intro(em: Node) -> bool:
	if em != null and em.get_meta(&"manual_echo_limit_intro", false) == true:
		return true
	var scene := get_tree().current_scene
	if scene != null and scene.get_meta(&"manual_echo_limit_intro", false) == true:
		return true
	return false


## 开场期间由 Session 接管暂停：比玩家 ESC 暂停高一级，玩家解除不掉。
func _set_intro_lock(enabled: bool) -> void:
	var frontend := _frontend()
	if frontend != null and frontend.has_method("lock_intro"):
		frontend.call("lock_intro", enabled)


# ---------------------------------------------------------------- 开场序列

func _begin_intro() -> void:
	_clear_remove_fx()
	_intro_pending = false
	_intro_manual_waiting = false
	_phase = Phase.LIFT
	_t = 0.0
	_crack = 0.0
	_glow_alpha = 0.0
	_hit_done = false
	_shards.clear()
	_intro_limit = clampi(_echo_max, 1, MAX_SLOTS)
	_from = _home_position()
	_mid = _center_position()
	var arc_offset := Vector2.ZERO if _is_reduced_motion() else Vector2(0.0, 26.0)
	_arc_ctrl = (_from + _mid) * 0.5 + arc_offset
	_slot_root.position = _from
	_slot_root.scale = Vector2.ONE

	for i in MAX_SLOTS:
		var start_col := _icons[i].modulate if _icons[i].visible else Color(COL_EMPTY.r, COL_EMPTY.g, COL_EMPTY.b, 0.0)
		_lift_start_colors[i] = start_col
		_icons[i].visible = true
		_icons[i].position = Vector2(i * SLOT_STEP, 0.0)
		_icons[i].rotation = 0.0
		_icons[i].scale = Vector2.ONE
		_icons[i].modulate = start_col

	# 仅在需要由 HUD 接管暂停时才抑制观察暂停并上锁，避免抢对话系统暂停控制权。
	if _intro_use_pause:
		_suppress_observation_pause()
		_set_intro_lock(true)
		_intro_locked_by_hud = true
	else:
		_intro_locked_by_hud = false

	if _intro_use_scrim:
		_fade_scrim(1.0, SCRIM_FADE_IN)

	_fx_layer.queue_redraw()
	echo_limit_intro_started.emit(_intro_limit)


func _release_intro_pause_if_owned() -> void:
	if _intro_locked_by_hud:
		_set_intro_lock(false)
		_intro_locked_by_hud = false


## 「开局暂停」设置会在 scene_changed 时先把世界灰化；开场序列不该顶着这层灰。
func _suppress_observation_pause() -> void:
	var obs := get_node_or_null("/root/ObservationPause")
	_obs_resume = obs != null and obs.get("active") == true
	if _obs_resume:
		obs.call("set_active", false)


func _restore_observation_pause() -> void:
	if not _obs_resume:
		return
	_obs_resume = false
	var obs := get_node_or_null("/root/ObservationPause")
	if obs != null and obs.has_method("set_active"):
		obs.call("set_active", true)


## 开场期间的柔和暗暮薄纱：淡入淡出。
func _fade_scrim(target: float, duration: float = SCRIM_FADE_IN) -> void:
	if _scrim == null:
		return
	if _scrim_tween != null and _scrim_tween.is_valid():
		_scrim_tween.kill()
	_scrim.visible = true
	_scrim_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_scrim_tween.tween_property(_scrim, "modulate:a", target, duration * _phase_scale()).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if target <= 0.001:
		_scrim_tween.tween_callback(func(): _scrim.visible = false)


func _hide_scrim_now() -> void:
	if _scrim == null:
		return
	if _scrim_tween != null and _scrim_tween.is_valid():
		_scrim_tween.kill()
	_scrim.modulate.a = 0.0
	_scrim.visible = false


func _ease_in_out_cubic(p: float) -> float:
	return 4.0 * p * p * p if p < 0.5 else 1.0 - pow(-2.0 * p + 2.0, 3.0) * 0.5


func _smoothstep(p: float) -> float:
	var c := clampf(p, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)


func _quad_bezier(a: Vector2, ctrl: Vector2, b: Vector2, t: float) -> Vector2:
	var u := 1.0 - t
	return a * (u * u) + ctrl * (2.0 * u * t) + b * (t * t)


func _advance_intro(delta: float) -> void:
	_t += delta
	_glow_alpha = maxf(0.0, _glow_alpha - delta * 2.8)
	var scale_dur := _phase_scale()
	match _phase:
		Phase.LIFT:
			var dur := LIFT_TIME * scale_dur
			_advance_lift(dur)
			if _t >= dur:
				_phase = Phase.HOLD
				_t = 0.0
		Phase.HOLD:
			var dur := HOLD_TIME * scale_dur
			_advance_hold(dur)
			if _t >= dur:
				_phase = Phase.SHATTER
				_t = 0.0
		Phase.SHATTER:
			var dur := SHATTER_TIME * scale_dur
			_advance_shatter(delta, dur, scale_dur)
			if _t >= dur:
				_finish_shatter()
		Phase.RETURN:
			var dur := RETURN_TIME * scale_dur
			_advance_return(dur)
			if _t >= dur:
				_finish_intro()


func _advance_lift(dur: float) -> void:
	var p := clampf(_t / maxf(0.01, dur), 0.0, 1.0)
	var e := _ease_in_out_cubic(p)
	_slot_root.position = _quad_bezier(_from, _arc_ctrl, _mid, e)
	_slot_root.scale = Vector2.ONE * lerpf(1.0, CENTER_SCALE, e)
	var reduced := _is_reduced_motion()
	for i in MAX_SLOTS:
		var bob := 0.0 if reduced else -1.0 * sin(p * PI + float(i) * 0.4)
		_icons[i].position = Vector2(i * SLOT_STEP, bob)
		_icons[i].modulate = _lift_start_colors[i].lerp(COL_SHOW, e)


func _advance_hold(dur: float) -> void:
	var p := clampf(_t / maxf(0.01, dur), 0.0, 1.0)
	_slot_root.position = _mid
	var breath := 0.0 if _is_reduced_motion() else sin(p * PI * 2.0) * 0.012
	_slot_root.scale = Vector2.ONE * (CENTER_SCALE + breath)
	for i in MAX_SLOTS:
		_icons[i].position = Vector2(i * SLOT_STEP, 0.0)
		_icons[i].modulate = COL_SHOW


func _advance_shatter(delta: float, dur: float, scale_dur: float) -> void:
	var hit_t := SHATTER_HIT * scale_dur
	var kept_steady := COL_SHOW.lerp(COL_ACTIVE, 0.35)
	var reduced := _is_reduced_motion()
	_slot_root.position = _mid
	_slot_root.scale = Vector2.ONE * CENTER_SCALE

	if _t < hit_t:
		_crack = clampf(_t / maxf(0.01, hit_t), 0.0, 1.0)
		var ce := _smoothstep(_crack)
		for i in MAX_SLOTS:
			if i < _intro_limit:
				# 保留的格子保持平稳微亮，不泛红、不抖动。
				_icons[i].position = Vector2(i * SLOT_STEP, 0.0)
				_icons[i].rotation = 0.0
				_icons[i].scale = Vector2.ONE
				_icons[i].modulate = COL_SHOW.lerp(kept_steady, ce)
			else:
				var tremble := Vector2.ZERO if reduced else Vector2(
					sin(_t * 44.0 + float(i) * 1.7) * 0.9 * _crack,
					cos(_t * 37.0 + float(i) * 1.3) * 0.7 * _crack
				)
				_icons[i].position = Vector2(i * SLOT_STEP, 0.0) + tremble
				_icons[i].rotation = 0.0
				_icons[i].scale = Vector2.ONE
				_icons[i].modulate = COL_SHOW.lerp(COL_DISSOLVE, ce)
		_fx_layer.queue_redraw()
		return

	if not _hit_done:
		_hit_done = true
		_crack = 0.0
		_glow_alpha = 1.0
		_echo_total = _count_echoes()
		if not reduced:
			_spawn_shards()
		var sfx := get_node_or_null("/root/GameSfx")
		if sfx != null and sfx.has_method("play"):
			sfx.call("play", "ghost_wall")

	var sp := clampf((_t - hit_t) / maxf(0.01, dur - hit_t), 0.0, 1.0)
	var fall := pow(sp, 1.35)
	var fade := pow(1.0 - _smoothstep(sp), 1.3)
	var bump := 0.0 if reduced else sin(clampf(sp * 2.1, 0.0, 1.0) * PI)

	for i in MAX_SLOTS:
		if i < _intro_limit:
			_icons[i].visible = true
			_icons[i].position = Vector2(i * SLOT_STEP, -2.5 * bump)
			_icons[i].rotation = 0.0
			_icons[i].scale = Vector2.ONE * (1.0 + 0.06 * bump)
			_icons[i].modulate = kept_steady
		else:
			_icons[i].visible = fade > 0.02
			var drift_x := 0.0 if reduced else fall * 8.0
			var drift_y := fall * 16.0 if reduced else fall * 34.0
			var tilt := 0.0 if reduced else fall * 0.24 * (1.0 if i % 2 == 0 else -1.0)
			_icons[i].position = Vector2(i * SLOT_STEP + drift_x, drift_y)
			_icons[i].rotation = tilt
			_icons[i].scale = Vector2.ONE * lerpf(1.0, 0.72, fall)
			_icons[i].modulate = Color(COL_DISSOLVE.r, COL_DISSOLVE.g, COL_DISSOLVE.b, COL_DISSOLVE.a * fade)

	_update_shards(delta)
	_fx_layer.queue_redraw()


func _finish_shatter() -> void:
	# 先解暂停，再让 UI 飞回去 —— 玩家在图标归位的过程中就能继续操作。
	_release_intro_pause_if_owned()
	if _intro_use_scrim:
		_fade_scrim(0.0, SCRIM_FADE_OUT)
	_phase = Phase.RETURN
	_t = 0.0
	_from = _slot_root.position
	_mid = _home_position()
	var arc_offset := Vector2.ZERO if _is_reduced_motion() else Vector2(0.0, -18.0)
	_arc_ctrl = (_from + _mid) * 0.5 + arc_offset
	_crack = 0.0
	_glow_alpha = 0.0
	_shards.clear()
	_slot_root.scale = Vector2.ONE * CENTER_SCALE
	_echo_total = _count_echoes()
	var kept_steady := COL_SHOW.lerp(COL_ACTIVE, 0.35)
	for i in MAX_SLOTS:
		_icons[i].rotation = 0.0
		_icons[i].scale = Vector2.ONE
		if i >= _intro_limit:
			_icons[i].visible = false
		else:
			_icons[i].visible = true
			_icons[i].position = Vector2(i * SLOT_STEP, 0.0)
			_icons[i].modulate = kept_steady
	_fx_layer.queue_redraw()


func _advance_return(dur: float) -> void:
	var p := clampf(_t / maxf(0.01, dur), 0.0, 1.0)
	var e := _ease_in_out_cubic(p)
	_slot_root.position = _quad_bezier(_from, _arc_ctrl, _mid, e)
	_slot_root.scale = Vector2.ONE * lerpf(CENTER_SCALE, 1.0, e)
	var kept_steady := COL_SHOW.lerp(COL_ACTIVE, 0.35)
	for i in MAX_SLOTS:
		if i < _intro_limit:
			_icons[i].visible = true
			_icons[i].position = Vector2(i * SLOT_STEP, 0.0)
			_icons[i].modulate = kept_steady.lerp(_slot_color(i), e)


## 槽位归位后的最终颜色：有虚影的格子亮，剩下的是「本关名额」。
func _slot_color(index: int) -> Color:
	if index < _echo_total:
		return COL_ACTIVE
	if index < _echo_max:
		return COL_SLOT if _echo_max < MAX_SLOTS else COL_EMPTY
	return COL_EMPTY


func _finish_intro() -> void:
	var finished_limit := _intro_limit
	_phase = Phase.NONE
	_hit_done = false
	_crack = 0.0
	_glow_alpha = 0.0
	_slot_root.position = _home_position()
	_slot_root.scale = Vector2.ONE
	_reset_slot_transforms()
	_echo_total = _count_echoes()
	update_icons(_echo_total)
	_hide_scrim_now()
	_fx_layer.queue_redraw()
	if _obs_resume:
		_restore_observation_pause()
	echo_limit_intro_finished.emit(finished_limit)


## 开场中被迫换房或调用 skip_intro() 时把暂停和 UI 都收干净。
func _abort_intro() -> void:
	_clear_remove_fx()
	if _phase == Phase.NONE and not _intro_pending and not _intro_manual_waiting and not _headless_fast_finish:
		return
	_release_intro_pause_if_owned()
	_phase = Phase.NONE
	_intro_pending = false
	_intro_manual_waiting = false
	_headless_fast_finish = false
	_hit_done = false
	_crack = 0.0
	_glow_alpha = 0.0
	_shards.clear()
	_slot_root.position = _home_position()
	_slot_root.scale = Vector2.ONE
	_reset_slot_transforms()
	_hide_scrim_now()
	_fx_layer.queue_redraw()
	if _obs_resume:
		_restore_observation_pause()


func _home_position() -> Vector2:
	var vp := get_viewport_rect().size
	return Vector2(vp.x - 190.0, 25.0)


func _center_position() -> Vector2:
	var vp := get_viewport_rect().size
	return Vector2((vp.x - GROUP_W) * 0.5, vp.y * 0.46 - SLOT_H * 0.5)


func _reset_slot_transforms() -> void:
	if _slot_root != null:
		_slot_root.position = _home_position()
		_slot_root.scale = Vector2.ONE
	for i in _icons.size():
		_icons[i].position = Vector2(i * SLOT_STEP, 0.0)
		_icons[i].rotation = 0.0
		_icons[i].scale = Vector2.ONE


func _append_shards_for_slot(target: Array[Dictionary], slot_idx: int) -> void:
	var cx := float(slot_idx) * SLOT_STEP + SLOT_W * 0.5
	var cy := SLOT_H * 0.5
	var count := 8
	for k in count:
		var ang := -PI * 0.5 + (float(k) / float(count) - 0.5) * 2.8 + float(slot_idx) * 0.17
		var speed := 24.0 + float((k * 29 + slot_idx * 17) % 5) * 11.0
		target.append({
			"pos": Vector2(cx + cos(ang) * 4.0, cy + sin(ang) * 4.0),
			"vel": Vector2(cos(ang) * speed, sin(ang) * speed - 18.0),
			"size": 1.3 + float((k + slot_idx) % 3) * 0.65,
			"life": 0.62 + 0.09 * float(k % 4),
			"max_life": 0.62 + 0.09 * float(k % 4),
			"col": COL_CORE if k % 3 == 0 else COL_DISSOLVE,
		})


func _spawn_shards() -> void:
	_shards.clear()
	for i in range(_intro_limit, MAX_SLOTS):
		_append_shards_for_slot(_shards, i)


func _step_shards_array(target: Array[Dictionary], delta: float) -> Array[Dictionary]:
	var alive: Array[Dictionary] = []
	for shard in target:
		var life: float = float(shard["life"]) - delta
		if life <= 0.0:
			continue
		var vel: Vector2 = shard["vel"]
		vel.y += 130.0 * delta
		vel *= maxf(0.0, 1.0 - 1.6 * delta)
		shard["vel"] = vel
		shard["pos"] = (shard["pos"] as Vector2) + vel * delta
		shard["life"] = life
		alive.append(shard)
	return alive


func _update_shards(delta: float) -> void:
	_shards = _step_shards_array(_shards, delta)


func _draw_shards_list(target: Array[Dictionary]) -> void:
	for shard in target:
		var life: float = float(shard["life"])
		if life <= 0.0:
			continue
		var max_life: float = maxf(0.01, float(shard["max_life"]))
		var ratio := clampf(life / max_life, 0.0, 1.0)
		var c: Color = shard["col"]
		var pos: Vector2 = shard["pos"]
		var radius: float = float(shard["size"])
		_fx_layer.draw_circle(pos, radius, Color(c.r, c.g, c.b, ratio * 0.78))


func _draw_glow_for_slot(slot_idx: int, glow_alpha: float) -> void:
	var center := Vector2(float(slot_idx) * SLOT_STEP + SLOT_W * 0.5, SLOT_H * 0.5)
	var base_r := 18.0 + (1.0 - glow_alpha) * 10.0
	_fx_layer.draw_circle(center, base_r * 1.15, Color(COL_DISSOLVE.r, COL_DISSOLVE.g, COL_DISSOLVE.b, 0.08 * glow_alpha))
	_fx_layer.draw_circle(center, base_r * 0.72, Color(COL_CORE.r, COL_CORE.g, COL_CORE.b, 0.14 * glow_alpha))
	_fx_layer.draw_circle(center, base_r * 0.36, Color(1.0, 0.96, 0.88, 0.16 * glow_alpha))


func _draw_intro_fx() -> void:
	if _glow_alpha > 0.01:
		for i in range(_intro_limit, MAX_SLOTS):
			_draw_glow_for_slot(i, _glow_alpha)

	for fx in _remove_fx:
		var ga: float = float(fx.get("glow", 0.0))
		if ga > 0.01:
			_draw_glow_for_slot(int(fx["slot"]), ga)

	_draw_shards_list(_shards)
	_draw_shards_list(_remove_shards)


func _clear_remove_fx() -> void:
	if _hold_shake_idx >= 0 and _hold_shake_idx < _icons.size():
		_icons[_hold_shake_idx].position = Vector2(_hold_shake_idx * SLOT_STEP, 0.0)
		_icons[_hold_shake_idx].rotation = 0.0
		_icons[_hold_shake_idx].scale = Vector2.ONE
		if _phase == Phase.NONE:
			_icons[_hold_shake_idx].modulate = _slot_color(_hold_shake_idx)
	_hold_shake_idx = -1
	_hold_shake_t = 0.0
	for fx in _remove_fx:
		var spr: TextureRect = fx.get("sprite") as TextureRect
		if is_instance_valid(spr):
			spr.queue_free()
	_remove_fx.clear()
	_remove_shards.clear()
	if _fx_layer != null:
		_fx_layer.queue_redraw()


func _on_echo_removed_by_hold(slot_index: int) -> void:
	if _phase != Phase.NONE or slot_index < 0 or slot_index >= MAX_SLOTS:
		return
	if _hold_shake_idx >= 0 and _hold_shake_idx < _icons.size():
		_icons[_hold_shake_idx].position = Vector2(_hold_shake_idx * SLOT_STEP, 0.0)
		_icons[_hold_shake_idx].rotation = 0.0
		_icons[_hold_shake_idx].scale = Vector2.ONE
	_hold_shake_idx = -1
	_hold_shake_t = 0.0

	_echo_total = _count_echoes()
	update_icons(_echo_total)

	var ghost := TextureRect.new()
	ghost.texture = ECHO_ICON
	ghost.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ghost.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ghost.size = Vector2(SLOT_W, SLOT_H)
	ghost.position = Vector2(float(slot_index) * SLOT_STEP, 0.0)
	ghost.pivot_offset = Vector2(SLOT_W * 0.5, SLOT_H * 0.5)
	ghost.modulate = COL_DISSOLVE
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slot_root.add_child(ghost)
	if is_instance_valid(_fx_layer):
		_slot_root.move_child(ghost, _fx_layer.get_index())

	_remove_fx.append({
		"sprite": ghost,
		"slot": slot_index,
		"t": 0.0,
		"dur": REMOVE_FALL_TIME * _phase_scale(),
		"glow": 1.0,
	})
	if not _is_reduced_motion():
		_append_shards_for_slot(_remove_shards, slot_index)

	var sfx := get_node_or_null("/root/GameSfx")
	if sfx != null and sfx.has_method("play"):
		sfx.call("play", "ghost_wall")
	if _fx_layer != null:
		_fx_layer.queue_redraw()


func _update_q_hold_and_remove_fx(delta: float) -> void:
	var reduced := _is_reduced_motion()
	var em: Node = _bound_em.get_ref() if _bound_em != null else null
	var progress := 0.0
	if em != null and em.has_method("q_hold_progress"):
		progress = float(em.call("q_hold_progress"))

	if progress > HOLD_SHAKE_DEADZONE and _echo_total > 0:
		var target_idx := clampi(_echo_total - 1, 0, _echo_max - 1)
		if _hold_shake_idx != target_idx:
			if _hold_shake_idx >= 0 and _hold_shake_idx < _icons.size():
				_icons[_hold_shake_idx].position = Vector2(_hold_shake_idx * SLOT_STEP, 0.0)
				_icons[_hold_shake_idx].rotation = 0.0
				_icons[_hold_shake_idx].scale = Vector2.ONE
				_icons[_hold_shake_idx].modulate = _slot_color(_hold_shake_idx)
			_hold_shake_idx = target_idx
		_hold_shake_t += delta
		var crack := clampf((progress - HOLD_SHAKE_DEADZONE) / (1.0 - HOLD_SHAKE_DEADZONE), 0.0, 1.0)
		var ce := _smoothstep(crack)
		var tremble := Vector2.ZERO if reduced else Vector2(
			sin(_hold_shake_t * 44.0 + float(target_idx) * 1.7) * 1.1 * crack,
			cos(_hold_shake_t * 37.0 + float(target_idx) * 1.3) * 0.85 * crack
		)
		_icons[target_idx].position = Vector2(target_idx * SLOT_STEP, 0.0) + tremble
		_icons[target_idx].rotation = 0.0
		_icons[target_idx].scale = Vector2.ONE
		_icons[target_idx].modulate = COL_ACTIVE.lerp(COL_DISSOLVE, ce)
	elif _hold_shake_idx >= 0:
		if _hold_shake_idx < _icons.size():
			_icons[_hold_shake_idx].position = Vector2(_hold_shake_idx * SLOT_STEP, 0.0)
			_icons[_hold_shake_idx].rotation = 0.0
			_icons[_hold_shake_idx].scale = Vector2.ONE
			_icons[_hold_shake_idx].modulate = _slot_color(_hold_shake_idx)
		_hold_shake_idx = -1
		_hold_shake_t = 0.0

	var had_fx := not _remove_fx.is_empty() or not _remove_shards.is_empty()
	if not _remove_fx.is_empty():
		var active_fx: Array[Dictionary] = []
		var max_bump := 0.0
		var max_slot := -1
		for fx in _remove_fx:
			var t: float = float(fx["t"]) + delta
			var dur: float = maxf(0.01, float(fx["dur"]))
			var glow: float = maxf(0.0, float(fx["glow"]) - delta * 2.8)
			fx["t"] = t
			fx["glow"] = glow
			var sp := clampf(t / dur, 0.0, 1.0)
			var fall := pow(sp, 1.35)
			var fade := pow(1.0 - _smoothstep(sp), 1.3)
			var slot: int = int(fx["slot"])
			var spr: TextureRect = fx.get("sprite") as TextureRect
			if is_instance_valid(spr):
				var drift_x := 0.0 if reduced else fall * 8.0
				var drift_y := fall * 16.0 if reduced else fall * 34.0
				var tilt := 0.0 if reduced else fall * 0.24 * (1.0 if slot % 2 == 0 else -1.0)
				spr.position = Vector2(float(slot) * SLOT_STEP + drift_x, drift_y)
				spr.rotation = tilt
				spr.scale = Vector2.ONE * lerpf(1.0, 0.72, fall)
				spr.modulate = Color(COL_DISSOLVE.r, COL_DISSOLVE.g, COL_DISSOLVE.b, COL_DISSOLVE.a * fade)
				spr.visible = fade > 0.02
			if not reduced and sp < 1.0:
				var bump := sin(clampf(sp * 2.1, 0.0, 1.0) * PI)
				if bump > max_bump:
					max_bump = bump
				if slot > max_slot:
					max_slot = slot
			if sp >= 1.0:
				if is_instance_valid(spr):
					spr.queue_free()
			else:
				active_fx.append(fx)
		_remove_fx = active_fx

		for i in _echo_max:
			if i == _hold_shake_idx:
				continue
			if max_bump > 0.0 and i < mini(_echo_total, max_slot):
				_icons[i].position = Vector2(i * SLOT_STEP, -2.2 * max_bump)
				_icons[i].scale = Vector2.ONE * (1.0 + 0.05 * max_bump)
			else:
				_icons[i].position = Vector2(i * SLOT_STEP, 0.0)
				_icons[i].scale = Vector2.ONE

	if not _remove_shards.is_empty():
		_remove_shards = _step_shards_array(_remove_shards, delta)

	if had_fx and _fx_layer != null:
		_fx_layer.queue_redraw()


# ---------------------------------------------------------------- 对外接口

## 登记一个阻塞令牌，使开场虚影收束动画暂缓（例如对话尚未播完）。
func defer_intro(token: StringName = &"dialogue") -> void:
	_defer_tokens[token] = true


## 释放阻塞令牌；若无其他阻塞且处于待播状态，稍停顿后自动开始动画。
func release_intro(token: StringName = &"dialogue") -> void:
	_defer_tokens.erase(token)
	if _intro_pending and not _is_intro_deferred():
		_intro_wait = minf(_intro_wait, RELEASE_DELAY)


## 当前是否正在等待或播放第四章虚影收束动画。
func is_intro_busy() -> bool:
	return _intro_pending or _phase != Phase.NONE or _headless_fast_finish


## 手动触发虚影收束动画（供对话系统在台词中段插入使用）。
## with_pause=false / with_scrim=false 时不会抢夺对话的暂停与遮罩控制权。
func play_intro(with_pause: bool = true, with_scrim: bool = true) -> bool:
	_sync_room_echo_manager()
	if _phase != Phase.NONE or _headless_fast_finish:
		return false
	_echo_total = _count_echoes()
	_intro_limit = clampi(_echo_max, 1, MAX_SLOTS)
	_intro_use_pause = with_pause
	_intro_use_scrim = with_scrim
	_intro_manual_waiting = false
	_intro_pending = false
	if DisplayServer.get_name() == "headless":
		_headless_fast_finish = true
		echo_limit_intro_started.emit(_intro_limit)
		return true
	_begin_intro()
	return true


## 立即结束或跳过当前/待播的虚影收束动画并释放暂停锁。
func skip_intro() -> void:
	var was_active := _phase != Phase.NONE or _intro_pending or _intro_manual_waiting or _headless_fast_finish
	if not was_active:
		return
	var limit := _intro_limit
	_abort_intro()
	_echo_total = _count_echoes()
	update_icons(_echo_total)
	echo_limit_intro_finished.emit(limit)


func update_icons(total: int) -> void:
	_echo_total = total
	if _phase != Phase.NONE or _intro_pending or _intro_manual_waiting:
		return
	for index in _icons.size():
		var within_limit := index < _echo_max
		_icons[index].visible = within_limit
		if within_limit:
			_icons[index].modulate = _slot_color(index)
	if _fx_layer != null:
		_fx_layer.queue_redraw()


## 保持原有无框纯文字淡出提示（供 R 复位与第三章光感应器引导使用）。
func flash(text: String) -> void:
	_flash.text = text
	_flash_time = FLASH_DURATION
	_flash.modulate.a = 1.0


func _count_echoes() -> int:
	var em := get_tree().get_first_node_in_group("echo_manager")
	if em == null or not em.has_method("echo_count"):
		return 0
	if em.has_method("max_echoes"):
		_echo_max = clampi(int(em.max_echoes()), 1, MAX_SLOTS)
	return int(em.echo_count())
