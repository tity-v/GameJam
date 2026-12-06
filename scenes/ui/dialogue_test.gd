extends Node
## 按 F6 单独跑这个场景，就能看到对话框（不经过任何关卡）

func _ready() -> void:
	Dialogue.play([
		{"who": "回声", "text": "……又回到这间屋子了。"},
		{"who": "回声", "text": "死过一次的地方，会留下一个『我』。"},
		{"who": "", "text": "（空格继续）"},
	])
