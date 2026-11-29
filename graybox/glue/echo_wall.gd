@tool
extends StaticBody2D
## 左上对齐 TileMap。碰撞层只对实体角色和实体组件生效。
@export var cells := Vector2i.ONE:
	set(value):
		cells = value.max(Vector2i.ONE)
		if is_node_ready(): resize()

func _ready() -> void:
	resize()

func resize() -> void:
	var size := Vector2(cells) * 32
	$Collision.shape.size = size
	$Collision.position = size / 2
	var view := get_node_or_null("View") as CanvasItem
	if view != null:
		view.queue_redraw()
