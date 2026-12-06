extends Area2D

signal activated

func _ready() -> void:
	add_to_group("light_checkpoint")
	if not activation_paths.is_empty():
		# 先更新压力板和感应器，再判断接触旗帜的角色是否满足条件。
		process_physics_priority = 15

const Bounds = preload("res://scripts/actor_bounds.gd")
const ComponentEcho = preload("res://graybox/glue/component_echo.gd")

@export var activation_paths: Array[NodePath] = []
## 多段长关中用于防止低序位存档旗被旧区段残留虚影回拨；默认 0 保持原行为。
@export var progress_rank := 0
var _saved_contacts: Dictionary[int, bool] = {}

func _physics_process(_delta: float) -> void:
	var collision := $CollisionShape2D as CollisionShape2D
	var shape := collision.shape as RectangleShape2D
	var area := collision.global_transform * Rect2(-shape.size / 2, shape.size)
	var contacts: Dictionary[int, bool] = {}
	if not activation_paths.is_empty():
		# 门控旗可能先被碰到、后通电。只靠进入信号会漏掉这次存档。
		for player in get_tree().get_nodes_in_group("player"):
			_check_contact(player, area, contacts)
	for echo in get_tree().get_nodes_in_group("echo"):
		_check_contact(echo, area, contacts)
	_saved_contacts = contacts

func _check_contact(actor: Node2D, area: Rect2, contacts: Dictionary[int, bool]) -> void:
	if not Bounds.available(actor) or not area.intersects(Bounds.rect(actor)):
		return
	var id := actor.get_instance_id()
	# 持续接触只保存一次。先碰到再通电时，仍会继续尝试到成功。
	if _saved_contacts.has(id) or _activate(actor):
		contacts[id] = true

func _on_body_entered(body: Node2D) -> void:
	if not body.is_in_group("player"):
		return
	# 关卡可以关闭远旗轮询，同时保留本体直接碰旗的入口。
	if not activation_paths.is_empty() and is_physics_processing():
		return
	_activate(body)

func _activate(body: Node2D) -> bool:
	for path in activation_paths:
		if not ComponentEcho.switch_on(get_node_or_null(path)):
			return false
	for manager in get_tree().get_nodes_in_group("graybox_trail_adapter"):
		if manager.activate_checkpoint(self, body):
			return true
	return false

func set_lit(active: bool) -> void:
	$Flag.color = Color("#72e5b0") if active else Color("#f5b04d")
	if active:
		activated.emit()
