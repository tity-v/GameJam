extends Node2D
## 关卡关联标识注册与兜底渲染器（纯视觉模块）。
##
## 职责：
## 1. 扫描房间内所有机关的关联关系（plate_paths / trigger_paths / destination / switch_source），
##    为每条连接分配唯一的「色彩 + 几何符文」双编码（色盲友好、唯美克制）。
## 2. 将编码写入两端节点的 `meta("link_badges")`，由各组件自带的 `graybox/view/` 脚本
##    直接嵌在组件本体外观（门楣凹槽、压板面板、拉杆底座、传送门冠饰、落点光阵）上绘制。
## 3. 自动为所有非传送门落点（如 Marker2D）挂载 `portal_arrival_view.gd`，
##    让全章节所有传送门终点都拥有统一精致的接收光阵与同源符文。
## 4. 对于未自绘标识的旧组件或自定义节点，保留本节点的精致符文兜底绘制。

const ThemeUtil = preload("res://graybox/view/theme.gd")
const ArrivalView = preload("res://graybox/view/portal_arrival_view.gd")

var marks: Dictionary = {}
var style: Dictionary = {}
var _t := 0.0


func _ready() -> void:
	var raw := FileAccess.get_file_as_string("res://graybox/db/link_markers.json")
	style = JSON.parse_string(raw) if not raw.is_empty() else {}
	var palette: Array = style.get("colors", [
		"#f6c667", "#6ce3ed", "#f288bc", "#76e6a1", "#b896ff", "#ff9662",
		"#6ea6ff", "#d8f06a", "#ff6f7d", "#4ad9b8", "#e49cf5", "#f4ebe1",
	])

	var switch_index := 0
	var portal_index := 0
	var portal_pair_assigned := {}
	var ch4_v5: bool = get_parent() != null and get_parent().get_meta(&"ch4_visual_links_v5", false) == true
	var source_style := {}
	var source_badged := {}

	for source in get_parent().find_children("*", "Node2D", true, false):
		# 先处理传送门配对（destination），双向互指的传送门共用同一枚符文与颜色。
		if "destination" in source:
			var dest_val = source.get(&"destination")
			var dest: Node2D = source.get_node_or_null(dest_val) if dest_val is NodePath and not dest_val.is_empty() else dest_val
			if dest is Node2D and dest != source:
				var pair_a := source.get_instance_id()
				var pair_b := dest.get_instance_id()
				var pair_key := "%d:%d" % [mini(pair_a, pair_b), maxi(pair_a, pair_b)]
				var is_reciprocal: bool = ("destination" in dest) and (dest.get(&"destination") == source)
				if is_reciprocal and portal_pair_assigned.has(pair_key):
					pass
				else:
					var col := Color(palette[(portal_index + 1) % palette.size()])
					var shape := _badge_shape(portal_index, palette.size())
					portal_index += 1
					if is_reciprocal:
						portal_pair_assigned[pair_key] = true
					_add_badge(source, {
						"color": col, "shape": shape, "kind": "portal",
						"role": "portal_in", "state_node": source, "peer": dest,
					})
					_add_badge(dest, {
						"color": col, "shape": shape, "kind": "portal",
						"role": "portal_out", "state_node": source, "peer": source,
					})
					# 若落点不是传送门本体（例如 Marker2D），挂载专属终点光阵视图。
					if not ("destination" in dest) and dest.get_node_or_null("PortalArrivalView") == null:
						var av := Node2D.new()
						av.name = "PortalArrivalView"
						av.set_script(ArrivalView)
						dest.add_child(av)
						dest.set_meta(&"renders_own_badges", true)

		# 再处理开关类连接（plate_paths / trigger_paths / switch_source）。
		var triggers: Array[Node2D] = []
		for key in [&"plate_paths", &"trigger_paths", &"switch_source"]:
			if not key in source:
				continue
			var value = source.get(key)
			for link in (value if value is Array else [value]):
				var target = source.get_node_or_null(link) if link is NodePath and not link.is_empty() else link
				if target is Node2D and target != source and not triggers.has(target):
					triggers.append(target)
		if triggers.is_empty():
			continue
		for trigger in triggers:
			var col: Color
			var shape: int
			var tid := trigger.get_instance_id()
			if ch4_v5 and source_style.has(tid):
				col = source_style[tid].color
				shape = source_style[tid].shape
			else:
				col = Color(palette[switch_index % palette.size()])
				shape = _badge_shape(switch_index, palette.size())
				switch_index += 1
				if ch4_v5:
					source_style[tid] = {"color": col, "shape": shape}
			_add_badge(source, {
				"color": col, "shape": shape, "kind": "switch",
				"role": "target", "state_node": trigger, "peer": trigger,
			})
			if not ch4_v5 or not source_badged.has(tid):
				if ch4_v5:
					source_badged[tid] = true
				_add_badge(trigger, {
					"color": col, "shape": shape, "kind": "switch",
					"role": "source", "state_node": trigger, "peer": source,
				})

	for node in get_parent().find_children("*", "Node2D", true, false):
		if ch4_v5 and "activation_paths" in node:
			var act_val = node.get(&"activation_paths")
			if act_val is Array and not act_val.is_empty():
				for link in act_val:
					var trigger: Node = node.get_node_or_null(link) if link is NodePath and not link.is_empty() else link
					if not (trigger is Node2D) or trigger == node:
						continue
					var tid: int = trigger.get_instance_id()
					var col: Color
					var shape: int
					if source_style.has(tid):
						col = source_style[tid].color
						shape = source_style[tid].shape
					else:
						col = Color(palette[switch_index % palette.size()])
						shape = _badge_shape(switch_index, palette.size())
						switch_index += 1
						source_style[tid] = {"color": col, "shape": shape}
					_add_badge(node, {
						"color": col, "shape": shape, "kind": "switch",
						"role": "target", "state_node": trigger, "peer": trigger,
					})
					if not source_badged.has(tid):
						source_badged[tid] = true
						_add_badge(trigger, {
							"color": col, "shape": shape, "kind": "switch",
							"role": "source", "state_node": trigger, "peer": node,
						})
		if "directed_source" in node:
			var src_val = node.get(&"directed_source")
			var fire: Node2D = node.get_node_or_null(src_val) if src_val is NodePath and not src_val.is_empty() else src_val
			if fire is Node2D and fire != node and (fire.is_in_group("torch_light") or fire.is_in_group("sunbeam")):
				var col := Color(palette[switch_index % palette.size()])
				var shape := _badge_shape(switch_index, palette.size())
				switch_index += 1
				_add_badge(fire, {
					"color": col, "shape": shape, "kind": "light_link",
					"role": "source", "state_node": node, "peer": node,
				})
				_add_badge(node, {
					"color": col, "shape": shape, "kind": "light_link",
					"role": "target", "state_node": node, "peer": fire,
				})

	# 将每个节点的 badges 写入 meta，供组件视图直接嵌在本体上渲染。
	for node in marks:
		node.set_meta(&"link_badges", marks[node])

	var blackout := get_parent().get_node_or_null("Blackout") as CanvasItem
	z_index = blackout.z_index - 1 if blackout else 12


## 调色板用完一轮时切换形状，避免不同关联同时撞色、撞形。
func _badge_shape(index: int, palette_size: int) -> int:
	return (index + floori(float(index) / palette_size)) % 6


func _add_badge(endpoint: Node2D, badge: Dictionary) -> void:
	if not marks.has(endpoint):
		marks[endpoint] = []
	marks[endpoint].append(badge)


func _process(delta: float) -> void:
	_t += delta
	# 若所有节点都已由组件本体绘制，仅偶尔刷新检查兜底节点。
	for target in marks:
		if is_instance_valid(target) and not target.get_meta(&"renders_own_badges", false):
			queue_redraw()
			return


func _draw() -> void:
	for target in marks:
		if not is_instance_valid(target) or not target.is_visible_in_tree():
			continue
		if target.get_meta(&"renders_own_badges", false):
			continue
		var size := Vector2.ZERO
		if "block_size" in target:
			size = target.block_size
		elif target.get_node_or_null("Patch") is Control:
			size = target.get_node("Patch").size
		var center: Vector2 = target.global_transform * Vector2(size.x * 0.5, size.y)
		var origin := to_local(center) + Vector2(0.0, float(style.get("offset", 5)) + 3.0)
		ThemeUtil.draw_badge_strip(self, origin, marks[target], 4.0, 11.0, false, _t)
