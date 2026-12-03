@tool
extends "res://scripts/room_controller.gd"

const Config = preload("res://graybox/db/editor.tres")
const FOLIAGE_SWAY_SCRIPT = preload("res://scenes/levels/background_props/foliage_sway.gd")

@export var spawn_point: Marker2D
@export var player: CharacterBody2D

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	if spawn_point != null and spawn_point.is_in_group("respawn_point") and player != null:
		player.set("respawn_position", spawn_point.global_position)
		player.call("reset_to_spawn")
	super._ready()
	var markers := Node2D.new()
	markers.set_script(preload("res://graybox/view/link_markers.gd"))
	markers.add_to_group("pause_keep_color")
	add_child(markers)
	_ensure_foliage_sway()
	# 章节氛围层（调色/柔光/暗角/纸纹 + 漂浮微粒），按场景路径自动选章。
	var atmosphere := Node2D.new()
	atmosphere.name = "Atmosphere"
	atmosphere.set_script(preload("res://scenes/levels/atmosphere/atmosphere.gd"))
	add_child(atmosphere)


func _detect_chapter_index() -> int:
	var source_tag := (scene_file_path + " " + str(name)).to_lower()
	for idx in range(4):
		var token := "chapter_0%d" % (idx + 1)
		var alt_token := "chapter0%d" % (idx + 1)
		if source_tag.contains(token) or source_tag.contains(alt_token):
			return idx
	var masonry := get_node_or_null("World/MasonryDetails")
	if masonry != null and masonry.get("chapter") is int:
		return clampi(int(masonry.get("chapter")), 0, 3)
	return -1


func _ensure_foliage_sway() -> void:
	var ch := _detect_chapter_index()
	if ch < 0:
		return
	var world := get_node_or_null("World")
	if world != null and world.get_node_or_null("FoliageSway") == null:
		var foliage := Node2D.new()
		foliage.name = "FoliageSway"
		foliage.set_script(FOLIAGE_SWAY_SCRIPT)
		foliage.set("chapter", ch)
		world.add_child(foliage)


func _get_configuration_warnings() -> PackedStringArray:
	var warnings := PackedStringArray()
	if spawn_point == null or not spawn_point.is_in_group("respawn_point"):
		warnings.append(Config.spawn_warning)
	if player == null:
		warnings.append(Config.player_warning)
	return warnings
