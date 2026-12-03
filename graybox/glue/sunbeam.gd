@tool
extends Node2D
## 窗光束：投射斜向光束，接入 light_sources，可被地形、关门、箱子和角色遮挡。

const Bounds = preload("res://scripts/actor_bounds.gd")
const LightData = preload("res://graybox/db/light_components.gd")
const ComponentEcho = preload("res://graybox/glue/component_echo.gd")

@export var target_offset := Vector2(180, 200):
	set(value):
		target_offset = value if value.length_squared() > 16.0 else Vector2(64, 64)
		if is_node_ready():
			_queue_view_redraw()

@export var window_size := Vector2(36, 44):
	set(value):
		window_size = value.max(Vector2(16, 16))
		if is_node_ready():
			_queue_view_redraw()

@export var beam_width := 28.0:
	set(value):
		beam_width = clampf(value, 12.0, 96.0)
		if is_node_ready():
			_queue_view_redraw()

@export_enum("半电:1", "满电:2") var strength_level: int = 2
@export var initially_open := true
@export var plate_paths: Array[NodePath] = []
@export var freeze_echoes := true
@export var powers_light := false

var opened := true
var hit_echo: Node2D = null
var blocked := false
var hit_fraction := 1.0
var hit_kind: StringName = &""
var hit_normal := Vector2.ZERO

func _ready() -> void:
	if not Engine.is_editor_hint():
		add_to_group("mechanism")
		add_to_group("sunbeam")
		# 在虚影(-10)、玩家(0)之后，在火盆(8)、光感应器(10)、门(20)、传送门(25)之前更新。
		process_physics_priority = 6
		opened = initially_open
		hit_echo = null
		sync_for_echoes()
	else:
		opened = initially_open
		_queue_view_redraw()

func reset_mechanism() -> void:
	if Engine.is_editor_hint():
		return
	opened = initially_open
	hit_echo = null
	sync_for_echoes()

func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	sync_for_echoes()

func sync_for_echoes() -> void:
	if Engine.is_editor_hint():
		return
	_update_shutter()
	_evaluate_beam()

func _update_shutter() -> void:
	var has_switch := false
	var satisfied := true
	for path in plate_paths:
		var src := get_node_or_null(path)
		if src == null:
			continue
		has_switch = true
		if not ComponentEcho.switch_on(src):
			satisfied = false
			break
	if has_switch:
		opened = not initially_open if satisfied else initially_open
	else:
		opened = initially_open

## 供 light_sources 查询世界坐标 point 是否在未遮挡的光束内。
func light_at(point: Vector2) -> int:
	if not opened or not powers_light:
		return LightData.Strength.NONE
	var p0: Vector2 = global_position
	var p1: Vector2 = to_global(target_offset)
	var vec: Vector2 = p1 - p0
	var total_len: float = vec.length()
	if total_len < 1.0:
		return LightData.Strength.NONE
	var dir: Vector2 = vec / total_len
	var visible_len: float = total_len * hit_fraction
	var rel: Vector2 = point - p0
	var along: float = rel.dot(dir)
	var end_limit: float = visible_len + (18.0 if not blocked else -1.0)
	if along < -4.0 or along > end_limit:
		return LightData.Strength.NONE
	var perp_dist: float = absf(rel.x * (-dir.y) + rel.y * dir.x)
	var t_along: float = clampf(along / total_len, 0.0, 1.0)
	var half_w: float = lerpf(beam_width * 0.42, beam_width * 0.62, t_along) + 8.0
	if perp_dist <= half_w:
		return strength_level
	return LightData.Strength.NONE

func _evaluate_beam() -> void:
	if not opened:
		blocked = true
		hit_fraction = 0.0
		hit_kind = &"shutter"
		hit_normal = Vector2.ZERO
		hit_echo = null
		_queue_view_redraw()
		return
	var p0: Vector2 = global_position
	var p1: Vector2 = to_global(target_offset)
	var delta_vec: Vector2 = p1 - p0
	var seg_len: float = delta_vec.length()
	if seg_len < 1.0:
		hit_echo = null
		return

	var best_t := 1.0
	var best_kind: StringName = &""
	var best_normal := Vector2.ZERO
	var best_echo: Node2D = null
	var dir: Vector2 = delta_vec / seg_len

	var world_hit := _raycast_world(p0 + dir * 6.0, p1 - dir * 6.0)
	if not world_hit.is_empty():
		var hit_pos: Vector2 = world_hit["position"]
		var t_world: float = clampf((hit_pos - p0).dot(dir) / seg_len, 0.0, 1.0)
		if t_world < best_t:
			best_t = t_world
			best_kind = &"world"
			best_normal = world_hit["normal"]
			best_echo = null

	for node in get_tree().get_nodes_in_group("mechanism"):
		if not is_instance_valid(node) or not (node is Node2D):
			continue
		if not ("opened" in node and "block_size" in node):
			continue
		if bool(node.get("opened")):
			continue
		var door_size: Vector2 = node.get("block_size")
		var door_rect: Rect2 = (node as Node2D).global_transform * Rect2(Vector2.ZERO, door_size)
		var res := _segment_rect_hit(p0, p1, door_rect)
		if res["hit"] and float(res["t"]) < best_t:
			best_t = float(res["t"])
			best_kind = &"door"
			best_normal = res["normal"]
			best_echo = null

	for box in get_tree().get_nodes_in_group("graybox_box"):
		if not is_instance_valid(box) or box.is_queued_for_deletion():
			continue
		var bsize: Vector2 = box.get("box_size")
		var brect: Rect2 = (box as Node2D).global_transform * Rect2(-bsize * 0.5, bsize)
		var res := _segment_rect_hit(p0, p1, brect)
		if res["hit"] and float(res["t"]) < best_t:
			best_t = float(res["t"])
			best_kind = &"box"
			best_normal = res["normal"]
			best_echo = null

	# 重叠时优先判定玩家挡光，避免虚影被锁在玩家身后。
	for actor in Bounds.actors(get_tree()):
		if not is_instance_valid(actor) or not Bounds.available(actor):
			continue
		if actor.get("_fading") == true:
			continue
		var arect: Rect2 = Bounds.rect(actor)
		var res := _segment_rect_hit(p0, p1, arect)
		if not res["hit"]:
			continue
		var t_hit := float(res["t"])
		var is_player := actor.is_in_group("player")
		if t_hit < best_t - 0.0005 or (absf(t_hit - best_t) <= 0.0005 and is_player):
			best_t = t_hit
			best_normal = res["normal"]
			if is_player:
				best_kind = &"player"
				best_echo = null
			else:
				best_kind = &"echo"
				best_echo = actor as Node2D

	hit_fraction = best_t
	hit_kind = best_kind
	hit_normal = best_normal
	hit_echo = best_echo
	blocked = best_t < 0.999
	_queue_view_redraw()

func _raycast_world(from_pos: Vector2, to_pos: Vector2) -> Dictionary:
	var space := get_world_2d().direct_space_state
	if space == null:
		return {}
	var exclude: Array[RID] = []
	for _i in 6:
		var query := PhysicsRayQueryParameters2D.create(from_pos, to_pos, 1, exclude)
		query.collide_with_areas = false
		query.collide_with_bodies = true
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return {}
		var collider: Object = hit.get("collider")
		if collider is TileMapLayer or collider is AnimatableBody2D:
			return hit
		var rid_val: RID = hit.get("rid", RID())
		if rid_val.is_valid():
			exclude.append(rid_val)
		else:
			return {}
	return {}

static func _segment_rect_hit(p0: Vector2, p1: Vector2, rect: Rect2) -> Dictionary:
	var d: Vector2 = p1 - p0
	var tmin := 0.0
	var tmax := 1.0
	var hit_n := Vector2.ZERO

	if absf(d.x) < 0.00001:
		if p0.x < rect.position.x or p0.x > rect.end.x:
			return {"hit": false, "t": 1.0, "normal": Vector2.ZERO}
	else:
		var inv_x := 1.0 / d.x
		var t1 := (rect.position.x - p0.x) * inv_x
		var t2 := (rect.end.x - p0.x) * inv_x
		var nx := -1.0
		if t1 > t2:
			var tmp := t1
			t1 = t2
			t2 = tmp
			nx = 1.0
		if t1 > tmin:
			tmin = t1
			hit_n = Vector2(nx, 0.0)
		tmax = minf(tmax, t2)
		if tmin > tmax:
			return {"hit": false, "t": 1.0, "normal": Vector2.ZERO}

	if absf(d.y) < 0.00001:
		if p0.y < rect.position.y or p0.y > rect.end.y:
			return {"hit": false, "t": 1.0, "normal": Vector2.ZERO}
	else:
		var inv_y := 1.0 / d.y
		var t1 := (rect.position.y - p0.y) * inv_y
		var t2 := (rect.end.y - p0.y) * inv_y
		var ny := -1.0
		if t1 > t2:
			var tmp := t1
			t1 = t2
			t2 = tmp
			ny = 1.0
		if t1 > tmin:
			tmin = t1
			hit_n = Vector2(0.0, ny)
		tmax = minf(tmax, t2)
		if tmin > tmax:
			return {"hit": false, "t": 1.0, "normal": Vector2.ZERO}

	if tmin < 0.0 or tmin > 1.0:
		return {"hit": false, "t": 1.0, "normal": Vector2.ZERO}
	if hit_n == Vector2.ZERO and d.length_squared() > 0.001:
		hit_n = -d.normalized()
	return {"hit": true, "t": tmin, "normal": hit_n}

func _queue_view_redraw() -> void:
	var face := get_node_or_null("Face") as CanvasItem
	if face != null:
		face.queue_redraw()
