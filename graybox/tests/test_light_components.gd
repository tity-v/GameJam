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

	# 虚影拾取实体手电筒、供能、视图翻转、玩家接手、同帧掉落与死亡/复位/清理掉落
	var echo_scene := preload("res://scenes/echo/echo.tscn")
	var manager := room.get_node("EchoManager")
	manager.reset_all()
	item.reset_mechanism()
	brazier.reset_mechanism()
	await place_player(90)
	await frames(2)

	var same_frame_echo := echo_scene.instantiate() as Node2D
	manager.add_child(same_frame_echo)
	same_frame_echo.setup_actions(PackedVector2Array([Vector2.ZERO, Vector2.ZERO]), Vector2(331, 532), Vector2.ZERO, p, p.capture_motion(), false, false)
	same_frame_echo.reset()
	var sf_picked: bool = item.try_pick_up(same_frame_echo)
	item._drop()
	var item_col := item.get_node("Collision") as CollisionShape2D
	expect(sf_picked and item.carrier == null and not item_col.disabled, "同帧拾取后立即掉落不锁死碰撞")
	same_frame_echo.queue_free()
	await frames(4)
	expect(item.carrier == null and not item_col.disabled and item.position.y <= 577.0, "同帧掉落后手电留在地面不穿地")

	item.reset_mechanism()
	brazier.reset_mechanism()
	await frames(2)
	var echo_frames := PackedVector2Array()
	for _i in 35:
		echo_frames.append(Vector2.RIGHT)
	for _i in 20:
		echo_frames.append(Vector2.LEFT)
	var carrier_echo := echo_scene.instantiate() as Node2D
	manager.add_child(carrier_echo)
	carrier_echo.setup_actions(echo_frames, Vector2(280, 532), Vector2.ZERO, p, p.capture_motion(), false, false)
	carrier_echo.reset()
	manager._echoes.append(carrier_echo)
	var echo_picked := false
	var echo_flipped_left := false
	for _i in 65:
		await frames(1)
		await process_frame
		if item.carrier == carrier_echo and carrier_echo.carried_flashlight == item:
			echo_picked = true
		if carrier_echo.frame_index >= 40 and item.get_node("Face")._vis_side < 0.0:
			echo_flipped_left = true
		if carrier_echo.get("_fading") == true:
			break
	expect(echo_picked, "虚影经过地面手电筒能自动拾取")
	expect(echo_flipped_left, "虚影携灯向左移动时手电筒视图朝左翻转")

	# 虚影录像播完进入 _fading 时自动掉落且不再供能
	for _i in 60:
		if carrier_echo.get("_fading") == true:
			break
		await frames(1)
	await frames(2)
	expect(carrier_echo.get("_fading") == true and item.carrier == null and carrier_echo.carried_flashlight == null and item.light_strength() == DATA.Strength.NONE, "虚影死亡淡出时手电掉落且不再供能")

	# 虚影携灯可激活满档感应器并点燃火盆，且玩家靠近可直接接手
	item.reset_mechanism()
	brazier.reset_mechanism()
	var light_frames := PackedVector2Array()
	for _i in 105:
		light_frames.append(Vector2.ZERO)
	carrier_echo.setup_actions(light_frames, Vector2(331, 532), Vector2.ZERO, p, p.capture_motion(), false, false)
	carrier_echo.reset()
	await frames(4)
	expect(item.carrier == carrier_echo and item.light_strength() == DATA.Strength.FULL, "虚影持有实体手电提供满档光强")
	full.position = carrier_echo.global_position + Vector2(20, 22)
	brazier.position = carrier_echo.global_position + Vector2(20, 22)
	await frames(4)
	expect(full.active, "虚影持实体手电可激活满档光感应器")
	await frames(80)
	expect(brazier.can_power, "虚影持实体手电可点燃火盆")

	await place_player(carrier_echo.global_position.x)
	expect(item.carrier == p and carrier_echo.carried_flashlight == null, "玩家靠近携灯虚影可直接接手手电")
	manager.reset_all()
	item.reset_mechanism()
	await place_player(90)
	await frames(2)

	# 虚影 reset() 与 _dispose_echo() 会正确释放手电
	carrier_echo = echo_scene.instantiate() as Node2D
	manager.add_child(carrier_echo)
	manager._echoes.append(carrier_echo)
	carrier_echo.setup_actions(PackedVector2Array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO]), Vector2(331, 532), Vector2.ZERO, p, p.capture_motion(), false, false)
	carrier_echo.reset()
	await frames(2)
	expect(item.carrier == carrier_echo, "复位前虚影再次持有手电")
	carrier_echo.reset()
	expect(item.carrier == null and carrier_echo.carried_flashlight == null, "虚影 reset() 时掉落手中手电")
	await frames(2)
	expect(item.carrier == carrier_echo, "复位后若仍在手电位置可再次拾取")
	manager._dispose_echo(carrier_echo)
	expect(item.carrier == null, "_dispose_echo() 清理虚影时手电立即掉落")
	manager._echoes.erase(carrier_echo)

	# 火盆微陷地面 2px 且开启地形遮挡时，火焰原点仍在地面上方可正常点亮感应器
	var recessed_brazier := add(BRAZIER, "RecessedBrazier", Vector2(760, 578))
	recessed_brazier.force = 1
	var occluded_sensor := add(SENSOR, "OccludedSensor", Vector2(700, 576))
	occluded_sensor.occluded_by_terrain = true
	occluded_sensor.directed_source = recessed_brazier
	await frames(4)
	expect(occluded_sensor.active and occluded_sensor.charge == DATA.Strength.FULL, "微陷地面火盆仍可穿过火焰中心点亮地形遮挡感应器")
	recessed_brazier.force = 0

	# directed_source 误设为非光源（如门）时，不锁死感应器并产出编辑器警告
	occluded_sensor.occluded_by_terrain = false
	occluded_sensor.directed_source = weak_door
	item.reset_mechanism()
	await place_player(324)
	p.global_position = occluded_sensor.global_position - Vector2(11, 22)
	await frames(4)
	expect(occluded_sensor.active and not occluded_sensor._get_configuration_warnings().is_empty(), "误绑定非光源到 directed_source 时不锁死且发出编辑器警告")

	# 独立手电筒落到移动平台上可同步往返，子节点手电筒掉落普通地面不受远处平台拖拽
	var plat := add(preload("res://graybox/platform.tscn"), "MovePlat", Vector2(460, 520))
	plat.end_offset = Vector2(120, 0)
	plat.speed_override = 100.0
	var ride_item := add(ITEM, "RideItem", Vector2(460, 504))
	await frames(15)
	var base_dx: float = ride_item.global_position.x - plat.global_position.x
	var max_ride_drift := 0.0
	for _i in 90:
		await frames(1)
		max_ride_drift = maxf(max_ride_drift, absf((ride_item.global_position.x - plat.global_position.x) - base_dx))
	expect(ride_item.is_on_floor() and max_ride_drift <= 4.0, "独立手电筒跟随水平移动平台同步移动不滑落")

	item.reset_mechanism()
	var child_item := ITEM.instantiate()
	child_item.name = "ChildItem"
	child_item.position = Vector2(0, -8)
	plat.add_child(child_item)
	await frames(8)
	p.global_position = child_item.global_position - Vector2(11, 22)
	p.velocity = Vector2.ZERO
	await frames(4)
	expect(child_item.carrier == p, "移动平台子节点手电筒可被正常拾取")
	await place_player(180)
	p.die()
	await frames(10)
	var dropped_ground_x: float = child_item.global_position.x
	await frames(40)
	expect(child_item.carrier == null and absf(child_item.global_position.x - dropped_ground_x) < 0.01, "平台子节点手电筒掉落地面后不受远处平台拖拽")
	manager.reset_all()
	await place_player(90)

	item.reset_mechanism()
	manager.reset_all()
	await frames(4)
	expect(item.carrier == null and rise.position.is_equal_approx(start.position),"重置恢复道具和升降台")
	await verify_lift_with_echo(rise)
	await verify_final_room_light_components()
	print("LIGHT COMPONENTS FAILURES ", fails)
	quit(1 if fails else 0)

func verify_lift_with_echo(lift: Node2D) -> void:
	lift.trigger_paths.assign([NodePath("../Plate")])
	lift.departure_delay = 1.4
	await place_player(484)
	await frames(24)
	expect(lift.powered and is_zero_approx(lift.distance), "升降台空载时按原延迟等待")

	lift.set_physics_process(false)
	var echo := preload("res://scenes/echo/echo.tscn").instantiate() as Node2D
	room.add_child(echo)
	var platform := lift.get_node("Collision") as CollisionShape2D
	var platform_top := platform.global_position - Vector2(0.0, platform.shape.size.y / 2.0)
	var origin := platform_top - Vector2(echo.body_size.x / 2.0, echo.body_size.y)
	echo.setup_actions(PackedVector2Array([Vector2.ZERO]), origin, Vector2.ZERO, p)
	echo.reset()

	var ceiling := StaticBody2D.new()
	var ceiling_shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(64.0, 12.0)
	ceiling_shape.shape = rect
	ceiling.add_child(ceiling_shape)
	room.add_child(ceiling)
	ceiling.global_position = echo.body_rect().get_center() - Vector2(0.0, echo.body_size.y / 2.0 + 9.0)
	await frames(3)
	var limit: float = lift._rider_motion_limit(Vector2(0.0, -20.0))
	expect(limit > 0.0 and limit < 1.0, "升降台上方有低顶时限制虚影的上升量")
	lift.set_physics_process(true)
	await frames(4)
	expect(lift.distance > 0.0, "虚影站上通电升降台时缩短发车等待")
	echo.queue_free()
	ceiling.queue_free()

func verify_final_room_light_components() -> void:
	root.get_node("Dialogue").set_process(false)
	var result := change_scene_to_file("res://scenes/levels/chapter_04_room_05.tscn")
	expect(result == OK, "加载第四章第五关")
	if result != OK:
		return
	await scene_changed
	var player := current_scene.get_node("Player") as CharacterBody2D
	var manager := current_scene.get_node("EchoManager")
	var lamp := current_scene.find_child("CaveLamp")
	await frames(15)

	var echo := preload("res://scenes/echo/echo.tscn").instantiate() as Node2D
	var replay := PackedVector2Array()
	replay.resize(30)
	manager.add_child(echo)
	# 让虚影在移动平台上的手电旁开始重放，由道具自身判定拾取。
	var origin: Vector2 = lamp.global_position - Vector2(11, 43)
	echo.setup_actions(replay, origin, Vector2.ZERO, player, player.capture_motion(), false, false)
	echo.reset()
	manager._echoes.append(echo)
	await frames(5)
	expect(lamp.carrier == echo and echo.carried_flashlight == lamp, "第四章第五关虚影能拾取平台上的手电")

	player.set_physics_process(false)
	player.global_position = echo.global_position
	await frames(3)
	expect(lamp.carrier == player and echo.carried_flashlight == null, "第四章第五关主角能从虚影接过手电")

	player.global_position = Vector2(400, 532)
	player.velocity = Vector2.ZERO
	player.die()
	var drop: Vector2 = lamp.global_position
	player.respawn()
	await frames(6)
	expect(lamp.carrier == null and absf(lamp.global_position.x - drop.x) < 1.0, "第四章第五关主角复活后手电仍留在死亡处")
	await verify_final_wall_beam(player, manager)

func verify_final_wall_beam(player: CharacterBody2D, manager: Node) -> void:
	manager.reset_all()
	await frames(7)
	var parts := current_scene.get_node("Mechanisms")
	var beam := parts.get_node("SB_C")
	var sensor := parts.get_node("S_Seal")
	var box := parts.get_node("FinalBox")
	var box_start: Vector2 = box.global_position
	expect(beam.hit_kind == &"box" and not sensor.active, "石箱在窗下时遮住终段光束")
	box.teleport_to(box_start + Vector2(52, 0))
	await frames(9)
	expect(not beam.blocked and sensor.active, "移开石箱后窗光穿过虚影墙照亮下方感应器")

	var echo := preload("res://scenes/echo/echo.tscn").instantiate() as Node2D
	var replay := PackedVector2Array()
	for i in 85:
		replay.append(Vector2.RIGHT)
	manager.add_child(echo)
	echo.setup_actions(replay, Vector2(4217, -145), Vector2.ZERO, player, player.capture_motion(), false, false)
	echo.reset()
	manager._echoes.append(echo)
	for i in 34:
		await frames(1)
		if echo.is_stasis():
			break
	expect(beam.hit_echo == echo and echo.is_stasis(), "虚影从侧面进入虚影墙下的窗光时被冻结")
	var frozen_at: int = echo.frame_index
	await frames(8)
	expect(echo.frame_index == frozen_at, "窗光持续照射时虚影暂停重放")
	box.teleport_to(box_start)
	await frames(8)
	expect(beam.hit_kind == &"box" and not echo.is_stasis() and echo.frame_index > frozen_at, "石箱重新遮光后虚影继续重放")
