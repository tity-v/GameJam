extends RefCounted
## 将场景里的动态光源、人物微光和固定火把交给同一个覆盖判定。
const Data = preload("res://graybox/db/light_components.gd")
const Bounds = preload("res://scripts/actor_bounds.gd")
const Reach = preload("res://scripts/light_reach.gd")

static func strength(light: Node) -> int:
	if light.has_method("light_strength"):
		return light.light_strength()
	return Data.Strength.FULL if light.get("can_power") == true else Data.Strength.NONE

static func dynamic_reaches(tree: SceneTree, point: Vector2, minimum: int, except: Node = null, replay_only := false) -> bool:
	return strongest_dynamic_at(tree, point, except, replay_only) >= minimum

static func strongest_dynamic_at(tree: SceneTree, point: Vector2, except: Node = null, replay_only := false,
		space: PhysicsDirectSpaceState2D = null) -> int:
	var strongest: int = Data.Strength.NONE
	for light in tree.get_nodes_in_group("torch_light"):
		var parent: Node = light.get_parent()
		var holder: Variant = light.get("carrier")
		var from_echo: bool = (is_instance_valid(parent) and parent.is_in_group("echo")) or (is_instance_valid(holder) and holder is Node and (holder as Node).is_in_group("echo"))
		if light == except or (replay_only and not from_echo):
			continue
		var level := charge_from(light, point, space)
		if level == Data.Strength.FULL:
			return level
		strongest = maxi(strongest, level)
	for light in tree.get_nodes_in_group("sunbeam"):
		if light == except or replay_only:
			continue
		var level := charge_from(light, point, space)
		if level == Data.Strength.FULL:
			return level
		strongest = maxi(strongest, level)
	return strongest

static func charge_from(light: Node2D, point: Vector2, space: PhysicsDirectSpaceState2D = null) -> int:
	if light.has_method("light_at"):
		return int(light.call("light_at", point))
	var level := strength(light)
	if level == Data.Strength.NONE:
		return level
	var radii: Variant = light.get("radii")
	var source: Vector2 = light.light_origin() if light.has_method("light_origin") else light.global_position
	if radii is Vector2 and _reaches(source, radii, point, space):
		return level
	return Data.Strength.NONE

static func strongest_at(room: Node, point: Vector2, space: PhysicsDirectSpaceState2D = null) -> int:
	var tree := room.get_tree()
	var strongest := strongest_dynamic_at(tree, point, null, false, space)
	if strongest == Data.Strength.FULL:
		return strongest
	var blackout := room.get_node_or_null("Blackout")
	var torch_radii: Vector2 = blackout.torch_radii if blackout else Data.TORCH_RADII
	for layer in torch_layers(room):
		for cell in torch_cells(layer):
			if _reaches(layer.to_global(layer.map_to_local(cell)), torch_radii, point, space):
				return Data.Strength.FULL
	if strongest == Data.Strength.HALF:
		return strongest
	var weak: Vector2 = blackout.personal_radii if blackout else Data.PERSONAL_RADII
	for player in tree.get_nodes_in_group("player"):
		if Bounds.available(player) and _reaches(Bounds.rect(player).get_center(), weak, point, space):
			return Data.Strength.HALF
	for flag in tree.get_nodes_in_group("light_checkpoint"):
		if _reaches(flag.global_position, weak, point, space):
			return Data.Strength.HALF
	return Data.Strength.NONE

static func _reaches(source: Vector2, radii: Vector2, point: Vector2, space: PhysicsDirectSpaceState2D) -> bool:
	if not Reach.covers(source, radii, point):
		return false
	if space == null or source.is_equal_approx(point):
		return true
	var ray := PhysicsRayQueryParameters2D.create(point, source, 1)
	return space.intersect_ray(ray).is_empty()

static func torch_layers(room: Node) -> Array[TileMapLayer]:
	var layers: Array[TileMapLayer] = []
	for name in ["World", "Decor", "Torches"]:
		var layer := room.get_node_or_null(name) as TileMapLayer
		if layer != null:
			layers.append(layer)
	return layers

static func torch_cells(layer: TileMapLayer) -> Array[Vector2i]:
	if not layer.enabled or layer.tile_set == null:
		return []
	var source := 0 if layer.name == &"Torches" and layer.tile_set.has_source(0) \
		and not layer.tile_set.has_source(90) else 90
	return layer.get_used_cells_by_id(source, Vector2i(2, 0))
