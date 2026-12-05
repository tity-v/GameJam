extends RefCounted
const Bounds = preload("res://scripts/actor_bounds.gd")
static func transfer(portal: Node2D, usable: bool, target: Vector2, destination: Node2D, occupied: Dictionary, one_shot: bool) -> bool:
	var area := portal.global_transform * Rect2(Vector2(-16,-32),Vector2(32,64))
	var moved := false
	var actors := Bounds.actors(portal.get_tree())
	actors.append_array(portal.get_tree().get_nodes_in_group("graybox_box"))
	for actor in actors:
		var id := actor.get_instance_id()
		var body: Rect2 = actor.global_transform * Rect2(-actor.box_size / 2, actor.box_size) if actor.is_in_group("graybox_box") else Bounds.rect(actor)
		if not actor.is_in_group("graybox_box") and not Bounds.available(actor) or not area.intersects(body):
			occupied.erase(id)
			continue
		if not usable or occupied.has(id): continue
		var safe_target := _resolve_arrival_pos(portal, actor, target, body.size)
		var displacement := safe_target - body.get_center()
		if actor.has_method("teleport_to"):
			actor.teleport_to(actor.global_position + displacement)
		else:
			actor.global_position += displacement
		occupied[id] = true
		if is_instance_valid(destination) and destination.has_method("mark_arrival"):
			destination.mark_arrival(id)
			for ghost in destination.get_meta(&"graybox_portal_echoes", []):
				if is_instance_valid(ghost): ghost.mark_arrival(id)
		moved = true
		if one_shot: break
	return moved

## 确保按来者尺寸落点不嵌进实心砖地面：0 偏移无碰撞时保持原位，否则向上抬升至净空。
static func _resolve_arrival_pos(portal: Node2D, actor: Node2D, target_pos: Vector2, body_size: Vector2) -> Vector2:
	var world := portal.get_world_2d()
	if world == null:
		return target_pos
	var space := world.direct_space_state
	var probe := RectangleShape2D.new()
	probe.size = Vector2(maxf(2.0, body_size.x - 0.5), maxf(2.0, body_size.y - 0.5))
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = probe
	query.collision_mask = 1
	query.margin = 0.0
	if actor is CollisionObject2D:
		query.exclude = [(actor as CollisionObject2D).get_rid()]
	for lift in range(0, 25):
		var candidate := target_pos + Vector2(0.0, -float(lift))
		query.transform = Transform2D(0.0, candidate)
		if space.intersect_shape(query, 1).is_empty():
			return candidate
	return target_pos
