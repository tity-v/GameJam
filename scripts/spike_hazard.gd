@tool
extends "res://scripts/block.gd"

const Bounds = preload("res://scripts/actor_bounds.gd")

@export_range(0.0, 16.0) var damage_inset_left := 0.0
@export_range(0.0, 16.0) var damage_inset_right := 0.0

func _ready() -> void:
	super._ready()
	if not Engine.is_editor_hint():
		add_to_group("spike_hazards")

func _apply() -> void:
	super._apply()
	if not is_inside_tree():
		return
	var patch := get_node_or_null("Patch") as TextureRect
	if patch == null or patch.texture == null:
		return
	# 单层贴地：高度锁定不超过单排贴图高度，避免 block_size.y > 16 时纵向平铺成双层卡地。
	var tex_h := float(patch.texture.get_height())
	var h := minf(block_size.y, tex_h)
	patch.size = Vector2(block_size.x, h)
	patch.position = Vector2(0.0, block_size.y - h)

func damage_rect() -> Rect2:
	var left := 3.0 + damage_inset_left
	var right := 3.0 + damage_inset_right
	return global_transform * Rect2(Vector2(left, 4), Vector2(maxf(1, block_size.x - left - right), maxf(1, block_size.y - 8)))

func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	# 尖刺上半部为伤害区，底座不判伤害。本体与虚影都按当前接触判伤。
	var area := damage_rect()
	for actor in Bounds.actors(get_tree()):
		if Bounds.available(actor) and area.intersects(Bounds.rect(actor)):
			actor.die()
