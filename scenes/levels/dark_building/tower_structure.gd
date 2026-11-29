@tool
extends "res://scenes/levels/dark_building/factory.gd"

const CABLE_COLOR := Color("#253736")
@export var rod_levels := PackedInt32Array([-998, -864, -740, -605, -465, -321, -180, -38, 101, 246, 393, 539, 617])

@export var furnace: Node2D
@export var boarding_reflection := Vector2(153, -470)

func visual_glow() -> Vector4:
	if not is_instance_valid(furnace):
		return Vector4.ZERO
	var flame: float = furnace.flame
	var dock := to_global(boarding_reflection)
	return Vector4(dock.x, dock.y, 12.0 * flame, 68.0 * flame)

func _draw() -> void:
	plate(-224,-1312,1280,1568,Color("#142022"))
	for i in 16:
		var x := -224 + i * 83
		var roof := -810 + (i * 107) % 551
		plate(x,roof,71,704-roof,Color("#0d1719"))
		plate(x+10,roof-11,44,12,Color("#0e191b"))
	plate(0,-1312,832,1568,BLACK)
	for x in [52, 185, 287, 473, 616, 755]:
		bar(x,-1312,x,224,IRON,4)
	for i in rod_levels.size():
		var y := rod_levels[i]
		var length := 124 + i % 4 * 19
		var right := 547 - i % 3 * 25
		pipe(65,y,length,9)
		pipe(right,y+16,766-right,8)
		if i % 2 == 0:
			for x in range(82,723,84):
				bar(x,y-33,x+42,y-11,IRON,3)
				bar(x+42,y-11,x+84,y-33,IRON,3)
			plate(72,y-35,690,4,IRON)
	# 两段断梯与真实的短梯错开，横档残缺，后面的方砖不参与碰撞。
	for x in [111, 145]:
		bar(x,-694,x,-632,EDGE,3)
		bar(x,-619,x,-577,RUST,3)
	for y in [-686,-671,-654,-604,-581]:
		bar(111,y,145 if y != -604 else 126,y,PAINT,3)
	for x in [636,666]:
		bar(x,160,x,254,EDGE,3)
	for y in [174,191,222,247]:
		bar(636,y,666 if y != 222 else 649,y,PAINT,3)
	# 窗沿、旧凳、轨道与两块电池的实体管线。
	for x in [358,503]:
		plate(x,-421,76,4,EDGE)
		plate(x,-421,4,76,IRON)
		plate(x+72,-421,4,76,IRON)
		plate(x,-349,76,4,PAINT)
	plate(326,-368,48,5,BRASS)
	plate(331,-363,5,11,PAINT)
	plate(363,-363,5,11,PAINT)
	plate(240,-380,30,6,PAINT)
	bar(250,-380,250,-400,BRASS,2)
	for x in [66,126]:
		bar(x,-1109,x,-449,CABLE_COLOR,2)
	for points in [
		PackedVector2Array([Vector2(252,-502),Vector2(249,-615),Vector2(201,-615),Vector2(201,-1020),Vector2(582,-1020),Vector2(582,-982)]),
		PackedVector2Array([Vector2(550,-988),Vector2(550,-1005),Vector2(588,-1005),Vector2(588,-982)])
	]:
		draw_polyline(points,Color("#725840"),2.0)
	# 井外可从斜窗辨认执勤廊上下窗边，固定舱顶与升降索使用相同的旧铁色。
	plate(65,-600,154,8,IRON)
	plate(60,-596,168,3,EDGE)
	bar(76,-589,91,-574,PAINT,3)
	bar(208,-589,193,-574,PAINT,3)
