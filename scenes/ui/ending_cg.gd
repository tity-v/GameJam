extends CanvasLayer
## 终章 CG：从模糊 + 透明渐变到清晰，按任意键收起、露出原来的结算面板。

@onready var _hint: Label = $Root/Hint
@onready var _cg: TextureRect = $Root/Cg

var _mat: ShaderMaterial
var _tween: Tween

var _shown := false

func _ready() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	_mat = _cg.material as ShaderMaterial

func _process(_delta: float) -> void:
	if _shown:
		return
	var lvl := get_parent()
	if lvl != null and lvl.get("won") == true:
		_shown = true
		show_cg()

func show_cg() -> void:
	visible = true
	if _mat != null:
		_mat.set_shader_parameter("blur_uv", 0.012)
		_mat.set_shader_parameter("fade", 0.0)
		if _tween != null:
			_tween.kill()
		_tween = create_tween().set_parallel(true)
		_tween.tween_method(func(v: float): _mat.set_shader_parameter("blur_uv", v), 0.012, 0.0, 3.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		_tween.tween_method(func(v: float): _mat.set_shader_parameter("fade", v), 0.0, 1.0, 2.2)
	_hint.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_hint, "modulate:a", 1.0, 0.6).set_delay(3.4)

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	var pressed := event.is_action_pressed("ui_accept") or event.is_action_pressed("pause")
	if event is InputEventMouseButton and event.pressed:
		pressed = true
	if not pressed:
		return
	get_viewport().set_input_as_handled()
	visible = false
