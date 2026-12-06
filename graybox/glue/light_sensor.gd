@tool
extends Node2D

signal activation_changed(active: bool)
const Lights = preload("res://graybox/glue/light_sources.gd")

## 触发档位与电池显示分开。电池显示实际收到的光，开关只比较是否达到门槛。
enum TriggerCharge { 半电 = 1, 满电 = 2 }
@export var trigger_at: TriggerCharge = TriggerCharge.满电
@export var detection_offset := Vector2(0, -11)
## 封窗探头可指定它对准的光源。默认读取当前位置收到的全部光。
@export var directed_source: Node2D
## 封闭窗口只读取与探头之间没有地形阻挡的光源。
@export var occluded_by_terrain := false
@export var zone := Vector2(120, 82)
@export var hint_fire := ""
@export var hint_lit := ""
@export_range(-1, 1) var force := 0

var active := false
var charge: int = Lights.Data.Strength.NONE
var _hinted := false
var _hinted_fire := false

func _ready() -> void:
	if not Engine.is_editor_hint():
		add_to_group("mechanism")
		process_physics_priority = 10

func _set(property: StringName, value: Variant) -> bool:
	if property != &"required_strength":
		return false
	# 旧地图保存的 1/2 对应同一档位。
	trigger_at = TriggerCharge.半电 if int(value) == Lights.Data.Strength.HALF else TriggerCharge.满电
	return true

func _is_light_source(node: Node) -> bool:
	if not is_instance_valid(node):
		return false
	return node.has_method("light_at") or node.has_method("light_strength") or ("can_power" in node)

func _read_charge() -> int:
	if force != 0:
		return Lights.Data.Strength.FULL if force > 0 else Lights.Data.Strength.NONE
	var space := get_world_2d().direct_space_state if occluded_by_terrain else null
	var point := to_global(detection_offset)
	if _is_light_source(directed_source):
		return Lights.charge_from(directed_source, point, space)
	var room := get_tree().current_scene
	if room == null:
		room = get_tree().root
	return Lights.strongest_at(room, point, space)

func is_lit() -> bool:
	return _read_charge() >= trigger_at

func reset_mechanism() -> void:
	_hinted = false
	_hinted_fire = false
	charge = Lights.Data.Strength.NONE
	_set_active(false)

func _physics_process(_dt: float) -> void:
	if Engine.is_editor_hint():
		return
	charge = _read_charge()
	_set_active(charge >= trigger_at)
	if active:
		return
	for actor in Lights.Bounds.actors(get_tree()):
		if not Lights.Bounds.available(actor):
			continue
		if not _hinted_fire and to_local(actor.global_position).length() < 260.0:
			_hinted_fire = true
			_flash(hint_fire)
		if not _hinted and Rect2(global_position + Vector2(-zone.x / 2.0, -zone.y), zone).intersects(Lights.Bounds.rect(actor)):
			_hinted = true
			_flash(hint_lit)

func _set_active(value: bool) -> void:
	if active == value:
		return
	active = value
	activation_changed.emit(active)

func _flash(message: String) -> void:
	if message.is_empty():
		return
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("flash"):
		hud.flash(message)

func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if directed_source != null and not _is_light_source(directed_source):
		warnings.append("directed_source 应指向光源（火盆或窗光束），门或升降台请在其自身的 plate_paths / trigger_paths 中绑定本感应器。")
	return warnings
