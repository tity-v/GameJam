extends RefCounted
## 统一第 4 章路牌字体，并为前景实体砖设置落日着色参数。

const UI_FONT := preload("res://frontend/db/ui_font.tres")


static func apply(room: Node) -> void:
	if room == null or room.get_meta(&"ch4_runtime_polish_applied", false):
		return
	var world := room.get_node_or_null("World") as TileMapLayer
	if world == null:
		return
	room.set_meta(&"ch4_runtime_polish_applied", true)

	var room_num := _room_number(room.scene_file_path)
	var sunset_val := clampf(0.45 + float(maxi(0, room_num - 1)) * 0.11, 0.45, 0.90)

	_unify_labels(room)

	if world.material is ShaderMaterial:
		var wm := (world.material as ShaderMaterial).duplicate() as ShaderMaterial
		wm.set_shader_parameter("night", true)
		wm.set_shader_parameter("sunset", sunset_val)
		wm.set_shader_parameter("trim_depth", 0.0)
		wm.set_shader_parameter("chapter_style", 3)
		world.material = wm


static func _room_number(path: String) -> int:
	var re := RegEx.create_from_string("room_0(\\d)")
	var m := re.search(path)
	return int(m.get_string(1)) if m != null else 1


static func _unify_labels(node: Node) -> void:
	if node is Label:
		var lbl := node as Label
		var is_mech_sign := lbl.get_parent() != null and lbl.get_parent().name == "Mechanisms"
		if is_mech_sign or lbl.has_theme_font_override("font"):
			lbl.add_theme_font_override("font", UI_FONT)
			lbl.add_theme_font_size_override("font_size", 12)
			lbl.add_theme_color_override("font_outline_color", Color(0.06, 0.05, 0.10, 0.90))
			lbl.add_theme_constant_override("outline_size", 2)
			lbl.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for child in node.get_children():
		_unify_labels(child)
