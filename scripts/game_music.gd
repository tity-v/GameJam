extends Node
## 配乐状态机。跨场景常驻（autoload）。
##
## 设计要点（对应常见游戏配乐做法）：
## 1. 独立 Music 总线：与主音量、SFX 分开，设置页可单独调；总线上挂低通用于暂停闷音。
## 2. 双轨等功率交叉淡变：任何曲目切换都不硬切，包括同一首的循环接缝。
## 3. 按章节配乐：主菜单使用《悲しみ》；4 首对应 4 章；第 3–5、6–7、13–15、16–17 关使用独立曲目。
## 4. 同曲不重启：同章内换房、重试、开关暂停都保持播放位置，避免反复从头听。
## 5. 播放记忆：离开某章时记下位置，回来从原处续上（循环接缝仍从头开始）。
## 6. 暂停：压低音量 + 低通滤波，把「时间凝固」做成听得见的状态，而不是静音。
##
## 曲库与署名见 assets/audio/music/。各曲按对应来源条款使用，必须保留署名记录。

const BANK = preload("res://assets/audio/music/music_bank.tres")

## 交叉淡变时长。与 session.gd 的时钟过场（0.92s）同量级，切曲被转场盖住。
const FADE := 1.05
## 成品母带偏响，基准压低，避免盖住 -8dB 的音效。
const BASE_DB := -11.0
## 菜单曲只作背景，压低一档；进关后回到正常音量。
const MENU_DUCK_DB := -5.0
## 暂停时压低 + 低通。
const PAUSE_DUCK_DB := -5.0
const PAUSE_CUTOFF := 900.0
const OPEN_CUTOFF := 20000.0
const PAUSE_RAMP := 0.25
const SILENCE_DB := -80.0
const SILENT_KEY := "__silent__"
const FINAL_ORIGINAL_CUT := 8.360

var _players: Array[AudioStreamPlayer] = []
var _active := 0
var _current_key := ""
var _next_key := ""
var _switching := false
var _blend := 0.0
var _pending_key := ""
var _pending_force := false
var _positions: Dictionary = {}

var _menu := true
var _paused := false
var _pause_blend := 0.0
var _context_gain_db := MENU_DUCK_DB

var _music_bus := -1
var _lowpass: AudioEffectLowPassFilter
var _music_volume := 100.0
## 切轨次数。用于回归测试断言「同章换房不重启」。
var _switch_count := 0
var _last_finish_msec := 0
var _finale_active := false
var _finale_original := false
var _finale_exit_pending := false
var _finale_gain_db := SILENCE_DB

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_bus()
	for index in 2:
		var player := AudioStreamPlayer.new()
		player.bus = &"Music"
		player.volume_db = SILENCE_DB
		player.finished.connect(_on_finished.bind(player))
		add_child(player)
		_players.append(player)
	set_level(_music_volume)

func _setup_bus() -> void:
	_music_bus = AudioServer.get_bus_index(&"Music")
	if _music_bus < 0:
		AudioServer.add_bus()
		_music_bus = AudioServer.bus_count - 1
		AudioServer.set_bus_name(_music_bus, &"Music")
	if AudioServer.get_bus_effect_count(_music_bus) == 0:
		AudioServer.add_bus_effect(_music_bus, AudioEffectLowPassFilter.new())
	var effect := AudioServer.get_bus_effect(_music_bus, 0)
	if effect is AudioEffectLowPassFilter:
		_lowpass = effect
		_lowpass.cutoff_hz = OPEN_CUTOFF

## 由 session.gd 在每次页面/关卡状态变化时调用。
## `in_level` 表示当前是否还在某一关里（决定菜单曲还是章节曲，而不是看页面名）。
func sync(page: String, chapter: int, in_level: bool, global_level := -1) -> void:
	if page == "epilogue":
		stop_music()
		return
	if _finale_active and page == "finished":
		_menu = false
		_context_gain_db = 0.0
		return
	_finale_active = false
	_finale_original = false
	_finale_exit_pending = false
	_finale_gain_db = SILENCE_DB
	var key := "menu" if not in_level else "chapter_%d" % clampi(chapter + 1, 1, 4)
	var menu := not in_level
	if in_level:
		if page != "finished" and (global_level == 2 or global_level == 3 or global_level == 4):
			key = "level_3_5"
		elif page != "finished" and (global_level == 5 or global_level == 6):
			key = "level_6_7"
		elif page != "finished" and (global_level == 12 or global_level == 13 or global_level == 14):
			key = "level_13_15"
		elif page != "finished" and (global_level == 15 or global_level == 16):
			key = "level_16_17"
		# 全部通关是情绪落点：无论从哪一章提前到达，都收束到最后一首。
		if page == "finished":
			key = "chapter_4"
	_menu = menu
	_context_gain_db = MENU_DUCK_DB if menu else 0.0
	_switch_to(key)

func start_final_stairs() -> void:
	if _finale_active and not _finale_original:
		return
	_finale_active = true
	_finale_original = false
	_finale_exit_pending = false
	_finale_gain_db = SILENCE_DB
	_menu = false
	_context_gain_db = 0.0
	_switching = false
	_pending_key = ""
	_pending_force = false
	_current_key = ""
	_next_key = ""
	for player in _players:
		player.stop()
		player.volume_db = SILENCE_DB
	_switch_to("final_stairs_loop", true)

func set_final_stairs_step(step_idx: int) -> void:
	if not _finale_active or _finale_original:
		return
	if step_idx < 1:
		_finale_gain_db = SILENCE_DB
		return
	var progress := clampf(float(step_idx - 1) / 9.0, 0.0, 1.0)
	_finale_gain_db = lerpf(-26.0, 0.0, progress)

func finish_final_stairs() -> void:
	if not _finale_active or _finale_original:
		return
	# 让当前无 Rap 循环自然播完，再在同一播放轨上从原曲断开点接回。
	_finale_exit_pending = true

func set_paused(paused: bool) -> void:
	_paused = paused

func set_level(value: float) -> void:
	_music_volume = clampf(value, 0.0, 100.0)
	if _music_bus >= 0:
		AudioServer.set_bus_volume_linear(_music_bus, _music_volume / 100.0)

func stop_music() -> void:
	if _switching:
		if _next_key.is_empty():
			_pending_key = ""
			_pending_force = false
			return
		_pending_key = SILENT_KEY
		_pending_force = false
		return
	if _current_key.is_empty():
		_pending_key = ""
		_pending_force = false
		return
	if is_instance_valid(_players[_active]):
		_positions[_current_key] = _players[_active].get_playback_position()
	var other := 1 - _active
	_players[other].stop()
	_players[other].stream = null
	_players[other].volume_db = SILENCE_DB
	_next_key = ""
	_switching = true
	_blend = 0.0
	_pending_key = ""
	_pending_force = false
	_switch_count += 1

func _switch_to(key: String, force_restart := false) -> void:
	var stream := BANK.stream_for(key)
	if stream == null or stream.get_length() < 1.0:
		return
	if _switching:
		# 转场途中又变了上下文：排队，等这次淡变收完再切，避免两轨打架。
		_pending_key = key
		_pending_force = force_restart
		return
	if key == _current_key and not force_restart:
		return
	var other := 1 - _active
	if _current_key != "" and is_instance_valid(_players[_active]):
		_positions[_current_key] = _players[_active].get_playback_position()
	var player: AudioStreamPlayer = _players[other]
	player.stream = stream
	player.volume_db = SILENCE_DB
	var from := 0.0 if force_restart else float(_positions.get(key, 0.0))
	if from >= stream.get_length() - 0.5:
		from = 0.0
	player.play(from)
	_next_key = key
	_switching = true
	_blend = 0.0
	_switch_count += 1

func _finish_switch() -> void:
	var other := 1 - _active
	_players[_active].stop()
	_active = other
	_current_key = _next_key
	_next_key = ""
	_switching = false
	_blend = 0.0
	if not _pending_key.is_empty():
		var key := _pending_key
		var force := _pending_force
		_pending_key = ""
		_pending_force = false
		if key == SILENT_KEY:
			stop_music()
		else:
			_switch_to(key, force)

## 普通曲目自然播完时回到开头；终章循环在文件本身的结尾自然接回开头。
func _on_finished(player: AudioStreamPlayer) -> void:
	if _switching or _current_key.is_empty() or player != _players[_active]:
		return
	if _finale_original:
		return
	if _finale_exit_pending and _current_key == "final_stairs_loop":
		_play_original_from_cut(player)
		return
	# 无头/异常音频驱动可能让流瞬间「播完」，这里防抖避免自我淡变空转。
	var now := Time.get_ticks_msec()
	if now - _last_finish_msec < 1000:
		return
	_last_finish_msec = now
	_positions[_current_key] = 0.0
	_switch_to(_current_key, true)

func _play_original_from_cut(player: AudioStreamPlayer) -> void:
	var stream := BANK.stream_for("final_original")
	if stream == null:
		return
	_finale_original = true
	_finale_exit_pending = false
	_finale_gain_db = 0.0
	_current_key = "final_original"
	_next_key = ""
	_switching = false
	_positions["final_original"] = FINAL_ORIGINAL_CUT
	player.stream = stream
	player.volume_db = SILENCE_DB
	player.play(FINAL_ORIGINAL_CUT)

func _process(delta: float) -> void:
	if _switching:
		_blend = minf(1.0, _blend + delta / FADE)
		if _blend >= 1.0:
			_finish_switch()
	_pause_blend = move_toward(_pause_blend, 1.0 if _paused else 0.0, delta / PAUSE_RAMP)
	if _lowpass != null:
		_lowpass.cutoff_hz = lerpf(OPEN_CUTOFF, PAUSE_CUTOFF, _pause_blend)
	_apply_gains()

func _apply_gains() -> void:
	if _players.size() < 2:
		return
	var w_active := 1.0
	var w_other := 0.0
	if _switching:
		# 等功率交叉淡变：cos/sin，避免线性淡变在中间掉 -3dB。
		var angle := _blend * PI * 0.5
		w_active = cos(angle)
		w_other = sin(angle)
	var finale_gain := _finale_gain_db if _finale_active else 0.0
	var duck := BASE_DB + _context_gain_db + finale_gain - PAUSE_DUCK_DB * _pause_blend
	if _current_key.is_empty():
		_players[_active].volume_db = SILENCE_DB
	else:
		_players[_active].volume_db = linear_to_db(maxf(w_active, 0.0001)) + duck + BANK.db_for(_current_key)
	var other := 1 - _active
	if _switching and not _next_key.is_empty():
		_players[other].volume_db = linear_to_db(maxf(w_other, 0.0001)) + duck + BANK.db_for(_next_key)
	else:
		_players[other].volume_db = SILENCE_DB

# ---- 回归测试用的只读探针 ----
func current_track() -> String:
	return _current_key

func target_track() -> String:
	return _next_key if _switching else _current_key

func playhead() -> float:
	return _players[_active].get_playback_position() if _players.size() == 2 else 0.0

func is_switching() -> bool:
	return _switching

func is_paused() -> bool:
	return _paused

func lowpass_cutoff() -> float:
	return _lowpass.cutoff_hz if _lowpass != null else 0.0

func track_switches() -> int:
	return _switch_count

func finale_gain_db() -> float:
	return _finale_gain_db
