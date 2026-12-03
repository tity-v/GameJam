extends SceneTree

const DATA = preload("res://graybox/db/light_components.gd")
const BASE = preload("res://graybox/base_level.tscn")
const ITEM = preload("res://graybox/flashlight.tscn")
const SENSOR = preload("res://graybox/light_sensor.tscn")
const LIFT = preload("res://graybox/lift.tscn")
const BRAZIER = preload("res://graybox/brazier.tscn")
const DOOR = preload("res://graybox/door.tscn")
const PORTAL = preload("res://graybox/portal.tscn")
const PLATE = preload("res://graybox/pressure_plate.tscn")
const LEVER = preload("res://graybox/lever.tscn")
const SPIKE = preload("res://graybox/spike_cell.tscn")

var room: Node2D
var p: CharacterBody2D
var fails := 0

func _initialize() -> void:
	run.call_deferred()

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func expect(value: bool, message: String) -> void:
	print("PASS " if value else "FAIL ", message)
	fails += int(not value)

func add(scene: PackedScene, part_name: String, where: Vector2) -> Node2D:
	var node := scene.instantiate() as Node2D
	node.position = where
	node.name = part_name
	room.add_child(node)
	return node

func place_player(x: float, y := 532.0) -> void:
	p.position = Vector2(x, y)
	p.velocity = Vector2.ZERO
	await frames(5)

func run() -> void:
	room = BASE.instantiate()
	root.add_child(room)
	current_scene = room
	p = room.get_node("Player")
	var item := add(ITEM, "Item", Vector2(342, 576))
	var full := add(SENSOR, "Full", Vector2(215, 576))
	var half := add(SENSOR, "Half", full.position)
	half.trigger_at = DATA.Strength.HALF
	var rise := add(LIFT, "Lift", Vector2(800, 464))
	var start := Marker2D.new()
	start.position = Vector2(820, 460)
	room.add_child(start)
	var target := Marker2D.new()
	target.position = Vector2(880, 396)
	room.add_child(target)
	rise.start_point = start
	rise.end_point = target
	rise.reset_mechanism()
	var weak_door := add(DOOR, "WeakDoor", Vector2(1200, 400))
	weak_door.plate_paths.assign([NodePath("../Half")])
	var linked_portal := add(PORTAL, "LightPortal", Vector2(255, 554))
	var arrival := Marker2D.new()
	arrival.position = Vector2(286, 554)
	room.add_child(arrival)
	linked_portal.destination = arrival
	linked_portal.switch_source = half
	var lever := add(LEVER, "Lever", Vector2(605, 574))
	var plate := add(PLATE, "Plate", Vector2(480, 576))
	var brazier := add(BRAZIER, "Brazier", Vector2(1075, 576))
	var fire_sensor := add(SENSOR, "FireSensor", Vector2(1110, 576))
	var spike := add(SPIKE, "Spike", Vector2(670, 561))
	var layers := TileMapLayer.new()
	layers.name = "Torches"
	layers.tile_set = load("res://scenes/levels/dark_building/night_parts.tres")
	layers.set_cell(Vector2i(28, 16),0,Vector2i(2,0))
	room.add_child(layers)
	var torch_sensor := add(SENSOR, "TorchSensor", Vector2(916, 550))

	await frames(5)
	var picker := {}
	for property in full.get_property_list():
		if property.name == &"trigger_at":
			picker = property
			break
	expect(picker.get("hint") == PROPERTY_HINT_ENUM and "半电:1" in picker.get("hint_string", "") and "满电:2" in picker.get("hint_string", ""), "Inspector 提供半电和满电两个档位")
	for sensor in [half, full]:
		expect(sensor.charge == DATA.Strength.NONE and sensor.get_node("Face").visual_glow() == Vector4.ZERO and not sensor.active, "没有光时电池为空且不发光")
	var old_sensor := SENSOR.instantiate()
	old_sensor.set("required_strength", DATA.Strength.HALF)
	expect(old_sensor.trigger_at == DATA.Strength.HALF, "旧场景的半电设置能迁移")
	old_sensor.free()
	await place_player(196)
	expect(half.active and not full.active, "玩家微光只激活半档")
	expect(half.charge == DATA.Strength.HALF and full.charge == DATA.Strength.HALF, "收到微光时两台都显示半电")
	var weak_glow: Vector4 = half.get_node("Face").visual_glow()
	expect(weak_glow.w > 0.0, "半电时有微光")
	full.trigger_at = DATA.Strength.HALF
	await frames(2)
	expect(full.active and full.charge == DATA.Strength.HALF, "关卡实例可从满电切到半电")
	full.trigger_at = DATA.Strength.FULL
	await frames(2)
	expect(not full.active and full.charge == DATA.Strength.HALF, "切回满电时同一束微光只显示半电")
	expect(weak_door.opened, "半档光感应器直接开门")
	await place_player(230)
	expect(p.position.x > 259.0, "光感应器也可启用传送门")
	expect(torch_sensor.active, "固定火把激活满档")
	expect(rise.global_position.is_equal_approx(start.global_position), "未接开关时停在起点")

	rise.trigger_paths.assign([NodePath("../Plate")])
	await place_player(484)
	await frames(75)
	expect(plate.active and rise.global_position.distance_to(target.global_position)<1.0, "压力板驱动升降台走到指定终点")

	await place_player(700)
	await frames(105)
	expect(rise.global_position.distance_to(start.global_position)<1.0,"松开压力板可回到起点")
	rise.trigger_paths.assign([NodePath("../Lever")])
	await place_player(620)
	Input.action_press("move_left")
	await frames(15)
	Input.action_release("move_left")
	await frames(60)
	expect(lever.active and rise.global_position.distance_to(start.global_position)>12.0, "拉杆可以单独驱动升降台")

	rise.trigger_paths.assign([NodePath("../Lever"), NodePath("../Half")])
	await frames(136)
	expect(rise.global_position.distance_to(start.global_position)<1.0, "两路接线须同时开启")
	await place_player(196)
	await frames(55)
	expect(rise.global_position.distance_to(start.global_position)>15.0, "光感应器能与拉杆同时接线")

	await place_player(324)
	expect(item.carrier == p and p.carried_flashlight == item, "拾起的是实体手电")
	expect(item.global_position.distance_to(p.global_position + Vector2(11,22)) < 3.0, "手电跟随玩家")
	await place_player(196)
	expect(full.active and half.active, "携带手电激活满档和半档")
	expect(full.charge == DATA.Strength.FULL and half.charge == DATA.Strength.FULL, "强光充满两台电池")
	expect(full.get_node("Face").visual_glow().w > weak_glow.w, "满电也发出小范围微光")
	await place_player(1040)
	await frames(95)
	expect(brazier.can_power and fire_sensor.active, "火盆由持灯玩家点燃并激活满档")
	await place_player(204)
	await frames(15)
	p.die()
	await frames(6)
	expect(item.carrier == null and p.carried_flashlight == null, "死亡立即掉落实体手电")
	expect(item.position.x < 245.0 and item.position.x > 196.0 and not full.active, "掉落留在死亡位置并停止供能")
	await frames(84)
	await place_player(206)
	expect(item.carrier == p, "掉落的手电可再次拾起")
	await place_player(400)
	p.die()
	await frames(3)
	item.position = Vector2(spike.position.x, spike.position.y + 12.0)
	item.velocity = Vector2.ZERO
	await frames(2)
	expect(absf(item.position.x - 342.0)<0.01, "实体手电碰尖刺立即回原位")
	item.position = Vector2(450, item.return_y + 1.0)
	await frames(2)
	expect(absf(item.position.x - 342.0)<0.01 and item.position.y <= 577.0, "手电落入虚空立即回原位")
	expect(full.charge == DATA.Strength.NONE and full.get_node("Face").visual_glow() == Vector4.ZERO, "光源离开后重新变空并熄灭")
	var manager := room.get_node("EchoManager")
	manager.reset_all()
	await frames(4)
	expect(item.carrier == null and rise.position.is_equal_approx(start.position),"重置恢复道具和升降台")
	print("LIGHT COMPONENTS FAILURES ", fails)
	quit(1 if fails else 0)
