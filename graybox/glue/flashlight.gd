@tool
extends CharacterBody2D
## 初始摆放位置是手电的刷新点；被携带时光源跟着真实道具移动。
const Lights = preload("res://graybox/glue/light_sources.gd")
const Bounds = preload("res://scripts/actor_bounds.gd")

@export var pickup_area := Rect2(-24, -52, 48, 56)
@export var glow_radii := Vector2(48, 78)
@export var carried_radii := Lights.Data.FLASHLIGHT_RADII
@export var gravity := 1600.0
@export var max_fall_speed := 900.0
@export var return_y := 750.0
@export var ground_friction := 1400.0
@export var air_drag := 180.0
@export var bounce := 0.22
@export var bounce_min_speed := 150.0
@export var drop_inherit_x := 0.30

## 录像仍会重现持灯光圈。有些关卡让实体灯留在原处供本体重拾。
@export var accepts_echo := true
## 高层掉灯可经回收口回到指定站台。默认在死亡位置掉落。
@export var high_drop_return: Marker2D
@export var high_drop_ceiling := 0.0

var carrier: Node2D
var _spawn := Vector2.ZERO
var _spawn_parent: Node2D
var _spawn_local := Vector2.ZERO
var _snap_frames := 0
var _support: Node2D
var _support_last_pos := Vector2.ZERO
var _last_support_vel := Vector2.ZERO
var radii: Vector2:
	get: return carried_radii if is_instance_valid(carrier) and Bounds.available(carrier) and carrier.get("_fading") != true else glow_radii

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	add_to_group("mechanism")
	add_to_group("torch_light")
	motion_mode = CharacterBody2D.MOTION_MODE_GROUNDED
	floor_snap_length = 8.0
	floor_stop_on_slope = true
	platform_floor_layers = 0
	platform_on_leave = CharacterBody2D.PLATFORM_ON_LEAVE_ADD_VELOCITY
	if get_parent() is PhysicsBody2D:
		_spawn_parent = get_parent() as Node2D
		_spawn_local = position
		var start_global := global_position
		top_level = true
		global_position = start_global
	else:
		_spawn = position
	process_physics_priority = 5

func light_strength() -> int:
	return Lights.Data.Strength.FULL if is_instance_valid(carrier) and Bounds.available(carrier) and carrier.get("_fading") != true else Lights.Data.Strength.NONE

func try_pick_up(body: Node2D) -> bool:
	if carrier != null or not (body.is_in_group("player") or body.is_in_group("echo")) or not Bounds.available(body):
		return false
	if body.is_in_group("echo") and (not accepts_echo or body.get("_fading") == true):
		return false
	if is_instance_valid(body.carried_flashlight):
		return false
	carrier = body
	carrier.carried_flashlight = self
	if carrier.is_in_group("player"):
		carrier.died.connect(_drop)
	elif carrier.has_method("_apply_light"):
		carrier._apply_light()
	$Collision.disabled = true
	global_position = Bounds.rect(carrier).get_center()
	return true

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if typeof(carrier) != TYPE_NIL and not is_instance_valid(carrier):
		_release()
	if is_instance_valid(carrier):
		if carrier.is_in_group("echo"):
			if not Bounds.available(carrier) or carrier.get("_fading") == true:
				_drop()
				return
			for player in get_tree().get_nodes_in_group("player"):
				if Bounds.available(player) and not is_instance_valid(player.carried_flashlight) and Bounds.rect(player).intersects(Bounds.rect(carrier).grow(6)):
					_release()
					try_pick_up(player)
					return
		global_position = Bounds.rect(carrier).get_center()
		return

	var previous := _body_rect()
	if _snap_frames > 0 and is_instance_valid(_spawn_parent):
		_snap_frames -= 1
		global_position = _spawn_parent.to_global(_spawn_local)
		velocity = Vector2.ZERO
		_clear_support()

	var prev_support := _support if is_instance_valid(_support) else null
	var step_support_vel := Vector2.ZERO
	if prev_support != null:
		var support_delta := prev_support.global_position - _support_last_pos
		if delta > 0.0:
			step_support_vel = support_delta / delta
			_last_support_vel = step_support_vel
		if not support_delta.is_zero_approx():
			# 临时排除支撑体自身避免同帧挤压微嵌卡住位移，同时保持墙体与门板碰撞阻挡。
			add_collision_exception_with(prev_support)
			move_and_collide(support_delta)
			remove_collision_exception_with(prev_support)

	var pre_vy := velocity.y
	var was_on_floor := is_on_floor()
	var drag := ground_friction if was_on_floor else air_drag
	velocity.x = move_toward(velocity.x, 0.0, drag * delta)
	velocity.y = minf(velocity.y + gravity * delta, max_fall_speed)
	move_and_slide()

	if is_on_floor() and not was_on_floor and pre_vy >= bounce_min_speed:
		velocity.y = -pre_vy * bounce
		_clear_support()
	else:
		_refresh_support(prev_support, step_support_vel)

	if global_position.y >= return_y or _touches_spike(previous.merge(_body_rect())):
		reset_mechanism()
		return
	var area := global_transform * pickup_area
	for body in get_tree().get_nodes_in_group("player"):
		if Bounds.available(body) and Bounds.rect(body).intersects(area) and try_pick_up(body):
			break
	if accepts_echo and carrier == null:
		for body in get_tree().get_nodes_in_group("echo"):
			if Bounds.available(body) and Bounds.rect(body).intersects(area) and try_pick_up(body):
				break

func _body_rect() -> Rect2:
	var hit := $Collision as CollisionShape2D
	var size: Vector2 = hit.shape.size
	return hit.global_transform * Rect2(-size * 0.5, size)

func _touches_spike(area: Rect2) -> bool:
	for spike in get_tree().get_nodes_in_group("spike_hazards"):
		if spike.damage_rect().intersects(area):
			return true
	return false

func _drop() -> void:
	var inherit_vx := 0.0
	if is_instance_valid(carrier):
		var motion_body := carrier as CharacterBody2D
		if motion_body == null and carrier.has_method("animation_motor"):
			motion_body = carrier.call("animation_motor") as CharacterBody2D
		if motion_body != null:
			inherit_vx = motion_body.velocity.x
		global_position = Bounds.rect(carrier).get_center()
	_release()
	velocity = Vector2(clampf(inherit_vx * drop_inherit_x, -120.0, 120.0), 0.0)
	if global_position.y >= return_y or _touches_spike(_body_rect()):
		reset_mechanism()

func _release() -> void:
	if is_instance_valid(carrier):
		carrier.carried_flashlight = null
		if carrier.is_in_group("player") and carrier.died.is_connected(_drop):
			carrier.died.disconnect(_drop)
		elif carrier.has_method("_apply_light"):
			carrier._apply_light()
	carrier = null
	$Collision.disabled = false
	velocity = Vector2.ZERO
	_clear_support()
	_snap_frames = 0

func reset_mechanism() -> void:
	_release()
	if top_level and is_instance_valid(_spawn_parent):
		var origin: Vector2 = _spawn_parent.call("route_start") if _spawn_parent.has_method("route_start") else _spawn_parent.global_position
		global_position = origin + _spawn_local
		_snap_frames = 2
	else:
		position = _spawn
	velocity = Vector2.ZERO

func _clear_support() -> void:
	_support = null
	_support_last_pos = Vector2.ZERO
	_last_support_vel = Vector2.ZERO

func _refresh_support(prev_support: Node2D, step_support_vel: Vector2) -> void:
	if is_on_floor():
		for i in get_slide_collision_count():
			var c := get_slide_collision(i)
			if c.get_normal().y > -0.7:
				continue
			var collider := c.get_collider()
			if collider is AnimatableBody2D or collider is RigidBody2D:
				_support = collider as Node2D
				_support_last_pos = _support.global_position
				return
		_clear_support()
		return
	if prev_support != null:
		velocity += step_support_vel
	_clear_support()

func visual_light_position() -> Vector2:
	var face := get_node_or_null("Face") as Node2D
	if face != null:
		return face.global_position
	return global_position

func _exit_tree() -> void:
	if is_instance_valid(carrier) and carrier.carried_flashlight == self:
		carrier.carried_flashlight = null
