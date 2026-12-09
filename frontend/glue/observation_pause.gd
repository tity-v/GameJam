extends Node
## P 键暂停观察，与 Esc 菜单分开；计时、角色和机关一起冻结。
var active := false
var colors := preload("res://frontend/glue/pause_colors.gd").new()
var view_camera: Camera2D
var view_origin := Vector2.ZERO
var return_tween: Tween
var _pan_bounds := Rect2()
var _saved_process_mode: ProcessMode = Node.PROCESS_MODE_INHERIT
var _has_origin := false
const VIEW_SPEED := 520.0
const LIMIT_UNSET := 9000000

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().scene_changed.connect(on_room)
	on_room.call_deferred()

func on_room() -> void:
	_clear_camera_control()
	if active:
		set_active(false)
	var room := get_tree().current_scene
	if room == null or not room.has_node("Player"):
		return
	var settings := preload("res://frontend/glue/store.gd").new().read_record("settings")
	if settings.ok and settings.data.get("start_paused", false) == true:
		set_active(true)

func is_controlling_camera(cam: Camera2D) -> bool:
	return is_instance_valid(view_camera) and view_camera == cam and (active or (return_tween != null and return_tween.is_running()))

func _process(delta: float) -> void:
	if not active or not is_instance_valid(view_camera):
		return
	var direction := Vector2(
		Input.get_axis("move_left", "move_right"),
		float(Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W))
	).normalized()
	if direction == Vector2.ZERO:
		return
	view_camera.global_position = _clamp_to_bounds(view_camera.global_position + direction * VIEW_SPEED * delta)

func _input(event: InputEvent) -> void:
	var in_transition := get_tree().has_group(&"scene_transition") or get_tree().has_group(&"room_entrance")
	if _intro_locked() or (in_transition and not active):
		# 转场和开场演出期间，P 与 ESC 都不许打断。
		if event.is_action_pressed("pause") or (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_P):
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_P:
		var room := get_tree().current_scene
		if room != null and room.has_node("Player") and (active or not get_tree().paused):
			set_active(not active)
			get_viewport().set_input_as_handled()
	elif active and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()


## HUD 开场序列的暂停锁（比玩家暂停高一级）。
func _intro_locked() -> bool:
	var frontend := get_tree().get_first_node_in_group("frontend")
	return frontend != null and frontend.get("intro_locked") == true

func set_active(enabled: bool) -> void:
	if enabled:
		var interrupting_return := return_tween != null and return_tween.is_running()
		if interrupting_return:
			return_tween.kill()
			return_tween = null
		var current_cam := get_viewport().get_camera_2d()
		if not interrupting_return or not is_instance_valid(view_camera) or view_camera != current_cam:
			view_camera = current_cam
			_has_origin = false
		if is_instance_valid(view_camera):
			if not _has_origin:
				view_origin = view_camera.position
				_saved_process_mode = view_camera.process_mode
				_has_origin = true
			view_camera.force_update_scroll()
			_pan_bounds = _compute_camera_bounds(view_camera, get_tree().current_scene)
			var start_center := _clamp_to_bounds(view_camera.get_screen_center_position())
			view_camera.global_position = start_center
			view_camera.reset_smoothing()
			view_camera.force_update_scroll()
			view_camera.process_mode = Node.PROCESS_MODE_ALWAYS
	active = enabled
	get_tree().paused = enabled
	colors.apply(get_tree().current_scene, enabled)
	if not enabled and is_instance_valid(view_camera):
		var pan_end := view_camera.global_position
		var target_center := _target_screen_center()
		if pan_end.distance_squared_to(target_center) < 0.25:
			_restore_camera_control()
		else:
			return_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
			return_tween.tween_method(
				func(weight: float) -> void:
					if is_instance_valid(view_camera):
						view_camera.global_position = _clamp_to_bounds(pan_end.lerp(_target_screen_center(), weight)),
				0.0,
				1.0,
				0.35
			).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			return_tween.finished.connect(_restore_camera_control)

func _restore_camera_control() -> void:
	return_tween = null
	if is_instance_valid(view_camera):
		if view_camera.has_method("snap_to_target"):
			view_camera.call("snap_to_target")
		else:
			view_camera.position = view_origin
			view_camera.reset_smoothing()
		view_camera.process_mode = _saved_process_mode
	_has_origin = false

func _clear_camera_control() -> void:
	if return_tween != null and return_tween.is_running():
		return_tween.kill()
	return_tween = null
	if is_instance_valid(view_camera) and _has_origin:
		view_camera.process_mode = _saved_process_mode
	view_camera = null
	_has_origin = false

func _target_screen_center() -> Vector2:
	if not is_instance_valid(view_camera):
		return Vector2.ZERO
	var desired: Vector2
	if view_camera.has_method("_desired_position"):
		desired = view_camera.call("_desired_position")
	elif view_camera.get_parent() is Node2D:
		desired = (view_camera.get_parent() as Node2D).to_global(view_origin)
	else:
		desired = view_origin
	return _clamp_to_bounds(desired)

func _clamp_to_bounds(pos: Vector2) -> Vector2:
	return Vector2(
		clampf(pos.x, _pan_bounds.position.x, _pan_bounds.end.x),
		clampf(pos.y, _pan_bounds.position.y, _pan_bounds.end.y)
	)

func _compute_camera_bounds(cam: Camera2D, room: Node) -> Rect2:
	var vp_size := get_viewport().get_visible_rect().size
	var zoom := Vector2(maxf(absf(cam.zoom.x), 0.001), maxf(absf(cam.zoom.y), 0.001))
	var half := (vp_size * 0.5) / zoom
	var screen_center := cam.get_screen_center_position()
	var fallback := _room_fallback_bounds(room, screen_center, half)

	var left := float(cam.limit_left) if cam.limit_left > -LIMIT_UNSET else fallback.position.x
	var right := float(cam.limit_right) if cam.limit_right < LIMIT_UNSET else fallback.end.x
	var top := float(cam.limit_top) if cam.limit_top > -LIMIT_UNSET else fallback.position.y
	var bottom := float(cam.limit_bottom) if cam.limit_bottom < LIMIT_UNSET else fallback.end.y

	var min_x := left + half.x
	var max_x := right - half.x
	if cam.get("vertical_only") == true or min_x > max_x:
		min_x = screen_center.x
		max_x = screen_center.x

	var min_y := top + half.y
	var max_y := bottom - half.y
	if min_y > max_y:
		min_y = screen_center.y
		max_y = screen_center.y

	return Rect2(Vector2(min_x, min_y), Vector2(max_x - min_x, max_y - min_y))

func _room_fallback_bounds(room: Node, screen_center: Vector2, half: Vector2) -> Rect2:
	if room != null:
		var bg := room.get_node_or_null("Background") as Polygon2D
		if bg != null and not (bg.get_parent() is CanvasLayer) and bg.polygon.size() >= 3:
			var p0 := bg.to_global(bg.polygon[0])
			var rect := Rect2(p0, Vector2.ZERO)
			for pt in bg.polygon:
				rect = rect.expand(bg.to_global(pt))
			if rect.size.x > 0.0 and rect.size.y > 0.0:
				return rect
		var world := room.get_node_or_null("World") as TileMapLayer
		if world != null and world.tile_set != null:
			var used := world.get_used_rect()
			if used.size != Vector2i.ZERO:
				var ts := Vector2(world.tile_set.tile_size)
				return Rect2(world.to_global(Vector2(used.position) * ts), Vector2(used.size) * ts)
	return Rect2(screen_center - half, half * 2.0)
