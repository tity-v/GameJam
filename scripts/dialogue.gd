extends CanvasLayer
## 对话系统（autoload 名 Dialogue）。
##
## 一行台词的字段：
##   who      说话人（留空 = 旁白，不显示名字、默认不显示头像）
##   text     正文，支持 BBCode（[b] [color=#ffcc66] [font_size=24] …）
##   face     头像简写：assets/actors/office_character/portraits/<face>.png
##   portrait 头像完整路径（优先级高于 face）
##
## 开场自动播：assets/story/<房间文件名>.json 存在就播，进一次播一次。

const STORY_DIR := "res://assets/story/"
const PORTRAIT_DIR := "res://assets/actors/office_character/portraits/"
const GROUP := &"dialogue_blocking"
const META := &"dialogue_active"

@onready var _name: Label = $Panel/Margin/HBox/VBox/Name
@onready var _text: RichTextLabel = $Panel/Margin/HBox/VBox/Text
@onready var _hint: Label = $Panel/Margin/HBox/VBox/Hint
@onready var _portrait: TextureRect = $Panel/Margin/HBox/PortraitFrame/Portrait
@onready var _portrait_frame: PanelContainer = $Panel/Margin/HBox/PortraitFrame

var _lines: Array = []
var _index := 0
var _typing := false
var _watched_path := ""
var _poll := 0.0
var _trailing_comma: RegEx
var _default_portrait: Texture2D
var _warned: Dictionary = {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_trailing_comma = RegEx.new()
	_trailing_comma.compile(",\\s*([}\\]])")
	_default_portrait = _portrait.texture

func is_open() -> bool:
	return visible

## 轮询 current_scene：F6 单跑关卡、前端换场都能覆盖（不依赖 scene_changed）。
func _process(delta: float) -> void:
	if visible and _typing:
		_text.visible_characters += maxi(1, int(delta * 40.0))
		if _text.visible_characters >= _text.get_total_character_count():
			_finish_typing()
	_poll -= delta
	if _poll <= 0.0:
		_poll = 0.2
		_watch_scene()

func _watch_scene() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var path := scene.scene_file_path
	if path.is_empty() or path == _watched_path:
		return
	_watched_path = path
	var key := path.get_file().get_basename()
	var story := STORY_DIR + key + ".json"
	if not FileAccess.file_exists(story):
		return
	print("[Dialogue] 安排开场: " + story)
	_play_when_settled(story, path)

func _play_when_settled(story: String, path: String) -> void:
	# 等换场动画（0.24s 滑入 / 0.1s 黑入）走完
	await get_tree().create_timer(0.45).timeout
	var scene := get_tree().current_scene
	if scene == null or scene.scene_file_path != path:
		return
	play_file(story)

func play_file(path: String) -> void:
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
	if data is Dictionary and data.get("lines") is Array:
		play(data["lines"])
	else:
		push_warning("对话文件格式不对（要有 lines 数组）: " + path)

func play(lines: Array) -> void:
	if lines.is_empty():
		return
	_lines = lines
	_index = 0
	visible = true
	add_to_group(GROUP)
	get_tree().root.set_meta(META, true)
	get_tree().paused = true
	_pause_menu(false)
	_show_line()

func _show_line() -> void:
	var line: Dictionary = _lines[_index]
	_name.text = str(line.get("who", ""))
	_name.visible = not _name.text.is_empty()
	_apply_portrait(line)
	_text.text = str(line.get("text", ""))
	_text.visible_characters = 0
	_typing = true
	_hint.visible = false

## 每句按 face / portrait 换头像；旁白且没指定头像时整块隐藏。
func _apply_portrait(line: Dictionary) -> void:
	var path := ""
	if line.has("portrait") and not str(line["portrait"]).is_empty():
		path = str(line["portrait"])
	elif line.has("face") and not str(line["face"]).is_empty():
		path = PORTRAIT_DIR + str(line["face"]) + ".png"
	var speaking := not _name.text.is_empty()
	_portrait_frame.visible = speaking or not path.is_empty()
	if not _portrait_frame.visible:
		return
	if path.is_empty():
		_portrait.texture = _default_portrait
		return
	if ResourceLoader.exists(path):
		_portrait.texture = load(path)
	else:
		if not _warned.has(path):
			_warned[path] = true
			push_warning("[Dialogue] 找不到头像: " + path)
		_portrait.texture = _default_portrait

func _finish_typing() -> void:
	_typing = false
	_text.visible_characters = -1
	_hint.visible = true

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	var advance := event.is_action_pressed("ui_accept") or event.is_action_pressed("pause")
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		advance = true
	if not advance:
		return
	get_viewport().set_input_as_handled()
	if _typing:
		_finish_typing()
		return
	_index += 1
	if _index >= _lines.size():
		_close()
	else:
		_show_line()

func _close() -> void:
	visible = false
	remove_from_group(GROUP)
	get_tree().root.set_meta(META, false)
	get_tree().paused = false
	_pause_menu(true)

func _pause_menu(on: bool) -> void:
	var pm := get_node_or_null("/root/PauseMenu")
	if pm != null:
		pm.set_process_unhandled_input(on)
