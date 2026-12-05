@tool
extends StaticBody2D
## 单向碰撞只从手柄倾斜的一侧提供阻力。拨过中心后立刻让出原来的行进方向。
const CFG = preload("res://graybox/db/mechanisms.tres")
const Motion = preload("res://graybox/glue/actor_motion.gd")
const Bounds = preload("res://scripts/actor_bounds.gd")
const CONTACT_GAP := 3.0
const REST_ANGLE := PI / 4.0
const PRESS_LIFT := PI / 10.0
const RETURN_SECONDS := 0.16
const FLIP_SECONDS := 0.10

@export var initially_right := true
@export var latch_active := false
var active := false
var _press_time := 0.0
var _arm_tween: Tween

func _ready() -> void:
	reset_mechanism()
	if not Engine.is_editor_hint():
		add_to_group("mechanism")
		process_physics_priority = 10
func reset_mechanism() -> void:
	active = not initially_right
	_press_time = 0.0
	if _arm_tween:
		_arm_tween.kill()
	$Arm.rotation = _rest_angle()
	_update_collision()

static func push_collision_angle(is_active: bool) -> float:
	return -PI / 2.0 if is_active else PI / 2.0

func _update_collision() -> void:
	$Collision.set_deferred("rotation", push_collision_angle(active))
	$Collision.set_deferred("disabled", latch_active and active)

func _rest_angle() -> float:
	return -REST_ANGLE if active else REST_ANGLE

func _animate_arm(angle: float, seconds: float) -> void:
	if _arm_tween:
		_arm_tween.kill()
	_arm_tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_arm_tween.tween_property($Arm, "rotation", angle, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

func _physics_process(dt: float) -> void:
	if Engine.is_editor_hint() or (latch_active and active):
		return
	if _is_being_pushed(dt):
		var press_seconds := maxf(CFG.lever_press_seconds, 0.01)
		if _press_time == 0.0:
			# 受力时先向中线抬起一小段，等开关切换后再过中线。
			_animate_arm(_rest_angle() - signf(_rest_angle()) * PRESS_LIFT, press_seconds)
		_press_time += dt
		if _press_time >= press_seconds:
			active = not active
			_press_time = 0.0
			_update_collision()
			_animate_arm(_rest_angle(), FLIP_SECONDS)
			get_node("/root/GameSfx").play("lever")
	elif _press_time > 0.0:
		_press_time = maxf(0.0, _press_time - dt * 2.5)
		if _press_time <= 0.0:
			_animate_arm(_rest_angle(), RETURN_SECONDS)

func _is_being_pushed(dt: float) -> bool:
	var side := -1.0 if active else 1.0
	var collision := $Collision as CollisionShape2D
	var size := (collision.shape as RectangleShape2D).size
	# 碰撞框旋转九十度，长边沿竖直方向。留少量物理接触间隙。
	var half := Vector2(size.y * 0.5, size.x * 0.5)
	var contact := Rect2(collision.position - half, half * 2.0).grow_individual(CONTACT_GAP, 0.0, CONTACT_GAP, 0.0)
	var world_to_lever := global_transform.affine_inverse()
	for actor in Bounds.actors(get_tree()):
		if not Bounds.available(actor):
			continue
		if actor.is_in_group("player") and actor.input_locked:
			continue
		var body := world_to_lever * Bounds.rect(actor)
		if not contact.intersects(body) or body.get_center().x * side <= 0.0:
			continue
		var motion := Vector2(Motion.horizontal(actor, dt), 0.0)
		var local_motion := world_to_lever.basis_xform(motion)
		if local_motion.x * side < 0.0:
			return true
	return false
