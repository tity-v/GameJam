extends CanvasLayer
## 对话系统（autoload 名 Dialogue）。
##
## 一行台词的字段：
##   who      说话人（留空 = 旁白，不显示名字、默认不显示头像）
##   text     正文，支持 BBCode（[b] [color=#ffcc66] [font_size=24] …）
##   face     头像简写：assets/actors/office_character/portraits/<face>.png
##   portrait 头像完整路径（优先级高于 face）
##   voice    可选，像素语音音色：protagonist / fairy / hero / none（默认：「你」= protagonist，其他说话人 = hero，旁白无声）
##   tone     可选，neutral / question / happy / sad / angry / surprised（默认按 face 推断）
##
## 开场自动播：assets/story/<房间文件名>.json 每个存档只出现一次。

const STORY_DIR := "res://assets/story/"
const FIRST_ROOM_STORY := STORY_DIR + "chapter_01_room_01.json"
const PORTRAIT_DIR := "res://assets/actors/office_character/portraits/"
const GROUP := &"dialogue_blocking"
const META := &"dialogue_active"
const PopEffect := preload("res://scripts/dialogue_pop_effect.gd")
const ConfirmDialogView := preload("res://frontend/view/confirm_dialog.gd")
const COPY := preload("res://frontend/db/copy.tres")
const DialogueStage = preload("res://scripts/dialogue_stage.gd")
const FIRST_ROOM_ENTRY_HOLD := 3.0
const FIRST_ROOM_ENTRY_FADE := 1.6

## 打字节奏（字/秒）与标点停顿（秒）
const CPS := 36.0
const PAUSE_SHORT := 0.08
const PAUSE_LONG := 0.22
const SHORT_PUNCT := "，、,;；:："
const LONG_PUNCT := "。！？!?…\n"

## 像素语音：每个字一声 blip（限速），音高在五声音阶里随机跳、不连续重复
const VOICE_DIR := "res://assets/audio/dialogue/blip_%s_%s.wav"
const PLAYER_NAME := "你"
const PROTAGONIST_VOICE := "protagonist"
const PROTAGONIST_BLIPS := {
	"neutral": preload("res://assets/audio/dialogue/protagonist/neutral.wav"),
	"question": preload("res://assets/audio/dialogue/protagonist/question.wav"),
	"happy": preload("res://assets/audio/dialogue/protagonist/happy.wav"),
	"sad": preload("res://assets/audio/dialogue/protagonist/sad.wav"),
	"angry": preload("res://assets/audio/dialogue/protagonist/angry.wav"),
	"surprised": preload("res://assets/audio/dialogue/protagonist/surprised.wav"),
}
const PROTAGONIST_STEPS := [-2, 0, 2, 4]
const PROTAGONIST_GAP := 0.075
const BLIP_GAP := 0.062
const BLIP_DB := -7.0
const BLIP_STEPS := [-3, 0, 0, 2, 4, 5, 7]  # 半音
const FACE_TONE := {
	"happy": "happy", "surprise": "surprised", "frown": "angry",
	"down": "sad", "sigh": "sad", "sweat": "question", "speechless": "question",
}
const SILENT_CHARS := " 　\n\t，、。！？!?…,.;；:：“”\"'『』「」（）()—-~～·"

@onready var _name: Label = $Panel/Margin/HBox/VBox/Name
@onready var _text: RichTextLabel = $Panel/Margin/HBox/VBox/Text
@onready var _hint: Label = $Panel/Margin/HBox/VBox/Hint
@onready var _portrait: TextureRect = $Panel/Margin/HBox/PortraitFrame/Portrait
@onready var _portrait_frame: PanelContainer = $Panel/Margin/HBox/PortraitFrame
@onready var _panel = $Panel  # pixel_frame.gd（不写类型，方便访问脚本字段）

var _lines: Array = []
var _index := 0
var _typing := false
var _watched_scene_id := 0
var _poll := 0.0
var _trailing_comma: RegEx
var _default_portrait: Texture2D
var _warned: Dictionary = {}
var _story_store := preload("res://frontend/glue/store.gd").new()

var _pop: RichTextEffect
var _reveal := 0.0
var _total := 0
var _parsed := ""
var _last_char := -1
var _hold := 0.0
var _time := 0.0
var _closing := false
var _skip_confirm: Control
var _anim: Tween
var _face_anim: Tween
var _last_face := ""

var _blip_player: AudioStreamPlayer
var _blip_stream: AudioStream
var _blip_cache: Dictionary = {}
var _blip_cooldown := 0.0
var _is_protagonist := false
var _blip_last_step := 0
var _rng := RandomNumberGenerator.new()
var _first_room_entry_overlay: ColorRect
var _stage: Node
var _stage_returning := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_stage = DialogueStage.new()
	add_child(_stage)
	get_tree().scene_changed.connect(_watch_scene)
	_trailing_comma = RegEx.new()
	_trailing_comma.compile(",\\s*([}\\]])")
	_default_portrait = _portrait.texture
	_pop = PopEffect.new()
	_text.custom_effects = [_pop]
	_panel.chip_target = _name
	_portrait.resized.connect(_on_portrait_resized)
	_on_portrait_resized()
	_rng.randomize()
	_blip_player = AudioStreamPlayer.new()
	_blip_player.bus = &"SFX"
	_blip_player.volume_db = BLIP_DB
	_blip_player.max_polyphony = 2
	add_child(_blip_player)
	_skip_confirm = ConfirmDialogView.new()
	_skip_confirm.title = COPY.strings["skip_dialogue"]
	_skip_confirm.dialog_text = COPY.strings["skip_dialogue_prompt"]
	_skip_confirm.ok_button_text = COPY.strings["skip_dialogue"]
	_skip_confirm.cancel_button_text = COPY.strings["cancel"]
	_skip_confirm.confirmed.connect(skip)
	add_child(_skip_confirm)
	_watch_scene()

func _speaker_voice(line: Dictionary) -> String:
	var voice := str(line.get("voice", ""))
	if not voice.is_empty():
		return voice
	var who := str(line.get("who", ""))
	if who.is_empty():
		return "none"
	return PROTAGONIST_VOICE if who == PLAYER_NAME else "hero"


## 按说话人和表情选音。旧剧情的显式音色覆盖仍然有效。
func _pick_voice(line: Dictionary, voice: String) -> AudioStream:
	if voice == "none":
		return null
	var tone := str(line.get("tone", ""))
	if tone.is_empty():
		tone = FACE_TONE.get(str(line.get("face", "")), "neutral")
		if tone == "neutral" and ("？" in str(line.get("text", "")) or "?" in str(line.get("text", ""))):
			tone = "question"
	if voice == PROTAGONIST_VOICE:
		return PROTAGONIST_BLIPS.get(tone, PROTAGONIST_BLIPS["neutral"])
	var path := VOICE_DIR % [voice, tone]
	if not _blip_cache.has(path):
		_blip_cache[path] = load(path) if ResourceLoader.exists(path) else null
		if _blip_cache[path] == null and tone != "neutral":
			_blip_cache[path] = _pick_voice({"tone": "neutral"}, voice)
	return _blip_cache[path]

func _blip(ch: String) -> void:
	if _blip_stream == null or ch in SILENT_CHARS:
		return
	if _blip_cooldown > 0.0:
		return
	_blip_cooldown = PROTAGONIST_GAP if _is_protagonist else BLIP_GAP
	var steps := PROTAGONIST_STEPS if _is_protagonist else BLIP_STEPS
	var index := _rng.randi_range(0, steps.size() - 1)
	while steps[index] == _blip_last_step:
		index = (index + 1) % steps.size()
	var step: int = steps[index]
	_blip_last_step = step
	_blip_player.pitch_scale = pow(2.0, step / 12.0) * _rng.randf_range(0.985, 1.015)
	_blip_player.play()

func _on_portrait_resized() -> void:
	var mat := _portrait.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter(&"rect_size", _portrait.size)
	_portrait.pivot_offset = Vector2(_portrait.size.x * 0.5, _portrait.size.y)

func is_open() -> bool:
	return visible or _stage_returning

## 轮询 current_scene：F6 单跑关卡、前端换场都能覆盖（不依赖 scene_changed）。
func _process(delta: float) -> void:
	if visible and not _skip_confirm.visible:
		_time += delta
		if _typing:
			_advance_typing(delta)
		_animate_idle()
	_poll -= delta
	if _poll <= 0.0:
		_poll = 0.2
		_watch_scene()

func _watch_scene() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var path := scene.scene_file_path
	if path.is_empty() or scene.get_instance_id() == _watched_scene_id:
		return
	if _stage.active:
		_stage.reset()
		_finish_close()
	_watched_scene_id = scene.get_instance_id()
	var key := path.get_file().get_basename()
	var story := STORY_DIR + key + ".json"
	if not FileAccess.file_exists(story) or _has_seen_story(story):
		return
	var use_first_room_fade := story == FIRST_ROOM_STORY and not scene.has_meta(&"frontend_entry_reveal")
	if use_first_room_fade:
		_create_first_room_entry_overlay()
	print("[Dialogue] 安排开场: " + story)
	_play_when_settled(story, scene, use_first_room_fade)

func _play_when_settled(story: String, expected_scene: Node, use_first_room_fade: bool) -> void:
	# 黑幕、滑动和走路开场结束后再播放。
	await get_tree().process_frame
	while is_instance_valid(expected_scene) and get_tree().current_scene == expected_scene:
		var frontend := get_tree().get_first_node_in_group("frontend")
		var frontend_busy: bool = frontend != null and (frontend.switching or frontend.intro_locked)
		if (not get_tree().has_group(&"scene_transition") and not get_tree().has_group(&"room_entrance")
				and not frontend_busy and not get_tree().paused):
			if use_first_room_fade:
				await _play_first_room_entry()
			play_file(story)
			return
		await get_tree().process_frame

func _play_first_room_entry() -> void:
	if not is_instance_valid(_first_room_entry_overlay):
		_create_first_room_entry_overlay()
	var overlay := _first_room_entry_overlay

	get_tree().paused = true
	var fade := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	fade.tween_interval(FIRST_ROOM_ENTRY_HOLD)
	fade.tween_property(overlay, "modulate:a", 0.0, FIRST_ROOM_ENTRY_FADE)
	await fade.finished
	overlay.queue_free()
	_first_room_entry_overlay = null
	visible = false
	_panel.visible = true
	get_tree().paused = false

func _create_first_room_entry_overlay() -> void:
	if is_instance_valid(_first_room_entry_overlay):
		return
	# 对话框本身默认隐藏，场景刚切入时就先盖住画面，避免露出第一帧。
	visible = true
	_panel.visible = false
	var overlay := ColorRect.new()
	overlay.color = Color.BLACK
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.z_index = 100
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(overlay)
	_first_room_entry_overlay = overlay

func play_file(path: String) -> void:
	if _has_seen_story(path):
		return
	print("[Dialogue] 播放: " + path)
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_warning("对话文件打不开: " + path)
		return
	var text := f.get_as_text()
	# 容忍手写时多出来的尾逗号（{...},] 这种）
	if _trailing_comma != null:
		text = _trailing_comma.sub(text, "$1", true)
	var json := JSON.new()
	if json.parse(text) != OK:
		push_warning("对话 JSON 语法错误（第 %d 行）: %s" % [json.get_error_line(), json.get_error_message()])
		return
	var data = json.data
	if data is Dictionary and data.get("lines") is Array and not data["lines"].is_empty():
		play(data["lines"])
		_mark_story_seen(path)
	else:
		push_warning("对话文件格式不对（要有 lines 数组）: " + path)

func _has_seen_story(path: String) -> bool:
	var frontend := get_tree().get_first_node_in_group("frontend")
	if frontend != null:
		return frontend.flow.seen_dialogues.has(path)
	var record := _story_store.read_record("progress")
	var seen: Variant = record.data.get("seen_dialogues", [])
	return record.ok and (seen is Array or seen is PackedStringArray) and seen.has(path)

func _mark_story_seen(path: String) -> void:
	var frontend := get_tree().get_first_node_in_group("frontend")
	if frontend != null:
		frontend.flow.seen_dialogues.append(path)
		frontend.save_progress()
		return
	var record := _story_store.read_record("progress")
	if not record.ok:
		return
	var saved: Variant = record.data.get("seen_dialogues", [])
	var seen: Array = Array(saved) if saved is Array or saved is PackedStringArray else []
	seen.append(path)
	record.data["seen_dialogues"] = seen
	if not _story_store.write_record("progress", record.data):
		push_warning("对话已读记录保存失败")

func play(lines: Array) -> void:
	if lines.is_empty():
		return
	var was_open := visible and not _closing
	_lines = lines
	_index = 0
	_closing = false
	_last_face = ""
	visible = true
	add_to_group(GROUP)
	get_tree().root.set_meta(META, true)
	get_tree().paused = true
	_pause_menu(false)
	if not was_open:
		_stage.begin()
	_show_line()
	if not was_open:
		_play_open()

## 开场：框体从中线竖向弹开（带过冲），随后头像框小跳一下
func _play_open() -> void:
	if _anim != null:
		_anim.kill()
	_panel.pivot_offset = _panel.size * 0.5
	_panel.scale = Vector2(0.92, 0.0)
	_panel.modulate.a = 0.0
	_reveal = -8.0  # 等框弹开后再开始出字
	_anim = create_tween().set_parallel(true).set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_anim.tween_property(_panel, "scale", Vector2.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_anim.tween_property(_panel, "modulate:a", 1.0, 0.12)
	if _portrait_frame.visible:
		_face_pop(0.10)

## 收起：先略微拉宽再压扁到中线
func _play_close() -> void:
	_closing = true
	_typing = false
	_blip_player.stop()
	_panel.arrow_visible = false
	if _anim != null:
		_anim.kill()
	_panel.pivot_offset = _panel.size * 0.5
	_anim = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_anim.tween_property(_panel, "scale", Vector2(1.03, 0.0), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	_anim.parallel().tween_property(_panel, "modulate:a", 0.0, 0.16).set_delay(0.06)
	_anim.tween_callback(_close)
	if _stage.active:
		_return_stage()

func _show_line() -> void:
	var line: Dictionary = _lines[_index]
	_name.text = str(line.get("who", ""))
	_name.visible = not _name.text.is_empty()
	_apply_portrait(line)
	_stage.apply_line(line)
	var voice := _speaker_voice(line)
	_is_protagonist = voice == PROTAGONIST_VOICE
	_blip_stream = _pick_voice(line, voice)
	_blip_player.stop()
	_blip_player.stream = _blip_stream
	_blip_cooldown = 0.0
	_text.visible_characters = -1
	_text.text = "[dpop]" + str(line.get("text", "")) + "[/dpop]"
	_parsed = _text.get_parsed_text()
	_total = _parsed.length()
	_reveal = minf(_reveal, 0.0) if _index == 0 else 0.0
	_last_char = -1
	_hold = 0.0
	_pop.reveal = _reveal
	_typing = true
	_hint.visible = false
	_panel.arrow_visible = false

## 逐字推进 + 标点停顿
func _advance_typing(delta: float) -> void:
	_blip_cooldown = maxf(0.0, _blip_cooldown - delta)
	if _hold > 0.0:
		_hold -= delta
	else:
		_reveal += delta * CPS
		var idx := int(floor(_reveal))
		while _last_char < idx and _last_char < _total - 1:
			_last_char += 1
			if _last_char < 0:
				continue
			var ch := _parsed[_last_char]
			_blip(ch)
			var next_is_punct := _last_char + 1 < _total and (_parsed[_last_char + 1] in LONG_PUNCT or _parsed[_last_char + 1] in SHORT_PUNCT)
			if next_is_punct:
				continue  # 连续标点只在最后一个后停
			if ch in LONG_PUNCT:
				_hold = PAUSE_LONG
			elif ch in SHORT_PUNCT:
				_hold = PAUSE_SHORT
			if _hold > 0.0:
				_reveal = float(_last_char) + 1.0
				break
	_pop.reveal = _reveal
	if _reveal >= float(_total) + PopEffect.SPAN:
		_finish_typing()

## 每帧的小动作：说话时头像按格上下跳，继续箭头两档跳动
func _animate_idle() -> void:
	var mat := _portrait.material as ShaderMaterial
	if mat != null:
		var talking := _typing and _hold <= 0.0 and _reveal > 0.0 and _name.visible
		mat.set_shader_parameter(&"bob", 1.0 if talking and int(_time * 8.0) % 2 == 0 else 0.0)
	_panel.arrow_bounce = 1 if int(_time * 3.0) % 2 == 0 else 0
	_panel.queue_redraw()

## 每句按 face / portrait 换头像；旁白且没指定头像时整块隐藏。
func _apply_portrait(line: Dictionary) -> void:
	var path := ""
	if line.has("portrait") and not str(line["portrait"]).is_empty():
		path = str(line["portrait"])
	elif line.has("face") and not str(line["face"]).is_empty():
		path = PORTRAIT_DIR + str(line["face"]) + ".png"
	var speaking := not _name.text.is_empty()
	var portrait_was_visible := _portrait_frame.visible
	_portrait_frame.visible = speaking or not path.is_empty()
	if not _portrait_frame.visible:
		_reset_portrait_motion()
		return
	var key := str(line.get("who", "")) + "|" + path
	var pop := not _last_face.is_empty() and (key != _last_face or not portrait_was_visible)
	_last_face = key
	if path.is_empty():
		_portrait.texture = _default_portrait
	elif ResourceLoader.exists(path):
		_portrait.texture = load(path)
	else:
		if not _warned.has(path):
			_warned[path] = true
			push_warning("[Dialogue] 找不到头像: " + path)
		_portrait.texture = _default_portrait
	if pop:
		_face_pop()

## 开场或换脸时播放立绘回弹。
func _face_pop(delay := 0.0) -> void:
	_reset_portrait_motion()
	var compressed := Vector2(1.08, 0.9)
	_portrait.scale = compressed
	_face_anim = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_face_anim.tween_property(_portrait, "scale", Vector2.ONE, 0.22).from(compressed) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(delay)

func _reset_portrait_motion() -> void:
	if _face_anim != null:
		_face_anim.kill()
		_face_anim = null
	_portrait.scale = Vector2.ONE
	var mat := _portrait.material as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter(&"bob", 0.0)

func _finish_typing() -> void:
	_typing = false
	_hold = 0.0
	_reveal = float(_total) + PopEffect.SPAN
	_pop.reveal = 1.0e9
	_hint.visible = true
	_panel.arrow_visible = true
	_time = 0.0

func _input(event: InputEvent) -> void:
	if visible and not _closing and not _skip_confirm.visible and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		var frontend := get_tree().get_first_node_in_group("frontend")
		_skip_confirm.reduced_motion = frontend != null and frontend.settings.reduced_motion
		_blip_player.stop()
		_skip_confirm.popup_centered()

func _unhandled_input(event: InputEvent) -> void:
	if _skip_confirm.visible:
		get_viewport().set_input_as_handled()
		return
	if not visible or _closing:
		if visible:
			get_viewport().set_input_as_handled()
		return
	var advance := event.is_action_pressed("ui_accept")
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		advance = true
	if not advance:
		return
	get_viewport().set_input_as_handled()
	if _typing:
		_blip_player.stop()
		_finish_typing()
		return
	_index += 1
	if _index >= _lines.size():
		_play_close()
	else:
		_show_line()

func skip() -> void:
	if not visible:
		return
	if _anim != null:
		_anim.kill()
	_blip_player.stop()
	_typing = false
	_close()

func _close() -> void:
	_reset_portrait_motion()
	if _stage.active:
		_skip_confirm.hide()
		_closing = true
		_typing = false
		visible = false
		_blip_player.stop()
		_return_stage()
		return
	_finish_close()

func _return_stage() -> void:
	if _stage_returning:
		return
	_stage_returning = true
	var returning: Tween = _stage.finish()
	returning.finished.connect(func():
		_stage.reset()
		_finish_close()
	, CONNECT_ONE_SHOT)

func _finish_close() -> void:
	_stage_returning = false
	_reset_portrait_motion()
	_skip_confirm.hide()
	_closing = false
	_panel.scale = Vector2.ONE
	_panel.modulate.a = 1.0
	visible = false
	remove_from_group(GROUP)
	get_tree().root.set_meta(META, false)
	get_tree().paused = false
	_pause_menu(true)

func _pause_menu(on: bool) -> void:
	var pm := get_node_or_null("/root/PauseMenu")
	if pm != null:
		pm.set_process_unhandled_input(on)
