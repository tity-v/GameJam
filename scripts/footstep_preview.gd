extends Control

const RUSTLE_WALK := {
	"草地沙沙 · 连续走路": preload("res://assets/audio/game/footsteps/rustle_walk/grass_steady_walk_cc0.wav"),
	"落叶沙沙 · 连续走路": preload("res://assets/audio/game/footsteps/rustle_walk/leaves_sneaking_walk_cc0.wav"),
}

var player: AudioStreamPlayer
var volume_db := -6.0
var play_buttons: Array[Button] = []
var is_playing := false

func _ready() -> void:
	player = AudioStreamPlayer.new()
	player.bus = "SFX"
	add_child(player)

	var background := ColorRect.new()
	background.color = Color("#10151d")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	move_child(background, 0)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 80)
	margin.add_theme_constant_override("margin_top", 56)
	margin.add_theme_constant_override("margin_right", 80)
	margin.add_theme_constant_override("margin_bottom", 56)
	add_child(margin)

	var panel := PanelContainer.new()
	margin.add_child(panel)

	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 14)
	panel.add_child(content)

	var title := Label.new()
	title.text = "脚步音效试听 · 沙沙声版"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	content.add_child(title)

	var hint := Label.new()
	hint.text = "这版重点是连续的草叶/落叶摩擦声，不再用单个硬地脚步拼接。"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(hint)

	for surface in RUSTLE_WALK:
		var button := Button.new()
		button.text = "播放　" + surface
		button.custom_minimum_size = Vector2(0, 58)
		button.pressed.connect(_play_stream.bind(surface, RUSTLE_WALK[surface]))
		content.add_child(button)
		play_buttons.append(button)

	var compare_button := Button.new()
	compare_button.text = "连续试听：草地沙沙 → 落叶沙沙"
	compare_button.custom_minimum_size = Vector2(0, 58)
	compare_button.pressed.connect(_play_compare)
	content.add_child(compare_button)
	play_buttons.append(compare_button)

	var volume_label := Label.new()
	volume_label.text = "试听音量"
	content.add_child(volume_label)

	var volume_slider := HSlider.new()
	volume_slider.min_value = -24.0
	volume_slider.max_value = 0.0
	volume_slider.step = 1.0
	volume_slider.value = volume_db
	volume_slider.value_changed.connect(_set_volume)
	content.add_child(volume_slider)

	var footer := Label.new()
	footer.text = "素材：SFXMint · CC0 · 草地连续走路 / 落叶连续走路"
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.modulate = Color("#9ca8b8")
	content.add_child(footer)

	call_deferred("_play_stream", "草地沙沙 · 连续走路", RUSTLE_WALK["草地沙沙 · 连续走路"])

func _play_stream(_label: String, stream: AudioStream) -> void:
	if is_playing:
		return
	is_playing = true
	_set_buttons_disabled(true)
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = 1.0
	player.play()
	await player.finished
	_set_buttons_disabled(false)
	is_playing = false

func _play_compare() -> void:
	if is_playing:
		return
	is_playing = true
	_set_buttons_disabled(true)
	for stream in RUSTLE_WALK.values():
		player.stream = stream
		player.volume_db = volume_db
		player.pitch_scale = 1.0
		player.play()
		await player.finished
		await get_tree().create_timer(0.35).timeout
	_set_buttons_disabled(false)
	is_playing = false

func _set_buttons_disabled(disabled: bool) -> void:
	for button in play_buttons:
		button.disabled = disabled

func _set_volume(value: float) -> void:
	volume_db = value
