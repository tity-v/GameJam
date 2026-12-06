@tool
extends Node2D
## 手电筒视图：负责拾取、交接、掉落与复位时的视觉插值。

const Bounds = preload("res://scripts/actor_bounds.gd")

var _t := 0.0
var _initialized := false
var _vis_pos := Vector2.ZERO
var _vis_rot := 0.10
var _vis_scale := Vector2.ONE
var _vis_side := 1.0
var _prev_carrier: Node2D = null
var _prev_parent_pos := Vector2.ZERO
var _was_on_floor := true

var _glide_active := false
var _glide_t := 0.0
var _glide_dur := 0.22
var _glide_from := Vector2.ZERO
var _glide_arc := 14.0
var _catch_flash := 0.0
var _trail: Array[Vector2] = []


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	var p := get_parent() as Node2D
	if p != null:
		_vis_pos = p.global_position + Vector2(0.0, -6.0)
		_prev_parent_pos = p.global_position
		_initialized = true


func _carrier_hand_target(carrier: Node2D) -> Vector2:
	var portrait := carrier.get_node_or_null("Sprite") as Sprite2D
	if portrait == null:
		portrait = carrier.get_node_or_null("Body") as Sprite2D
	var side := -1.0 if (portrait != null and portrait.flip_h) else 1.0
	_vis_side = side
	var center := Bounds.rect(carrier).get_center()
	var walk_bob := 0.0
	var motion_body: CharacterBody2D = carrier as CharacterBody2D
	if motion_body == null and carrier.has_method("animation_motor"):
		motion_body = carrier.call("animation_motor") as CharacterBody2D
	if motion_body != null:
		var spd := absf(motion_body.velocity.x)
		if spd > 12.0:
			walk_bob = sin(_t * 11.0) * 1.1
	return center + Vector2(side * 7.0, 7.0 + walk_bob)


func _process(delta: float) -> void:
	_t += delta
	var parent := get_parent() as CharacterBody2D
	if parent == null:
		return
	if Engine.is_editor_hint():
		z_index = 0
		queue_redraw()
		return

	if not _initialized:
		_vis_pos = parent.global_position + Vector2(0.0, -6.0)
		_prev_parent_pos = parent.global_position
		_was_on_floor = parent.is_on_floor()
		_initialized = true

	var carrier: Node2D = parent.carrier if is_instance_valid(parent.carrier) else null
	z_index = 2 if carrier != null else 0

	var target_pos: Vector2
	var target_rot: float
	if carrier != null:
		target_pos = _carrier_hand_target(carrier)
		target_rot = _vis_side * -0.05
	else:
		target_pos = parent.global_position + Vector2(0.0, -6.0)
		target_rot = 0.08 if parent.is_on_floor() else clampf(parent.velocity.y * 0.00055 + parent.velocity.x * 0.0012, -0.45, 0.45)

	var jumped_far := parent.global_position.distance_to(_prev_parent_pos) > 48.0
	if carrier != _prev_carrier:
		if carrier != null:
			_glide_active = true
			_glide_t = 0.0
			_glide_dur = 0.21 if _prev_carrier == null else 0.16
			_glide_from = _vis_pos
			_glide_arc = 15.0 if _prev_carrier == null else 10.0
			_catch_flash = 1.0
		else:
			_glide_active = false
			_vis_scale = Vector2(0.92, 1.10)
			_catch_flash = 0.45
		_prev_carrier = carrier
	elif carrier == null and jumped_far:
		_glide_active = true
		_glide_t = 0.0
		_glide_dur = 0.25
		_glide_from = _vis_pos
		_glide_arc = 18.0
		_catch_flash = 0.75

	if _glide_active:
		_glide_t += delta
		var u := clampf(_glide_t / maxf(0.01, _glide_dur), 0.0, 1.0)
		var eased := 1.0 - pow(1.0 - u, 3.0)
		_vis_pos = _glide_from.lerp(target_pos, eased) + Vector2(0.0, -sin(u * PI) * _glide_arc)
		_vis_rot = lerpf(_vis_rot, target_rot + sin(u * PI) * 0.28 * _vis_side, 1.0 - exp(-delta * 16.0))
		if u >= 1.0:
			_glide_active = false
			_vis_scale = Vector2(1.18, 0.86)
	else:
		var follow_rate := 24.0 if carrier != null else 18.0
		_vis_pos = _vis_pos.lerp(target_pos, 1.0 - exp(-delta * follow_rate))
		_vis_rot = lerpf(_vis_rot, target_rot, 1.0 - exp(-delta * 14.0))

	var on_floor := (carrier == null) and parent.is_on_floor()
	if carrier == null and on_floor and not _was_on_floor:
		_vis_scale = Vector2(1.16, 0.84)
		_catch_flash = maxf(_catch_flash, 0.32)
	_was_on_floor = on_floor

	_vis_scale = _vis_scale.lerp(Vector2.ONE, 1.0 - exp(-delta * 16.0))
	_catch_flash = maxf(0.0, _catch_flash - delta * 3.8)
	_prev_parent_pos = parent.global_position

	if _glide_active or _vis_pos.distance_to(target_pos) > 3.5 or (carrier == null and absf(parent.velocity.y) > 90.0):
		_trail.push_front(_vis_pos)
		if _trail.size() > 6:
			_trail.pop_back()
	elif not _trail.is_empty():
		_trail.pop_back()

	global_position = _vis_pos
	queue_redraw()


func _draw() -> void:
	for i in _trail.size():
		var local_pt := to_local(_trail[i])
		var frac := 1.0 - float(i) / float(maxi(1, _trail.size()))
		draw_circle(local_pt, 5.5 * frac + 2.0, Color(1.0, 0.88, 0.62, 0.16 * frac))

	var sx := _vis_side * _vis_scale.x
	var sy := _vis_scale.y
	draw_set_transform(Vector2.ZERO, _vis_rot, Vector2(sx, sy))

	var pulse := 0.5 + 0.5 * sin(_t * 2.2)
	var boost := 1.0 + _catch_flash * 0.75
	draw_circle(Vector2(0.0, -2.0), (14.0 + pulse * 2.0) * boost, Color(0.95, 0.82, 0.55, 0.10 + _catch_flash * 0.12))
	draw_circle(Vector2(0.0, -2.0), (6.5 + pulse * 1.0) * boost, Color(1.0, 0.88, 0.62, 0.18 + _catch_flash * 0.18))

	# 柔和前照方向光锥微芒
	draw_colored_polygon(PackedVector2Array([
		Vector2(12.0, -4.0), Vector2(36.0 + pulse * 4.0, -13.0),
		Vector2(36.0 + pulse * 4.0, 14.0), Vector2(12.0, 5.0),
	]), Color(1.0, 0.90, 0.66, 0.09 + _catch_flash * 0.08))

	# 像素化复古探险手电筒：尾部挂环 + 深青锻铁握把 + 黄铜开关 + 加宽防撞灯头 + 玻璃透镜
	var c_out := Color("#161f1d")
	var c_body_d := Color("#2a3734")
	var c_body_m := Color("#3d4e49")
	var c_body_l := Color("#5b7068")
	var c_brass_d := Color("#8c6b39")
	var c_brass_l := Color("#d4ad63")
	var c_lens := Color(1.0, 0.93, 0.74, clampf(0.90 + _catch_flash * 0.10, 0.0, 1.0))

	# 尾挂环
	draw_rect(Rect2(-14.0, -1.0, 2.0, 5.0), c_brass_d)
	draw_rect(Rect2(-13.0, 0.0, 1.0, 3.0), c_brass_l)
	# 筒身外框与顶受光棱
	draw_rect(Rect2(-12.0, -3.0, 17.0, 9.0), c_out)
	draw_rect(Rect2(-11.0, -2.0, 15.0, 7.0), c_body_m)
	draw_rect(Rect2(-11.0, -2.0, 15.0, 2.0), c_body_l)
	draw_rect(Rect2(-11.0, 3.0, 15.0, 2.0), c_body_d)
	# 握把防滑滚花竖槽
	for i in 3:
		draw_rect(Rect2(-9.0 + i * 4.0, -1.0, 2.0, 5.0), c_body_d)
	# 顶部黄铜滑推开关
	draw_rect(Rect2(0.0, -5.0, 5.0, 2.0), c_brass_d)
	draw_rect(Rect2(1.0, -5.0, 3.0, 1.0), c_brass_l)
	# 复古防撞灯头
	draw_rect(Rect2(4.0, -5.0, 8.0, 13.0), c_out)
	draw_rect(Rect2(5.0, -4.0, 6.0, 11.0), c_body_l)
	draw_rect(Rect2(5.0, -4.0, 6.0, 2.0), Color("#7f968d"))
	draw_rect(Rect2(5.0, 5.0, 6.0, 2.0), c_body_d)
	draw_rect(Rect2(8.0, -5.0, 2.0, 13.0), c_brass_d)
	draw_rect(Rect2(8.0, -4.0, 2.0, 3.0), c_brass_l)
	# 前玻璃透镜高光
	draw_rect(Rect2(11.0, -4.0, 2.0, 11.0), c_lens)
	draw_rect(Rect2(11.0, -3.0, 1.0, 4.0), Color(1.0, 0.99, 0.90, 0.95))
