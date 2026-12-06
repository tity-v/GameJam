extends Area2D
## 走到这里就播一段对话。挂在关卡里，Story 填 assets/story/ 下的 json。
## 注意：Area2D 的 Collision → Mask 必须勾上 Player（第 2 层），否则检测不到主角。

@export_file("*.json") var story := ""
@export var once := true

var _fired := false

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node2D) -> void:
	if _fired and once:
		return
	if not body.is_in_group("player"):
		return
	if story.is_empty():
		push_warning("[DialogueTrigger] 没填 Story 路径")
		return
	if Dialogue.is_open():
		return
	_fired = true
	Dialogue.play_file(story)
