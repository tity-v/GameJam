@tool
extends RigidBody2D
const Motion = preload("res://graybox/glue/actor_motion.gd")
const Bounds = preload("res://scripts/actor_bounds.gd")
const CFG = preload("res://graybox/db/mechanisms.tres")
@export var box_size := Vector2(40,40):
	set(value):
		box_size = value.max(Vector2.ONE)
		if is_node_ready(): resize()
var initial := Transform2D.IDENTITY
var resetting := false
var has_pending_teleport := false
var pending_teleport := Vector2.ZERO
var falling_speed := 0.0
var push_action := 0.0
var last_push_sound_ms := -1000
var _spike_time := 0.0
func resize() -> void:
	$Collision.shape.size = box_size
	var half := box_size / 2
	$Face.polygon = PackedVector2Array([-half, Vector2(half.x,-half.y), half, Vector2(-half.x,half.y)])
	mass = box_size.x * box_size.y * CFG.box_density
func _ready() -> void:
	set_collision_mask_value(preload("res://scripts/replay_rules.gd").WALL_LAYER, true)
	resize()
	initial = global_transform
	if not Engine.is_editor_hint(): add_to_group("mechanism")
func reset_mechanism() -> void:
	sleeping = false
	has_pending_teleport = false
	_spike_time = 0.0
	resetting = true
func teleport_to(target_pos: Vector2) -> void:
	sleeping = false
	has_pending_teleport = true
	pending_teleport = target_pos
	_spike_time = 0.0
	var xform := global_transform
	xform.origin = target_pos
	PhysicsServer2D.body_set_state(get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, xform)
	PhysicsServer2D.body_set_state(get_rid(), PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, Vector2.ZERO)
func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	if Engine.is_editor_hint(): return
	if resetting:
		state.transform = initial
		state.linear_velocity = Vector2.ZERO
		state.angular_velocity = 0
		push_action = 0
		_spike_time = 0.0
		resetting = false
		return
	if has_pending_teleport:
		var xform := state.transform
		xform.origin = pending_teleport
		state.transform = xform
		state.linear_velocity = Vector2.ZERO
		state.angular_velocity = 0
		push_action = 0
		_spike_time = 0.0
		has_pending_teleport = false
		return
	var body := Rect2(state.transform.origin - box_size / 2, box_size)
	var in_spikes := false
	for spike in get_tree().get_nodes_in_group("spike_hazards"):
		if is_instance_valid(spike) and spike.has_method("damage_rect") and body.intersects(spike.call("damage_rect")):
			in_spikes = true
			break
	if in_spikes and not _on_moving_support(state) and state.linear_velocity.length() < 25.0:
		_spike_time += state.step
		if _spike_time >= 0.5:
			reset_mechanism()
			return
	else:
		_spike_time = 0.0
	var push_dir := 0.0
	# 主角与虚影共用侧面间隙、输入方向和目标速度判定。
	for actor in Bounds.actors(get_tree()):
		if not Bounds.available(actor): continue
		var other := Bounds.rect(actor)
		if other.end.y <= body.position.y or other.position.y >= body.end.y: continue
		var axis := signf(Motion.horizontal(actor, state.step))
		var dir := signf(body.get_center().x - other.get_center().x)
		var gap := body.position.x - other.end.x if dir > 0 else other.position.x - body.end.x
		if axis * dir > 0 and gap >= -box_size.x * 0.5 and gap <= CFG.push_gap:
			push_dir = dir
			break
	if push_dir != 0 and push_action != push_dir and Time.get_ticks_msec() - last_push_sound_ms >= 450:
		get_node("/root/GameSfx").play("crate_push")
		last_push_sound_ms = Time.get_ticks_msec()
	for i in state.get_contact_count():
		if falling_speed > 65 and absf(state.get_contact_local_normal(i).y)>0.5:
			get_node("/root/GameSfx").play("crate_land_%d" % randi_range(1,2))
			break
	falling_speed = state.linear_velocity.y
	push_action = push_dir
	apply_push(state, push_action)
	if push_action != 0:
		_step_over_seam(state, push_action)

func apply_push(state: PhysicsDirectBodyState2D, axis: float) -> void:
	if axis != 0:
		state.linear_velocity.x = axis * CFG.push_speed
	elif not _on_moving_support(state):
		state.linear_velocity.x = move_toward(state.linear_velocity.x, 0.0, CFG.push_damp * state.step)

## 箱子被水平推动经过平齐的地板/升降台接缝时，因刚体接触容差略沉 ~0.3px 容易顶在台阶边缘。
## 若前方 3px 以内的台阶上方空间完全畅通，则平滑抬起越过接缝（真墙体会被上方检测挡住）。
func _step_over_seam(state: PhysicsDirectBodyState2D, axis: float) -> void:
	var grounded := false
	var blocked_front := false
	for i in state.get_contact_count():
		var normal := state.get_contact_local_normal(i)
		if absf(normal.y) > 0.5:
			grounded = true
		elif normal.x * axis < -0.5:
			blocked_front = true
	if not grounded or not blocked_front:
		return
	var col := get_node_or_null("Collision") as CollisionShape2D
	if col == null or col.shape == null:
		return
	var space := get_world_2d().direct_space_state
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = col.shape
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	query.margin = 0.0
	for step_y in [1.0, 2.0, 3.0, 4.0, 5.0]:
		var lifted := state.transform
		lifted.origin += Vector2(axis * 2.0, -step_y)
		query.transform = lifted
		if space.intersect_shape(query, 1).is_empty():
			var next := state.transform
			next.origin.y -= step_y
			state.transform = next
			state.linear_velocity.x = axis * CFG.push_speed
			state.linear_velocity.y = minf(state.linear_velocity.y, 0.0)
			return

## 箱子是否站在移动平台（AnimatableBody2D）上。
func _on_moving_support(state: PhysicsDirectBodyState2D) -> bool:
	for i in state.get_contact_count():
		# 竖直方向的接触（支撑/压顶）才可能是平台；法线方向随引擎约定，取绝对值。
		if absf(state.get_contact_local_normal(i).y) > 0.5:
			var obj := state.get_contact_collider_object(i)
			if obj is AnimatableBody2D:
				return true
	return false
