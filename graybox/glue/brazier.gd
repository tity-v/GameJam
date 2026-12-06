@tool
extends Node2D

enum Phase { IDLE, IGNITE, BURN, DYING }
const Lights = preload("res://graybox/glue/light_sources.gd")
const Switch = preload("res://graybox/glue/component_echo.gd")

@export var ignition_switch: Node
@export var replay_only_ignition := false
@export var ignite_time := 1.2
@export var burn_time := 6.0
@export var dying_time := 1.5
@export var full_radii := Vector2(140, 190)
@export var power_radius := 60.0
@export_range(-1, 1) var force := 0

var radii := Vector2.ZERO
var can_power := false
var lit := false
var phase := Phase.IDLE
var flame := 0.0
var _phase_time := 0.0

func _ready() -> void:
	if not Engine.is_editor_hint():
		add_to_group("mechanism")
		add_to_group("torch_light")
		process_physics_priority = 8

func reset_mechanism() -> void:
	phase = Phase.IDLE
	_phase_time = 0.0
	_set_flame(0.0, false)

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if force != 0:
		_set_flame(1.0 if force > 0 else 0.0, force > 0)
		return
	_phase_time += delta
	match phase:
		Phase.IDLE:
			_set_flame(0.0, false)
			if (ignition_switch == null or Switch.switch_on(ignition_switch)) and _touched_by_flashlight():
				_phase_time = 0.0
				phase = Phase.IGNITE
		Phase.IGNITE:
			var progress := clampf(_phase_time / maxf(ignite_time, delta), 0.0, 1.0)
			_set_flame(progress * progress, true)
			if progress >= 1.0:
				_phase_time = 0.0
				phase = Phase.BURN
		Phase.BURN:
			_set_flame(1.0, true)
			if _phase_time >= burn_time:
				phase = Phase.DYING
				_phase_time = 0.0
		Phase.DYING:
			var value := maxf(0.0, 1.0 - _phase_time / maxf(dying_time, delta))
			_set_flame(value, false)
			if value <= 0.0:
				phase = Phase.IDLE

## 火盆开始衰减时已停止供能，读条以这个时刻为终点。
func burn_time_fraction() -> float:
	if force != 0 or phase != Phase.BURN or burn_time <= 0.0:
		return 0.0
	return clampf(1.0 - _phase_time / burn_time, 0.0, 1.0)

func _set_flame(value: float, burning: bool) -> void:
	flame = value
	radii = full_radii * flame
	lit = burning
	can_power = lit and radii.x >= power_radius

func light_origin() -> Vector2:
	return global_position + Vector2(0.0, -18.0)

func _touched_by_flashlight() -> bool:
	return Lights.dynamic_reaches(get_tree(), light_origin(), Lights.Data.Strength.FULL, self, replay_only_ignition)
