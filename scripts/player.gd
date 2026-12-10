extends CharacterBody2D
## 主角移动 + 死亡/重生。
## 坐标约定：本节点的 position 就是角色包围盒左上角（与原游戏 actor.pos 一致），
## 所以关卡里直接填出生点 (90, 522)，和原始数据对得上。
##
## 数值沿用原游戏 scripts/platformer/actor.gd；水平加减速改成了 6 帧起步 / 3 帧刹停的凹形曲线（见 L14–L27）。
## 死亡流程照抄原版：按住不动 → 1.3s 内淡出并画叉 → 回到重生点。

## 死亡瞬间发一次（echo_manager 靠它收尾本次录制）
signal movement_input(axis: float, jump_pressed: bool, jump_released: bool)
signal died

## 手电筒组件负责持有关系，角色只暴露当前携带的物品。
var carried_flashlight: Node2D
## 复活那一刻发一次（echo_manager 靠它把所有虚影倒回第 0 帧）
signal respawned

@export_group("水平移动")
## 满速 273px/s（原 210 × 1.3），横穿 1280 宽的屏幕约 4.7 秒。
@export var max_speed: float = 273.0
## 起步：0 → 满速 6 帧（60fps = 0.1s）。这里填这段的平均加速度，
## 实际速度是凹形：慢起、后段越走越快，见 curve_power。
@export var accel: float = 2730.0
## 空中起步 7 帧（0.116s），比地面软，但空中修正够快；比上一版快 15%。
@export var air_accel: float = 2355.0
## 刹停：满速 → 0 3 帧（0.05s），比加速陡一倍，松手马上收住。
@export var friction: float = 5460.0
## 空中松手后的阻力：比地面小得多，跳起来会顺着惯性飞一段，不再"空中急刹"。
## 400 约 0.68s / 93px 滑停；想要更飘调到 250，想要更黏调到 800。
@export var air_friction: float = 400.0
## 空中反向的急停速度：满速 273 归零约 2 帧，之后才按反方向重新加速。
@export var air_turn_stop: float = 8200.0
## 凹弧强度：1 = 直线，2 = 参考图那种慢起后快的凹形，越大起步越"憋"。
## 按速度大小计算曲线，左右方向互为镜像。
@export_range(1.0, 3.0, 0.1) var curve_power: float = 2.0
## 空中单独用平曲线：1 = 直线，按下方向第一帧就有 34px/s，不会"按了没反应"。
## 地面仍然是上面的凹形，两边互不影响。
@export_range(1.0, 3.0, 0.1) var air_curve_power: float = 1.0

@export_group("跳跃")
## 起跳与重力一起提高，让上升更快；60Hz 下到顶约 0.33s，高度仍约 115px。
@export var gravity: float = 2210.0
@export var jump_velocity: float = -732.0
## 下落时的重力倍率：上升用 100%，下落用 110%，落地更干脆，顶点也会偏前。
@export var fall_gravity_mult: float = 1.1
## 新增：上升途中松开跳跃键，上升速度乘以该系数。
## 恢复同步前的松键截断系数。
@export var jump_cut: float = 0.65
## 离开平台边缘后仍可起跳的宽限。
@export var coyote_time: float = 0.1
## 原 BUFFER。落地前一瞬间预按跳跃也算数，0.12s。
@export var jump_buffer: float = 0.12
## 原下落终速。
@export var max_fall_speed: float = 850.0

@export_group("死亡与重生")
## 原 world.death_duration。遇刺/摔落死亡动画时长，结束后在重生点复活。
@export var death_duration: float = 0.60
## 按 E 主动留影的快速重生时长，避免打断解谜心流。
@export var voluntary_echo_duration: float = 0.25
## 原版死亡时的最低不透明度（maxf(0.18, 1 - t/duration)）。
@export var death_min_alpha: float = 0.18
## 掉落超过这个 y 判定为摔死（原版同样在 y > 750 时 die）。
@export var kill_y: float = 750.0
## 死亡叉号颜色（已烘进 assets/actors/player_death_cross.png，换图即换色）
@export_group("外观")
## 贴图的设计尺寸。Sprite 与 DeathMark 会按「碰撞体尺寸 / 设计尺寸」自动缩放，
## 所以改角色大小只需改 Scene 里 Collision 的 shape.size，贴图不用重画。
@export var design_size: Vector2 = Vector2(28, 38)

## 固定重生点（关卡里放进 respawn_point 组的 Marker2D）。
## 想把重生点挪到别处，改关卡里的标记即可，不用动这里。
var respawn_position: Vector2 = Vector2.ZERO
var is_dead := false
var _active_death_duration: float = 0.60
const RESPAWN_CAMERA_SECONDS := 0.18
var _respawn_camera: Camera2D
var _respawn_camera_tween: Tween
var _respawn_camera_offset := Vector2.ZERO
var _respawn_camera_smoothing := false

var _death_time := 0.0
var _sprite: Sprite2D
var _mark: Sprite2D
var _coyote := 0.0
var _buffer := 0.0
## 出生或重放切片第 0 帧的强制落地状态（-1 = 实时查询 is_on_floor，0/1 = 覆写本帧），避免传送前残留落地状态破坏回放同步。
var _forced_on_floor := -1
## 脚下踩着的虚影（如果踩的是地面则为 null）
var _support: Node2D

## 脚步音效：按累计移动距离触发，3 个音色轮换。
## 走约三格（72px）才响一下，低于 80px/s 的慢速挪动/原地不累计，避免声音一直萦绕。
var _foot_dist := 0.0
var _foot_index := 0
const FOOTSTEP_INTERVAL := 72.0
const FOOTSTEP_MIN_SPEED := 80.0

## 一段加减速的起点、终点、进度，用来把直线换成凹形（见 _approach_speed）
var _ramp_from := 0.0
var _ramp_to := 0.0
var _ramp_rate := 0.0
var _ramp_power := 1.0
var _ramp_dur := 0.0
var _ramp_time := 0.0
var _ramp_on := false

## 转场滑入期间由前端置 true：不做水平输入、不起跳。
## 为什么需要：滑动时玩家其实已经站在新房间里（只是被旧截图盖着），
## 这 0.24s 里按着方向键能跑 65px，画面露出来时人就偏出出生点了。
var input_locked := false
var developer_flight := false
var _lock_left := 0.0
const ENTRANCE_BEAT := 0.22
const ENTRANCE_SPEED := 112.0
var entrance_walk_direction := 0.0
var _entrance_axis := 0.0
var _entrance_delay := 0.0
var _entrance_time := 0.0
var _entrance_reveal: Callable


func _ready() -> void:
	set_collision_mask_value(preload("res://scripts/replay_rules.gd").WALL_LAYER, true)
	_sprite = get_node_or_null("Sprite") as Sprite2D
	_mark = get_node_or_null("DeathMark") as Sprite2D
	_fit_visuals()
	_build_ladder_tops.call_deferred()
	var marker := get_tree().get_first_node_in_group("respawn_point") as Node2D
	if marker != null:
		respawn_position = marker.global_position
	else:
		respawn_position = global_position
		push_warning("Player: 关卡里没有 respawn_point 组的标记，退回自身初始位置作为重生点")


## 让外观跟着碰撞体走：人物走 character_portrait.fit_to_body（48 高、底部对齐），
## 死亡叉号按 碰撞尺寸 / design_size 缩放，不用重画素材。
func _fit_visuals() -> void:
	var body := design_size
	var col := get_node_or_null("Collision") as CollisionShape2D
	if col != null and col.shape is RectangleShape2D:
		body = (col.shape as RectangleShape2D).size
	if design_size.x <= 0.0 or design_size.y <= 0.0:
		return
	var k := Vector2(body.x / design_size.x, body.y / design_size.y)
	if _sprite != null:
		if _sprite.has_method("fit_to_body"):
			_sprite.call("fit_to_body", body)
		else:
			_sprite.scale = k
	if _mark != null:
		_mark.scale = k


## 锁住操作一段时间（秒）。自动解锁，不依赖调用方再调一次——
## 前端就算中途被释放，玩家也不会永久卡在锁死状态。
func lock_input(seconds: float) -> void:
	if seconds <= 0.0:
		input_locked = false
		_lock_left = 0.0
		return
	input_locked = true
	_lock_left = seconds

## 演出只代替方向输入，移动、落地和脚步仍由角色物理处理。
func play_entrance_walk(entrance: Vector2, on_reveal: Callable) -> void:
	global_position = entrance
	velocity = Vector2.ZERO
	input_locked = true
	_lock_left = 0.0
	_entrance_axis = signf(respawn_position.x - entrance.x)
	_entrance_delay = ENTRANCE_BEAT
	_entrance_time = 0.0
	_entrance_reveal = on_reveal
	add_to_group(&"room_entrance")


func _tick_entrance_walk(delta: float) -> void:
	if get_tree().has_group(&"scene_transition"):
		return
	_entrance_delay -= delta
	if _entrance_delay > 0.0:
		return
	_entrance_time += delta
	var remaining := maxf(0.0, (respawn_position.x - global_position.x) * _entrance_axis)
	var speed := minf(ENTRANCE_SPEED, remaining * 16.0)
	move_with_input(delta, _entrance_axis * speed / maxf(max_speed, 1.0), false, false, 0, remaining)
	entrance_walk_direction = _entrance_axis if absf(get_position_delta().x) > 0.01 else 0.0
	if entrance_walk_direction != 0.0 and _entrance_reveal.is_valid():
		_entrance_reveal.call()
		_entrance_reveal = Callable()
	if absf(global_position.x - respawn_position.x) <= 0.5 or _entrance_time >= 3.0:
		entrance_walk_direction = 0.0
		_entrance_axis = 0.0
		_entrance_reveal = Callable()
		velocity.x = 0.0
		remove_from_group(&"room_entrance")
		lock_input(0.0)


func _physics_process(delta: float) -> void:
	if _entrance_axis != 0.0:
		_tick_entrance_walk(delta)
		return
	if _lock_left > 0.0:
		_lock_left = maxf(0.0, _lock_left - delta)
		if _lock_left <= 0.0:
			input_locked = false
	if developer_flight and not is_dead:
		var direction := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
		velocity = Vector2.ZERO if input_locked else direction * 340.0
		global_position += velocity * delta
		return
	# E 键主动留影：快速切换，死亡中按无效
	if not input_locked and Input.is_action_just_pressed("die"):
		die(true)

	if is_dead:
		_tick_death(delta)
		return

	var axis := Input.get_axis("move_left", "move_right") if not input_locked else 0.0
	var pressed := not input_locked and Input.is_action_just_pressed("jump")
	var released := not input_locked and Input.is_action_just_released("jump")
	ladder_flags = 0
	if not input_locked:
		ladder_flags = int(Input.is_action_pressed("ui_up"))*4 + int(Input.is_action_pressed("ui_down"))*8
		if Input.is_action_just_pressed("ui_up") or Input.is_action_just_pressed("ui_down"): ladder_flags |= 16
	movement_input.emit(axis, pressed, released)
	move_with_input(delta, axis, pressed, released, ladder_flags)

	# 掉出地图也算死亡（原版同样处理，第一关地面铺满所以一般触发不到）
	if global_position.y > kill_y:
		die()


var fall_apex := INF

func move_with_input(delta: float, axis: float, jump_pressed: bool, jump_released: bool, climb_flags := 0, horizontal_limit := INF) -> void:
	_ladder_regrab_cooldown = maxf(0.0, _ladder_regrab_cooldown - delta)
	if climbing and jump_pressed:
		_ladder_regrab_cooldown = 0.18
		climbing = false
		_ladder_dropping = true
		jump_pressed = false
		_buffer = 0.0
		_coyote = 0.0
		_ramp_on = false
		velocity = Vector2.ZERO
		climb_flags = 0
	if climb_step(delta,axis,climb_flags):
		_forced_on_floor = -1
		return
	# 先补上脚下虚影本帧的位移，否则站在移动的虚影头上会被"抽走"地面
	_carry()

	var on_ground := _is_grounded_now()
	_forced_on_floor = -1
	if on_ground: fall_apex = global_position.y
	fall_apex = minf(fall_apex,global_position.y)
	var target := axis * max_speed
	var rate := accel if on_ground else air_accel
	var power := curve_power if on_ground else air_curve_power
	if absf(axis) <= 0.01:
		target = 0.0
		# 空中松手用很小的阻力，动量会带着走；地面还是 3 帧急停
		rate = friction if on_ground else air_friction
	elif velocity.x * axis < 0.0:
		# 反向分两段：先刹到 0，再朝新方向起步。
		target = 0.0
		rate = friction if on_ground else air_turn_stop
		if not on_ground:
			power = 1.0
	# 地面用凹形（慢起后快），空中用平曲线（按下立刻动）
	velocity.x = _approach_speed(target, rate, power, delta)

	# 土狼时间：刚踩空的那几帧仍允许起跳
	if on_ground:
		_coyote = coyote_time
	else:
		_coyote = maxf(0.0, _coyote - delta)

	# 跳跃缓冲：落地前提前按也算
	if jump_pressed:
		_buffer = jump_buffer
	else:
		_buffer = maxf(0.0, _buffer - delta)

	if _buffer > 0.0 and _coyote > 0.0:
		velocity.y = jump_velocity
		if is_in_group("player"): get_node("/root/GameSfx").play("jump")
		_buffer = 0.0
		_coyote = 0.0
		_set_support(null)

	# 长按/短按的高度差：只在上升中生效，下落时松键不影响
	if jump_released and velocity.y < 0.0:
		velocity.y *= jump_cut

	velocity.y = minf(velocity.y + _gravity_now() * delta, max_fall_speed)
	if velocity.y < 0.0:
		var step_up := Vector2(0.0, velocity.y * delta)
		if test_move(global_transform, step_up):
			var dirs := [signf(axis), -signf(axis)] if absf(axis) > 0.01 else [1.0, -1.0]
			var nudged := false
			for dist in [1.0, 2.0, 3.0, 4.0, 5.0]:
				for d in dirs:
					var dx: float = d * dist
					if not test_move(global_transform, Vector2(dx, 0.0)) and not test_move(global_transform.translated(Vector2(dx, 0.0)), step_up):
						global_position.x += dx
						nudged = true
						break
				if nudged:
					break
	var speed_limit := horizontal_limit / delta
	velocity.x = clampf(velocity.x, -speed_limit, speed_limit)
	move_and_slide()
	if is_on_floor():
		_ladder_dropping = false
	if not on_ground and is_on_floor() and is_in_group("player"):
		var drop := global_position.y - fall_apex
		if drop > 1.0:
			get_node("/root/GameSfx").play("land_high" if drop >= 256.0 else "land")
	_refresh_support()
	_after_move(axis)
	_tick_footsteps(delta, on_ground)


## 给子类（`echo_motor.gd`）留的钩子。玩家自己不做任何额外处理：
## 玩家有手有脚，想上台阶自己跳；虚影只有录像里的按键，需要特殊照顾。
func _after_move(_axis: float) -> void:
	pass


## 脚步音效：按累计移动距离触发，虚影（echo）不播。
func _tick_footsteps(delta: float, on_ground: bool) -> void:
	if not is_in_group("player"):
		return
	if not on_ground or absf(velocity.x) < FOOTSTEP_MIN_SPEED:
		_foot_dist = 0.0
		return
	_foot_dist += absf(velocity.x) * delta
	if _foot_dist >= FOOTSTEP_INTERVAL:
		_foot_dist -= FOOTSTEP_INTERVAL
		_foot_index = (_foot_index + 1) % 3
		var sfx := get_node_or_null("/root/GameSfx")
		if sfx != null:
			sfx.call("play", "footstep_%d" % (_foot_index + 1))


## 录制起点可能在空中或加速途中，保留当时的短时运动状态。
var ladder_flags := 0
var climbing := false
var _ladder_dropping := false
var _ladder_regrab_cooldown := 0.0
@export var climb_speed := 112.0
var _drop_support: StaticBody2D

func _body_size() -> Vector2:
	var col := get_node_or_null("Collision") as CollisionShape2D
	if col != null and col.shape is RectangleShape2D:
		return (col.shape as RectangleShape2D).size
	return Vector2(22.0, 44.0)

func _ladder_maps() -> Array[TileMapLayer]:
	var maps: Array[TileMapLayer] = []
	var world := get_parent().get_node_or_null("World") as TileMapLayer
	# 虚影电机位于 EchoManager/Echo 下，向上找到关卡的 World。
	var ancestor := get_parent().get_parent()
	while world == null and ancestor != null:
		world = ancestor.get_node_or_null("World") as TileMapLayer
		ancestor = ancestor.get_parent()
	if world != null:
		maps.append(world)
	var night := get_tree().get_first_node_in_group("night_ladders") as TileMapLayer
	if night != null and not maps.has(night):
		maps.append(night)
	return maps

func _find_ladder_map_for_cell(cell: Vector2i, maps: Array[TileMapLayer]) -> TileMapLayer:
	for m in maps:
		if _is_ladder_cell(m, cell):
			return m
	return null

func climb_step(dt: float, axis: float, flags: int) -> bool:
	var body := _body_size()
	if is_instance_valid(_drop_support) and (global_position.y + body.y > _drop_support.global_position.y + 10 or (not climbing and not _ladder_dropping and not (flags & 8))):
		remove_collision_exception_with(_drop_support)
		_drop_support = null
	if not climbing and (_ladder_regrab_cooldown > 0.0 or not (flags & (4 | 8 | 16))): return false
	var maps := _ladder_maps()
	if maps.is_empty():
		climbing = false
		return false
	var ref_map := maps[0]
	var feet := global_position + Vector2(body.x * 0.5, body.y)
	var cell := ref_map.local_to_map(ref_map.to_local(feet - Vector2(0, 2)))
	var down := bool(flags & 8)
	var map := _find_ladder_map_for_cell(cell, maps)
	if map == null and (down or climbing):
		cell.y += 1
		map = _find_ladder_map_for_cell(cell, maps)
	if map == null and not climbing:
		for offset in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var nearby: Vector2i = cell + offset
			var near_map := _find_ladder_map_for_cell(nearby, maps)
			if near_map != null:
				var near_center := near_map.to_global(near_map.map_to_local(nearby))
				if absf(near_center.x - feet.x) <= 20.0 and absf(near_center.y - feet.y) <= 22.0:
					cell = nearby
					map = near_map
					break
	if map == null:
		climbing = false
		return false
	var center := map.to_global(map.map_to_local(cell))
	if not climbing and not down and _find_ladder_map_for_cell(cell + Vector2i.UP, maps) == null and feet.y <= center.y - 16.0 + 0.05:
		return false
	if absf(center.x - feet.x) > 20.0:
		climbing = false
		return false
	if down and not is_instance_valid(_drop_support):
		for support in get_tree().get_nodes_in_group("ladder_top"):
			if absf(support.global_position.x - center.x) < 2 and absf(support.global_position.y - feet.y) < 8:
				_drop_support = support
				add_collision_exception_with(support)
				break
	var dir := int(down) - int(bool(flags & 4))
	if axis != 0 and climbing:
		var side := map.local_to_map(map.to_local(feet + Vector2(0, 9))) + Vector2i(int(signf(axis)), 0)
		var world := map.get_parent().get_node_or_null("World") as TileMapLayer
		if world != null:
			var edge := world.to_global(world.map_to_local(side)).y - 16
			if world.get_cell_source_id(side) >= 0 and _find_ladder_map_for_cell(side, maps) == null and absf(feet.y - edge) < 10:
				var rise := move_toward(feet.y, edge, climb_speed * dt) - feet.y
				move_and_collide(Vector2(0, rise))
				if absf(feet.y + rise - edge) < 1.0:
					climbing = false
					_ladder_dropping = false
					_ladder_regrab_cooldown = 0.18
					_ramp_on = false
					velocity = Vector2(axis * max_speed, 0)
					move_and_slide()
				return true
	climbing = true
	_ladder_dropping = false
	_ramp_on = false
	_buffer = 0
	_coyote = 0
	_set_support(null)
	move_and_collide(Vector2(clampf(center.x - feet.x, -climb_speed * dt, climb_speed * dt), 0))
	velocity = Vector2(0, dir * climb_speed)
	if dir < 0 and _find_ladder_map_for_cell(cell + Vector2i.UP, maps) == null:
		velocity.y = maxf(velocity.y, (center.y - 16 - feet.y) / dt)
	move_and_slide()
	# 脚底要真正到达梯顶的单向碰撞面，提前松开攀爬会滑回去。
	if dir < 0 and _find_ladder_map_for_cell(cell + Vector2i.UP, maps) == null and global_position.y + body.y <= center.y - 16.0 + 0.05:
		climbing = false
		_ladder_dropping = false
		_ladder_regrab_cooldown = 0.18
		_ramp_on = false
		velocity = Vector2.ZERO
	if down and is_on_floor() and _find_ladder_map_for_cell(cell + Vector2i.DOWN, maps) == null:
		climbing = false
		_ladder_dropping = false
		_ramp_on = false
		velocity.x = 0.0
	return true

func _build_ladder_tops() -> void:
	var maps := _ladder_maps()
	var created: Dictionary = {}
	for ladder_map in maps:
		var sources := [90] if ladder_map.name == "World" else [0, 90]
		for source in sources:
			for cell in ladder_map.get_used_cells_by_id(source, Vector2i(1, 0)):
				if created.has(cell) or _find_ladder_map_for_cell(cell + Vector2i.UP, maps) != null:
					continue
				created[cell] = true
				var top := ladder_map.to_global(ladder_map.map_to_local(cell)) + Vector2(0, -16)
				var support := StaticBody2D.new()
				support.name = "LadderTop"
				support.add_to_group("ladder_top")
				support.collision_layer = 1
				support.collision_mask = 0
				var shape := CollisionShape2D.new()
				var rectangle := RectangleShape2D.new()
				rectangle.size = Vector2(30, 4)
				shape.shape = rectangle
				shape.one_way_collision = true
				support.add_child(shape)
				get_parent().add_child(support)
				support.global_position = top + Vector2(0, 2)

func _is_ladder_cell(map: TileMapLayer, cell: Vector2i) -> bool:
	var source := map.get_cell_source_id(cell)
	var valid_source := (source == 90) if map.name == "World" else (source == 0 or source == 90)
	return valid_source and map.get_cell_atlas_coords(cell) == Vector2i(1, 0)

func _is_grounded_now() -> bool:
	return _forced_on_floor > 0 if _forced_on_floor >= 0 else is_on_floor()

func capture_motion() -> PackedFloat32Array:
	return PackedFloat32Array([_coyote, _buffer, _ramp_from, _ramp_to,
		_ramp_rate, _ramp_power, _ramp_dur, _ramp_time, float(_ramp_on), float(climbing), _ladder_regrab_cooldown, float(_ladder_dropping),
		1.0 if _is_grounded_now() else 0.0])

func _gravity_now() -> float:
	return gravity * (fall_gravity_mult if velocity.y > 0.0 else 1.0)


## 朝 target 逼近，但不是匀速：rate 是这段的平均加速度，
## 所以走完的时间仍是 |Δv| / rate（273 / 2730 = 6 帧），只是速度变化不是直线。
func _approach_speed(target: float, rate: float, power: float, delta: float) -> float:
	if (not _ramp_on or not is_equal_approx(target, _ramp_to)
			or not is_equal_approx(rate, _ramp_rate) or not is_equal_approx(power, _ramp_power)):
		_ramp_from = velocity.x
		_ramp_to = target
		_ramp_rate = rate
		_ramp_power = power
		_ramp_dur = absf(target - _ramp_from) / maxf(rate, 0.0001)
		_ramp_time = 0.0
		_ramp_on = true

	_ramp_time += delta
	var u := clampf(_ramp_time / maxf(_ramp_dur, 0.0001), 0.0, 1.0)
	if u >= 1.0:
		_ramp_on = false
		return _ramp_to
	var speeding_up := absf(_ramp_to) > absf(_ramp_from)
	return lerpf(_ramp_from, _ramp_to, _shape(u, speeding_up, power))


## 曲线压在起点—终点连线的下方（不鼓起来）：
## 加速 = 慢起、后段越走越快；刹车 = 先掉得快、尾巴慢慢收。
## p = 1 是直线，2 是参考图那种明显的凹弧，p 越大起步越"憋"。
func _shape(u: float, rising: bool, p: float) -> float:
	var e := maxf(p, 1.0)
	if rising:
		return pow(u, e)
	return 1.0 - pow(1.0 - u, e)


## 虚影是逐帧瞬移的静态体，引擎不会自动带人；原版也是手动补位移（support.delta_pos）。
func _carry() -> void:
	if _support == null:
		return
	if not is_instance_valid(_support) or (_support.has_method("is_gone") and _support.is_gone()):
		_set_support(null)
		return
	if _support.has_method("get_frame_delta"):
		move_and_collide(_support.get_frame_delta())


func _set_support(next: Node2D) -> void:
	if _support == next:
		return
	if _support != null and is_instance_valid(_support) and _support.has_method("set_supporting_actor"):
		_support.call("set_supporting_actor", false, self)
	_support = next
	if _support != null and _support.has_method("set_supporting_actor"):
		_support.call("set_supporting_actor", true, self)


## 记录下一帧要跟着谁走：只有「站在头上」（碰撞法线朝上）且对方是虚影才算
func _refresh_support() -> void:
	var next_support: Node2D = null
	if is_on_floor():
		for i in get_slide_collision_count():
			var c := get_slide_collision(i)
			if c.get_normal().y > -0.7:
				continue
			var body := c.get_collider()
			if body is Node2D and body.is_in_group("echo"):
				next_support = body
				break
	_set_support(next_support)


## 死亡：立刻停掉输入，之后只受重力与摩擦影响（原版行为），并淡出、画叉。
func die(voluntary := false) -> void:
	if developer_flight or is_dead or _entrance_axis != 0.0:
		return
	is_dead = true
	_death_time = 0.0
	_active_death_duration = voluntary_echo_duration if voluntary else death_duration
	_buffer = 0.0
	_coyote = 0.0
	_set_support(null)
	_ramp_on = false
	climbing = false
	_ladder_dropping = false
	_ladder_regrab_cooldown = 0.0
	if is_instance_valid(_drop_support):
		remove_collision_exception_with(_drop_support)
		_drop_support = null
	if _mark != null:
		_mark.visible = false
	died.emit()


func _tick_death(delta: float) -> void:
	_death_time += delta

	move_after_death(delta)

	var duration := maxf(_active_death_duration, 0.01)
	if _sprite != null:
		var t := clampf(_death_time / duration, 0.0, 1.0)
		_sprite.modulate.a = lerpf(1.0, death_min_alpha, t)

	if _death_time >= duration:
		respawn()


func move_after_death(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, friction * delta)
	velocity.y = minf(velocity.y + _gravity_now() * delta, max_fall_speed)
	move_and_slide()


func respawn() -> void:
	_place_at_spawn(true)
	respawned.emit()


## R 重置用：把玩家瞬间拉回出生点，但**不发 `respawned`**。
## 为什么要区分：`respawned` 的语义是"复活"，echo_manager 收到后会把现有虚影倒回第 0 帧继续播；
## 而 R 是把虚影整批删掉（见 `echo_manager.reset_all`），两者不是一回事。
## 死亡淡出中按 R 也能直接打断淡出、立刻回到出生点。
func reset_to_spawn() -> void:
	_place_at_spawn()


## respawn() 与 reset_to_spawn() 共用的落点逻辑：位置、速度、各种计时器、贴图状态、相机。
func _place_at_spawn(smooth_camera := false) -> void:
	var cam := get_viewport().get_camera_2d()
	var previous_view := cam.get_screen_center_position() if cam != null else Vector2.ZERO
	_finish_respawn_camera()
	_ladder_regrab_cooldown = 0.0
	_ladder_dropping = false
	climbing = false
	if is_instance_valid(_drop_support):
		remove_collision_exception_with(_drop_support)
		_drop_support = null
	fall_apex = INF
	is_dead = false
	_death_time = 0.0
	velocity = Vector2.ZERO
	_foot_dist = 0.0
	_foot_index = 0
	_coyote = 0.0
	_buffer = 0.0
	_ramp_on = false
	_forced_on_floor = 0
	_set_support(null)
	global_position = respawn_position
	if _sprite != null:
		_sprite.modulate.a = 1.0
	if _mark != null:
		_mark.visible = false
	# 先更新复活后的构图，再从死亡位置快速回扫。也支持挂在玩家下的 HallCamera。
	if cam != null and cam.has_method("snap_to_target"):
		cam.call("snap_to_target")
	if cam != null and smooth_camera:
		cam.reset_smoothing()
		cam.force_update_scroll()
		var view_delta := previous_view - cam.get_screen_center_position()
		if view_delta.length_squared() > 4.0:
			_respawn_camera = cam
			_respawn_camera_offset = cam.offset
			_respawn_camera_smoothing = cam.position_smoothing_enabled
			cam.position_smoothing_enabled = false
			cam.offset += view_delta
			cam.force_update_scroll()
			_respawn_camera_tween = create_tween()
			_respawn_camera_tween.tween_property(cam, "offset", _respawn_camera_offset, RESPAWN_CAMERA_SECONDS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			_respawn_camera_tween.finished.connect(_finish_respawn_camera)

func _finish_respawn_camera() -> void:
	if _respawn_camera_tween != null:
		_respawn_camera_tween.kill()
		_respawn_camera_tween = null
	if is_instance_valid(_respawn_camera):
		_respawn_camera.offset = _respawn_camera_offset
		_respawn_camera.reset_smoothing()
		_respawn_camera.position_smoothing_enabled = _respawn_camera_smoothing
		_respawn_camera = null
