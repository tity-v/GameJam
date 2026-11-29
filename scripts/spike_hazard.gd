@tool
extends "res://scripts/block.gd"

const Bounds = preload("res://scripts/actor_bounds.gd")

func _ready() -> void:
	super._ready()
	if not Engine.is_editor_hint():
		add_to_group("spike_hazards")

func damage_rect() -> Rect2:
	return global_transform * Rect2(Vector2(3, 4), Vector2(maxf(1, block_size.x - 6), maxf(1, block_size.y - 8)))

func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	# 尖刺上半部为伤害区，底座不判伤害。本体与虚影都按当前接触判伤。
	var area := damage_rect()
	for actor in Bounds.actors(get_tree()):
		if Bounds.available(actor) and area.intersects(Bounds.rect(actor)):
			actor.die()
