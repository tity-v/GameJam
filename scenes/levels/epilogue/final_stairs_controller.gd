@tool
extends "res://graybox/glue/room.gd"
## 终章阶梯关卡控制器：
## - 底部起点保持第一章风格，随爬高平滑过渡为《楚门的世界》蓝天白云与阶梯配色
## - 每踩稳更高一级台阶时静默推进重生点并清理旧台阶虚影，让玩家连续流畅踩头登顶

const STEP_FIRST_TX := 44
const STEP_WIDTH_TILES := 4
const STEP_RISE_TILES := 4
const STEP_COUNT := 18
const FLOOR_TOP_Y := 608.0
const WIND_STREAM := preload("res://assets/audio/ambience/wind_loop.wav")
# 素材本身约 -33 dBFS RMS，终章循环曲约 -18 dBFS RMS、游戏里再低 11 dB。
# 取 -4 dB：风声比配乐低约 8 dB，垫在下面不抢旋律；再响就盖住音乐了。
const WIND_DB := -4.0
const WIND_FADE_OUT := 1.2
const WIND_SILENT_DB := -60.0

var _sky_mat: ShaderMaterial
var _highest_step := -1
var _wind_player: AudioStreamPlayer
var _wind_tween: Tween


func _ready() -> void:
	# 停用默认暗角渐变氛围层，避免其压暗蓝天白云与白色门沿
	set_meta("atmosphere_off", true)
	super._ready()
	if not Engine.is_editor_hint():
		# 等场景真正进树后再启动，避免音频总线尚未建好时 AudioStreamPlayer 被静默停掉。
		call_deferred("_start_final_audio")
	var sky_rect := get_node_or_null("SkyLayer/SkyRect") as ColorRect
	if sky_rect != null and sky_rect.material is ShaderMaterial:
		_sky_mat = sky_rect.material as ShaderMaterial
	_update_sky_params()


func _start_wind() -> void:
	_wind_player = get_node_or_null("FinalWind") as AudioStreamPlayer
	if _wind_player == null:
		_wind_player = AudioStreamPlayer.new()
		_wind_player.name = "FinalWind"
		add_child(_wind_player)
	# 无论节点来自场景还是运行时创建，都重新设置，避免旧场景属性把风声吞掉。
	_wind_player.process_mode = Node.PROCESS_MODE_ALWAYS
	_wind_player.bus = &"Music"
	_wind_player.stream = WIND_STREAM
	_wind_player.volume_db = WIND_DB
	if _wind_player.stream is AudioStreamWAV:
		(_wind_player.stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
	_wind_player.stream_paused = false
	_wind_player.play()


func _start_final_audio() -> void:
	var music := get_node_or_null("/root/GameMusic")
	if music != null and music.has_method("start_final_stairs"):
		music.start_final_stairs()
	await get_tree().process_frame
	_start_wind()
	await get_tree().process_frame
	if is_instance_valid(_wind_player) and not _wind_player.playing:
		_wind_player.play()


func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_update_sky_params()


## 进门的瞬间收掉风声：黑门之后是结局画面，不再需要爬阶梯的风。
## 沿当前音量淡出再停，避免尾声里「啪」地一下断掉。
func complete() -> void:
	if won or resetting:
		return
	super.complete()
	_fade_out_wind()
	$EndingCG.show_cg()


func _fade_out_wind() -> void:
	if _wind_tween != null and _wind_tween.is_valid():
		return
	if not is_instance_valid(_wind_player) or not _wind_player.playing:
		return
	_wind_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_wind_tween.tween_property(_wind_player, "volume_db", WIND_SILENT_DB, WIND_FADE_OUT)
	_wind_tween.tween_callback(_wind_player.stop)


func _update_sky_params() -> void:
	if _sky_mat == null:
		return
	var cam := get_viewport().get_camera_2d()
	var cam_center := cam.get_screen_center_position() if cam != null else Vector2(640.0, 352.0)
	var cam_origin := cam_center - Vector2(640.0, 352.0)
	# cam_center.y 在 352 (底层) -> -1798 (18级顶端) 期间从 0.0 平滑过渡至 1.0
	var t := clampf((352.0 - cam_center.y) / 2150.0, 0.0, 1.0)
	_sky_mat.set_shader_parameter("truman_t", t)
	_sky_mat.set_shader_parameter("cam_origin", cam_origin)


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint() or player == null or player.is_dead:
		return
	var feet_y := player.global_position.y + 44.0
	var cx := player.global_position.x + 11.0
	if player.is_on_floor():
		for step_idx in range(_highest_step + 1, STEP_COUNT):
			var tx0 := STEP_FIRST_TX + step_idx * STEP_WIDTH_TILES
			var x_min := float(tx0) * 32.0
			var x_max := float(tx0 + (10 if step_idx == STEP_COUNT - 1 else STEP_WIDTH_TILES)) * 32.0
			var step_top_y := FLOOR_TOP_Y - float((step_idx + 1) * STEP_RISE_TILES) * 32.0
			if cx >= x_min + 4.0 and cx <= x_max - 4.0 and absf(feet_y - step_top_y) <= 4.0:
				_advance_step_checkpoint(step_idx, x_min, step_top_y)
				break

	# 从高位失足坠落超过当前台阶两级高度时快速回到当下台阶重生点，避免长距离跌落重爬
	if _highest_step >= 1:
		var cur_top := FLOOR_TOP_Y - float((_highest_step + 1) * STEP_RISE_TILES) * 32.0
		if player.global_position.y > cur_top + 220.0:
			player.call("die", true)


func _advance_step_checkpoint(step_idx: int, step_x: float, step_top_y: float) -> void:
	_highest_step = step_idx
	var music := get_node_or_null("/root/GameMusic")
	if music != null and music.has_method("set_final_stairs_step"):
		music.set_final_stairs_step(step_idx)
	var next_spawn := Vector2(step_x + 24.0, step_top_y - 44.0)
	player.set("respawn_position", next_spawn)
	if spawn_point != null:
		spawn_point.global_position = next_spawn
	var echo_mgr := get_node_or_null("EchoManager")
	if echo_mgr != null:
		if echo_mgr.has_method("retire_all"):
			# 让旧台阶虚影按普通虚影节奏平滑淡出并重开本台阶录制，不瞬间蒸发也不误弹重置提示
			echo_mgr.call("retire_all")
		elif echo_mgr.has_method("clear_all"):
			echo_mgr.call("clear_all")
