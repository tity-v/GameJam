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

## 录像仍会重现持灯光圈。有些关卡让实体灯留在原处供本体重拾。
@export var accepts_echo := true
## 高层掉灯可经回收口回到指定站台。默认在死亡位置掉落。
@export var high_drop_return: Marker2D
@export var high_drop_ceiling := 0.0

var carrier: Node2D
var _spawn := Vector2.ZERO
var radii: Vector2:
	get: return carried_radii if is_instance_valid(carrier) and Bounds.available(carrier) and carrier.get("_fading") != true else glow_radii

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	add_to_group("mechanism")
	add_to_group("torch_light")
	_spawn = position
	process_physics_priority = 5

func light_strength() -> int:
	return Lights.Data.Strength.FULL if is_instance_valid(carrier) and Bounds.available(carrier) else Lights.Data.Strength.NONE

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
	$Collision.set_deferred("disabled", true)
	global_position = Bounds.rect(carrier).get_center()
	return true

func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if carrier != null and not is_instance_valid(carrier):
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
	velocity.y = minf(velocity.y + gravity * delta, max_fall_speed)
	move_and_slide()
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
	if is_instance_valid(carrier):
		global_position = Bounds.rect(carrier).get_center()
	_release()
	velocity = Vector2.ZERO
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

func reset_mechanism() -> void:
	_release()
	position = _spawn
	velocity = Vector2.ZERO

func visual_light_position() -> Vector2:
	var face := get_node_or_null("Face") as Node2D
	if face != null:
		return face.global_position
	return global_position

func _exit_tree() -> void:
	if is_instance_valid(carrier) and carrier.carried_flashlight == self:
		carrier.carried_flashlight = null
