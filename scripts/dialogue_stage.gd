extends Node
## 对话的实机镜头和角色表情，关卡物理继续由对话暂停。

const CharacterPortrait = preload("res://scripts/character_portrait.gd")
const FINAL_ROOM := "res://scenes/levels/epilogue/final_stairs.tscn"
const POSES := {
	"sidelong": preload("res://assets/actors/office_character/dialogue_poses/neutral.png"),
	"thinking": preload("res://assets/actors/office_character/dialogue_poses/thinking.png"),
	"question": preload("res://assets/actors/office_character/dialogue_poses/question.png"),
	"ponder": preload("res://assets/actors/office_character/dialogue_poses/ponder.png"),
	"puzzled": preload("res://assets/actors/office_character/dialogue_poses/ponder.png"),
	"closed": preload("res://assets/actors/office_character/idle_02.png"),
	"uneasy": preload("res://assets/actors/office_character/dialogue_poses/uneasy.png"),
	"angry": preload("res://assets/actors/office_character/dialogue_poses/angry.png"),
	"surprised": preload("res://assets/actors/office_character/dialogue_poses/surprised.png"),
}
var active := false
var _sprite: CharacterPortrait
var _camera: Camera2D
var _camera_zoom := Vector2.ONE
var _camera_offset := Vector2.ZERO
var _camera_center := Vector2.ZERO
var _focus_center := Vector2.ZERO
var _focus_zoom := Vector2.ONE
var _camera_smoothing := false
var _sprite_state := {}
var _motion: Tween

func _ready() -> void:
	set_process(false)

func _process(delta: float) -> void:
	if is_instance_valid(_sprite):
		_sprite.advance_idle(delta)

func begin() -> void:
	var room := get_tree().current_scene
	if room == null:
		return
	var scene_name := room.scene_file_path.get_file()
	var main_chapter := scene_name.begins_with("chapter_") and scene_name.get_slice("_", 1) in ["01", "02", "03", "04"]
	if not main_chapter and room.scene_file_path != FINAL_ROOM:
		return
	var actor := room.get_node_or_null("Player") as Node2D
	if actor == null:
		return
	_sprite = actor.get_node_or_null("Sprite") as CharacterPortrait
	_camera = get_viewport().get_camera_2d()
	if _sprite == null or _camera == null:
		return
	active = true
	_sprite_state = {"texture": _sprite.texture, "position": _sprite.position,
		"scale": _sprite.scale, "flip_h": _sprite.flip_h}
	_camera_zoom = _camera.zoom
	_camera_offset = _camera.offset
	_camera_center = _camera.get_screen_center_position()
	_camera_smoothing = _camera.position_smoothing_enabled
	_camera.position_smoothing_enabled = false
	var focus := actor.global_position + Vector2(11.0, 18.0)
	var frontend := get_tree().get_first_node_in_group("frontend")
	var reduced: bool = frontend != null and frontend.settings.reduced_motion
	_focus_zoom = _camera_zoom * (1.08 if reduced else 1.75)
	var original_half := get_viewport().get_visible_rect().size / _camera_zoom * 0.5
	var focused_half := get_viewport().get_visible_rect().size / _focus_zoom * 0.5
	var margin := original_half - focused_half
	var actor_margin := (focused_half - Vector2(36.0, 42.0)).max(Vector2.ZERO)
	var framed := _camera_center.lerp(focus, 0.38).clamp(focus - actor_margin, focus + actor_margin)
	_focus_center = framed.clamp(_camera_center - margin, _camera_center + margin)
	_motion = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_motion.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var duration := 0.22 if reduced else 0.65
	_motion.tween_method(_frame_camera, 0.0, 1.0, duration)
	show_pose("neutral")

func _frame_camera(blend: float) -> void:
	if not is_instance_valid(_camera):
		return
	_camera.zoom = _camera_zoom.lerp(_focus_zoom, blend)
	var original_half := get_viewport().get_visible_rect().size / _camera_zoom * 0.5
	var current_half := get_viewport().get_visible_rect().size / _camera.zoom * 0.5
	var margin := original_half - current_half
	var center := _camera_center.lerp(_focus_center, blend).clamp(
		_camera_center - margin, _camera_center + margin)
	# 引擎会随缩放重新夹取相机边界，先取实际中心再校正焦点。
	_camera.offset = _camera_offset
	_camera.force_update_scroll()
	_camera.offset += center - _camera.get_screen_center_position()
	_camera.force_update_scroll()

func apply_line(line: Dictionary) -> void:
	if not active or not is_instance_valid(_sprite):
		return
	show_pose(str(line.get("stage_pose", "neutral")))

func show_pose(pose: String) -> void:
	var texture: Texture2D = POSES.get(pose)
	set_process(texture == null)
	if texture == null:
		_sprite.advance_idle(0.0)
		return
	_sprite.texture = texture
	# 所有原图均为 480 方图，以脚底和身体中心对齐，符号不参与角色缩放。
	var ratio := 48.0 / 420.0
	_sprite.scale = Vector2.ONE * ratio
	var center := 260.0 if _sprite.flip_h else 220.0
	_sprite.position = Vector2(11.0 - center * ratio, 44.0 - 480.0 * ratio)

func finish() -> Tween:
	if not active:
		return null
	if _motion != null:
		_motion.kill()
	_motion = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_motion.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if is_instance_valid(_camera):
		var blend := clampf((_camera.zoom.x - _camera_zoom.x) / (_focus_zoom.x - _camera_zoom.x), 0.0, 1.0)
		_motion.tween_method(_frame_camera, blend, 0.0, 0.45)
	else:
		_motion.tween_interval(0.01)
	return _motion

func reset() -> void:
	set_process(false)
	if _motion != null:
		_motion.kill()
	_motion = null
	if not active:
		return
	if is_instance_valid(_camera):
		_camera.zoom = _camera_zoom
		_camera.offset = _camera_offset
		_camera.position_smoothing_enabled = _camera_smoothing
		_camera.reset_smoothing()
	if is_instance_valid(_sprite):
		_sprite.texture = _sprite_state.texture
		_sprite.position = _sprite_state.position
		_sprite.scale = _sprite_state.scale
		_sprite.flip_h = _sprite_state.flip_h
	active = false
