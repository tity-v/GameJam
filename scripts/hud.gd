extends Control
## 屏幕右上角无框极简虚影图标与轻提示（autoload：Hud）。

const FLASH_DURATION := 1.5
const ECHO_ICON = preload("res://assets/actors/office_character/idle.png")

var _flash_time := 0.0
var _echo_total := -1
var _echo_max := 5
var _icons: Array[TextureRect] = []

@onready var _count: Label = $Count
@onready var _flash: Label = $Flash


func _ready() -> void:
	add_to_group("hud")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_flash.modulate.a = 0.0
	$BarBg.hide()
	$Hints.hide()
	_count.hide()
	_flash.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_flash.position = Vector2(get_viewport_rect().size.x - 360, 68)
	var icons := HBoxContainer.new()
	icons.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	icons.offset_left = -190
	icons.offset_top = 25
	icons.offset_right = -28
	icons.offset_bottom = 59
	icons.add_theme_constant_override("separation", 7)
	add_child(icons)
	for index in _echo_max:
		var icon := TextureRect.new()
		icon.texture = ECHO_ICON
		icon.custom_minimum_size = Vector2(25, 28)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icons.add_child(icon)
		_icons.append(icon)
	update_icons(0)


func _process(delta: float) -> void:
	if _flash_time > 0.0:
		_flash_time = maxf(0.0, _flash_time - delta)
		var t := 1.0 - _flash_time / FLASH_DURATION
		_flash.modulate.a = 1.0 - clampf((t - 0.6) / 0.4, 0.0, 1.0)

	var total := _count_echoes()
	if total != _echo_total:
		_echo_total = total
		update_icons(total)


func update_icons(total: int) -> void:
	for index in _icons.size():
		_icons[index].modulate = Color(0.57, 0.79, 0.76, 0.85) if index < total else Color(0.58, 0.65, 0.67, 0.22)


## 保持原有无框纯文字淡出提示（供 R 复位与第三章光感应器引导使用）。
func flash(text: String) -> void:
	_flash.text = text
	_flash_time = FLASH_DURATION
	_flash.modulate.a = 1.0


func _count_echoes() -> int:
	var em := get_tree().get_first_node_in_group("echo_manager")
	if em == null or not em.has_method("echo_count"):
		return 0
	if em.has_method("max_echoes"):
		_echo_max = int(em.max_echoes())
	return int(em.echo_count())
