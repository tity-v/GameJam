@tool
extends "res://graybox/glue/platform.gd"

const Switch = preload("res://graybox/glue/component_echo.gd")
enum Phase { PARKED, RISING, TOP_WAIT, FALLING, BOTTOM_WAIT }

## 与门的多个压板一致，所有已连开关同时激活时运行。
@export var trigger_paths: Array[NodePath] = []
## 兼容原来自动往返的移动平台，接入开关后按正常触发逻辑运行。
@export var automatic_when_unwired := false
@export var rise_accel := 480.0
@export var up_speed := 100.0
@export var fall_accel := 420.0
@export var fall_speed := 280.0
@export var top_dwell := 1.8
@export var departure_delay := 0.0
@export var bottom_dwell := 1.2
## 默认持续供电时停留在顶部，断开链接才下降；需要自动往返循环的关卡（如 3-2）可显式开启。
@export var auto_cycle := false

var travel_speed := 0.0
var powered := false
var phase := Phase.PARKED
var _wait := 0.0
var _reset_pending := false

func _ready() -> void:
	super._ready()
	if not Engine.is_editor_hint():
		process_physics_priority = 0 if _uses_automatic_route() else 22

func reset_mechanism() -> void:
	travel_speed = 0.0
	if _uses_automatic_route():
		super.reset_mechanism()
		return
	_reset_pending = true

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or invalid_marker(start_point) or invalid_marker(end_point):
		return
	if _uses_automatic_route():
		powered = true
		super._physics_process(delta)
		return
	var start := route_start()
	var target := route_end()
	var length := start.distance_to(target)
	if _reset_pending:
		_reset_pending = false
		distance = 0.0
		powered = false
		phase = Phase.PARKED
		_wait = 0.0
		global_position = start
		return
	if is_zero_approx(length):
		return
	powered = _triggers_active()
	if phase == Phase.RISING and not powered:
		phase = Phase.FALLING
	match phase:
		Phase.PARKED:
			_wait = _wait + delta if powered else 0.0
			var effective_delay := minf(departure_delay, 0.35) if _has_player_aboard() else departure_delay
			if powered and _wait >= effective_delay:
				_wait = 0.0
				phase = Phase.RISING
		Phase.RISING:
			var cruise := speed_override if speed_override > 0.0 else up_speed
			travel_speed = minf(travel_speed + rise_accel * delta, cruise)
			distance = minf(distance + travel_speed * delta, length)
			if distance >= length:
				travel_speed = 0.0
				phase = Phase.TOP_WAIT
				_wait = 0.0
		Phase.TOP_WAIT:
			if not powered:
				phase = Phase.FALLING
			elif auto_cycle:
				_wait += delta
				if _wait >= top_dwell:
					phase = Phase.FALLING
		Phase.FALLING:
			travel_speed = maxf(travel_speed - fall_accel * delta, -fall_speed)
			distance = clampf(distance + travel_speed * delta, 0.0, length)
			if distance <= 0.0:
				travel_speed = 0.0
				phase = Phase.BOTTOM_WAIT
				_wait = 0.0
		Phase.BOTTOM_WAIT:
			_wait += delta
			if _wait >= bottom_dwell:
				_wait = 0.0
				phase = Phase.RISING if powered and is_zero_approx(departure_delay) else Phase.PARKED
	var next := start.lerp(target, distance / length)
	var motion := next - global_position
	if not motion.is_zero_approx():
		var limit := _rider_motion_limit(motion)
		if limit < 1.0:
			next = global_position + motion * limit
			distance = start.distance_to(next)
			travel_speed = 0.0
	global_position = next

func _rider_motion_limit(motion: Vector2) -> float:
	var collision := $Collision as CollisionShape2D
	var platform_rect := collision.global_transform * Rect2(-collision.shape.size * 0.5, collision.shape.size)
	var limit := 1.0
	for actor in get_tree().get_nodes_in_group("player"):
		if actor.is_dead:
			continue
		var hit := actor.get_node_or_null("Collision") as CollisionShape2D
		if hit == null or not hit.shape is RectangleShape2D:
			continue
		var body := hit.global_transform * Rect2(-hit.shape.size * 0.5, hit.shape.size)
		if body.end.x <= platform_rect.position.x or body.position.x >= platform_rect.end.x:
			continue
		var riding := motion.y < 0.0 and absf(body.end.y - platform_rect.position.y) < 6.0
		var underneath := not collision.one_way_collision and motion.y > 0.0 and absf(body.position.y - platform_rect.end.y) < 6.0
		if not riding and not underneath:
			continue
		var probe := RectangleShape2D.new()
		probe.size = Vector2(maxf(4.0, hit.shape.size.x - 2.0), maxf(4.0, hit.shape.size.y - 2.0))
		var probe_xform := hit.global_transform
		probe_xform.origin.y += -0.5 if riding else 0.5
		var query := PhysicsShapeQueryParameters2D.new()
		query.shape = probe
		query.transform = probe_xform
		query.motion = motion
		query.collision_mask = 1
		query.exclude = [get_rid(), actor.get_rid()]
		query.margin = 0.0
		var fraction := get_world_2d().direct_space_state.cast_motion(query)
		limit = minf(limit, fraction[0])
	return limit

func _uses_automatic_route() -> bool:
	return automatic_when_unwired and trigger_paths.is_empty()

func _triggers_active() -> bool:
	if trigger_paths.is_empty():
		return false
	for path in trigger_paths:
		if not Switch.switch_on(get_node_or_null(path)):
			return false
	return true

## 本体已站在升降台上时缩短发车前摇，免去干等。
func _has_player_aboard() -> bool:
	var collision := get_node_or_null("Collision") as CollisionShape2D
	if collision == null or not collision.shape is RectangleShape2D:
		return false
	var platform_rect := collision.global_transform * Rect2(-collision.shape.size * 0.5, collision.shape.size)
	for actor in get_tree().get_nodes_in_group("player"):
		if actor.is_dead:
			continue
		var hit := actor.get_node_or_null("Collision") as CollisionShape2D
		if hit == null or not hit.shape is RectangleShape2D:
			continue
		var body := hit.global_transform * Rect2(-hit.shape.size * 0.5, hit.shape.size)
		if body.end.x > platform_rect.position.x and body.position.x < platform_rect.end.x and absf(body.end.y - platform_rect.position.y) < 6.0:
			return true
	return false

func _get_configuration_warnings() -> PackedStringArray:
	var warnings := super._get_configuration_warnings()
	for path in trigger_paths:
		var source := get_node_or_null(path)
		if source == null or not "active" in source:
			warnings.append("请选择能提供开关状态的组件。")
			break
	return warnings
