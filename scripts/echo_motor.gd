extends "res://scripts/player.gd"
## 仅由录像逐物理帧驱动，使用和玩家相同的运动与承载逻辑。
func _ready() -> void:
	set_physics_process(false)
	platform_on_leave = CharacterBody2D.PLATFORM_ON_LEAVE_DO_NOTHING

func rewind_motion(start_velocity: Vector2, motion: PackedFloat32Array) -> void:
	if is_instance_valid(_drop_support):
		remove_collision_exception_with(_drop_support)
		_drop_support = null
	_forced_on_floor = (1 if motion[12] > 0.5 else 0) if motion.size() > 12 else 0
	fall_apex = INF
	_ladder_dropping = motion.size() > 11 and bool(motion[11])
	_ladder_regrab_cooldown = motion[10] if motion.size() > 10 else 0.0
	climbing = motion.size() > 9 and bool(motion[9])
	velocity = start_velocity
	_coyote = 0.0
	_buffer = 0.0
	_ramp_on = false
	_set_support(null)
	if not motion.is_empty():
		_coyote = motion[0]
		_buffer = motion[1]
		_ramp_from = motion[2]
		_ramp_to = motion[3]
		_ramp_rate = motion[4]
		_ramp_power = motion[5]
		_ramp_dur = motion[6]
		_ramp_time = motion[7]
		_ramp_on = bool(motion[8])
