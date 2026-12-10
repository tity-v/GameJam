extends CanvasLayer
## 先留时间看结局图，再在画面下方淡入制作名单与退出提示。

const REVEAL_TIME := 2.8
const MUSIC_BANK = preload("res://assets/audio/music/music_bank.tres")
const SCROLL_SPEED := 28.0
const TEAM := "策划　tity、郦道元\n程序　懒虫 Eternity\n游戏设计　tity\n关卡设计　懒虫 Eternity、郦道元\n美术　mintio\n剧情 / 文案　mintio"
const SOUND := [
	"Mixkit Sound Effects — Mixkit Sound Effects Free License\nhttps://mixkit.co/license/",
	"终局风声 · Wind blowing ambience — Mixkit（2658，剪辑并循环）",
	"SFXMint · 草地与树叶脚步 — CC0 1.0\nhttps://sfxmint.com/sounds/footsteps-grass-08\nhttps://sfxmint.com/sounds/leaves-rustling-20",
	"Fantozzi’s Footsteps — Fantozzi / OpenGameArt.org / CC0\n沙地脚步柔化版\nhttps://opengameart.org/content/fantozzis-footsteps-grasssand-stone",
	"章节环境音 · Freesound — CC0 1.0（剪辑、滤波及循环）\nBirds singing, Dawn chorus — SamsterBirdies · #578523\nStereo White Noise — AudioLab.tools · #882003\nCassette Tape Hiss — Robo9418 · #871027\nDry Grasses in Wind — flumpytripod · #845415",
]
const FONTS := "Fusion Pixel Font、Noto Sans SC\nSIL Open Font License 1.1"

@onready var _cg: TextureRect = $Root/Cg
@onready var _overlay: Control = $Root/Overlay
@onready var _clip: Control = $Root/Overlay/CreditsWindow
@onready var _credits: RichTextLabel = $Root/Overlay/CreditsWindow/Credits

var _mat: ShaderMaterial
var _can_dismiss := false
var _credits_tween: Tween

func _ready() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	_mat = _cg.material as ShaderMaterial
	var credits := "[center][font_size=24]制作名单[/font_size]\n\n%s\n\n\n" % TEAM
	credits += "[font_size=24]音乐版权[/font_size]\n\n%s\n\n\n" % "\n\n".join(MUSIC_BANK.credits)
	credits += "CC BY 4.0 许可文本 · https://creativecommons.org/licenses/by/4.0/\n\n\n"
	credits += "[font_size=24]音效与环境声[/font_size]\n\n%s\n\n\n" % "\n\n".join(SOUND)
	credits += "[font_size=24]字体与许可[/font_size]\n\n%s\n\n\n感谢你走到这里[/center]" % FONTS
	_credits.text = credits

func show_cg() -> void:
	_can_dismiss = false
	add_to_group(&"ending_cg_active")
	visible = true
	_overlay.hide()
	_overlay.modulate.a = 0.0
	var reveal := create_tween().set_parallel(true)
	if _mat != null:
		_mat.set_shader_parameter("blur_uv", 0.012)
		_mat.set_shader_parameter("fade", 0.0)
		reveal.tween_method(func(v: float): _mat.set_shader_parameter("blur_uv", v), 0.012, 0.0, REVEAL_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		reveal.tween_method(func(v: float): _mat.set_shader_parameter("fade", v), 0.0, 1.0, 2.2)
	reveal.tween_callback(_show_credits).set_delay(REVEAL_TIME)

func _show_credits() -> void:
	_overlay.show()
	_can_dismiss = true
	create_tween().tween_property(_overlay, "modulate:a", 1.0, 0.4)
	var start_y := _clip.size.y * 0.60
	var end_y := -float(_credits.get_content_height())
	_credits.position.y = start_y
	_credits_tween = create_tween().set_loops()
	_credits_tween.tween_property(_credits, "position:y", end_y, (start_y - end_y) / SCROLL_SPEED).from(start_y)
	_credits_tween.tween_interval(1.0)

func _input(event: InputEvent) -> void:
	if not visible:
		return
	var pressed := event.is_action_pressed("ui_accept") or event.is_action_pressed("pause")
	if event is InputEventKey:
		pressed = event.pressed and not event.echo
	elif event is InputEventMouseButton:
		pressed = event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	elif event is InputEventJoypadButton:
		pressed = event.pressed
	if not pressed:
		return
	get_viewport().set_input_as_handled()
	if _can_dismiss:
		_close_cg()

func _close_cg() -> void:
	if _credits_tween != null:
		_credits_tween.kill()
	visible = false
	remove_from_group(&"ending_cg_active")
