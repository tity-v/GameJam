extends "res://scripts/echo_manager.gd"

const SPAWN_CHECKPOINT_ID := &"spawn_checkpoint_id"

var _checkpoint: Area2D
var _progress_rank := 0
var _room_spawn := Vector2.ZERO
## 记录这条轨迹从哪面旗开始。其他虚影改存档时，本体这条轨迹的起点保持不变。
var _recording_checkpoint_id := 0
var _trail_before_checkpoint: Dictionary = {}

func activate_checkpoint(point: Area2D, actor: Node2D) -> bool:
	var is_player := actor == _player
	var is_echo: bool = actor.is_in_group("echo") and actor.has_method("is_active") and actor.is_active()
	if not (is_player or is_echo) or not _recording or _player.is_dead:
		return false
	if is_echo and actor.get_meta(SPAWN_CHECKPOINT_ID, 0) == point.get_instance_id():
		return false
	if point == _checkpoint:
		return true
	var rank_v: Variant = point.get("progress_rank")
	var rank: int = int(rank_v) if rank_v != null else 0
	if is_instance_valid(_checkpoint) and rank < _progress_rank:
		return false
	if is_instance_valid(_checkpoint):
		_checkpoint.set_lit(false)
	else:
		_room_spawn = _player.respawn_position
	_checkpoint = point
	_progress_rank = rank
	point.set_lit(true)
	get_node("/root/GameSfx").play("checkpoint")
	# 使用接触旗帜时的实际站位，保留这段轨迹与后续机关的空间对齐。
	_player.respawn_position = _checkpoint_spawn(point, actor)
	pin_start = true
	# 虚影到旗帜时，本体可能在别处；不能截断本体当前录像，否则回放会瞬移。
	if is_player:
		# 触旗后立即死亡时，仍可重放本轮已经录下的操作。
		if is_recording() and _trail.size() >= 2:
			_trail_before_checkpoint = {
				"trail": _trail,
				"origin": _origin,
				"velocity": _velocity,
				"motion": _motion,
				"checkpoint_id": _recording_checkpoint_id,
			}
		_recording_checkpoint_id = point.get_instance_id()
		_trail = PackedVector2Array()
	return true

func _on_player_died() -> void:
	if is_recording() and _trail.size() < 2 and not _trail_before_checkpoint.is_empty():
		_trail = _trail_before_checkpoint.trail
		_origin = _trail_before_checkpoint.origin
		_velocity = _trail_before_checkpoint.velocity
		_motion = _trail_before_checkpoint.motion
		_recording_checkpoint_id = _trail_before_checkpoint.checkpoint_id
	super._on_player_died()

func _clear_current_trail() -> void:
	super._clear_current_trail()
	_trail_before_checkpoint.clear()

func toggle_recording_pause() -> void:
	var was_paused := recording_paused
	super.toggle_recording_pause()
	if was_paused and not recording_paused:
		# 恢复录制从当前位置开始，只在仍与旗重叠时把它记为出生旗。
		_recording_checkpoint_id = 0
		if is_instance_valid(_checkpoint) and _checkpoint.overlaps_body(_player):
			_recording_checkpoint_id = _checkpoint.get_instance_id()

func _add_echo(trail: PackedVector2Array) -> bool:
	if not super._add_echo(trail):
		return false
	if _recording_checkpoint_id != 0:
		_echoes.back().set_meta(SPAWN_CHECKPOINT_ID, _recording_checkpoint_id)
	return true

func _on_player_respawned() -> void:
	_recording_checkpoint_id = _checkpoint.get_instance_id() if is_instance_valid(_checkpoint) else 0
	super._on_player_respawned()

func _checkpoint_spawn(point: Area2D, actor: Node2D) -> Vector2:
	var position := actor.global_position
	var collision := _player.get_node_or_null("Collision") as CollisionShape2D
	if collision == null or not collision.shape is RectangleShape2D:
		return position
	var ray := PhysicsRayQueryParameters2D.create(
		point.global_position + Vector2(0, -40),
		point.global_position + Vector2(0, 56), 1)
	var hit := point.get_world_2d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		var height: float = collision.shape.size.y
		position.y = minf(position.y, hit.position.y - height - 1.0)
	return position

func reset_all() -> void:
	if is_instance_valid(_checkpoint):
		_checkpoint.set_lit(false)
		_player.respawn_position = _room_spawn
		_checkpoint = null
	_progress_rank = 0
	_recording_checkpoint_id = 0
	pin_start = false
	super.reset_all()
