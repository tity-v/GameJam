@tool
extends "res://scripts/pressure_plate.gd"
@export var accepts_boxes := true

func _is_pressed(area: Rect2) -> bool:
	if accepts_boxes:
		for box in get_tree().get_nodes_in_group("graybox_box"):
			if box.is_queued_for_deletion():
				continue
			var body: Rect2 = box.global_transform * Rect2(-box.box_size / 2, box.box_size)
			if _base_touches_plate(body, area):
				return true
	return super._is_pressed(area)
