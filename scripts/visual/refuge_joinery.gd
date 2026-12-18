extends RefCounted

# Subtract the transition envelope from the physical tree, not the original
# alpha of its leaves. The layer remains aligned to the physical terrace.
const TREE_CUT := Rect2i(365, 0, 35, 172)
# Polygonal occluders for the painted smoke; the ceramic/stone stacks remain.
const PLUMES := [
	[Vector2(117,64),Vector2(122,50),Vector2(122,43),Vector2(131,33),Vector2(142,33),Vector2(142,44),Vector2(131,55),Vector2(127,64)],
	[Vector2(246,67),Vector2(249,56),Vector2(254,45),Vector2(266,39),Vector2(277,37),Vector2(277,49),Vector2(265,53),Vector2(255,66)],
	[Vector2(1096,106),Vector2(1092,95),Vector2(1099,88),Vector2(1110,81),Vector2(1114,72),Vector2(1127,70),Vector2(1128,85),Vector2(1111,98),Vector2(1107,106)],
	[Vector2(1276,137),Vector2(1277,126),Vector2(1283,123),Vector2(1287,111),Vector2(1300,106),Vector2(1312,105),Vector2(1315,118),Vector2(1300,123),Vector2(1288,138)],
	[Vector2(1388,109),Vector2(1390,98),Vector2(1397,91),Vector2(1402,82),Vector2(1411,77),Vector2(1420,81),Vector2(1414,93),Vector2(1400,103),Vector2(1398,111)]
]

static func compose(original: Texture2D) -> Texture2D:
	var im := original.get_image()
	for y in range(TREE_CUT.position.y,TREE_CUT.end.y):
		for x in range(TREE_CUT.position.x,TREE_CUT.end.x):
			var p := im.get_pixel(x,y)
			if p.a >= 9.0/255.0:
				p.a = minf(1.0, p.a / clampf((x-356.0)/43.5,.01,1.0))
				im.set_pixel(x,y,p)
	for points: Array in PLUMES:
		var poly := PackedVector2Array(points)
		var bounds := Rect2(poly[0],Vector2.ZERO)
		for point in poly:
			bounds = bounds.expand(point)
		for y in range(floori(bounds.position.y),ceili(bounds.end.y)+1):
			for x in range(floori(bounds.position.x),ceili(bounds.end.x)+1):
				if Geometry2D.is_point_in_polygon(Vector2(x+.5,y+.5),poly):
					im.set_pixel(x,y,Color.TRANSPARENT)
	return ImageTexture.create_from_image(im)

static func draw_paving(c: Node2D, art: Texture2D, left: float, ambient: Color = Color.WHITE) -> void:
	# Continue the individual stone caps towards the stair landing. The root
	# remains over the paving at both edges of x414–435 (not a glowing seam).
	var walk: Array[Vector3] = [
		Vector3(398,186,8),Vector3(406,185,9),Vector3(414,186,6),
		Vector3(433,188,7),Vector3(440,187,9),Vector3(449,185,9),
		Vector3(458,185,8),Vector3(466,184,9),Vector3(475,184,9),Vector3(484,184,12)
	]
	for i in range(walk.size()):
		var stone := walk[i]
		var x := stone.x - left
		if x < -20 or x > 640:
			continue
		var h := 4.0 if i < 4 else (6.0 if i>6 else 5.0)
		var tone := .82 + i % 4 * .04
		var sample := 311.0 + 13.0 * (i % 5)
		c.draw_texture_rect_region(art, Rect2(x,stone.y,stone.z,h), Rect2(sample,185.0,stone.z,h),Color(tone,tone,tone,1.) * ambient)
		c.draw_line(Vector2(x,stone.y+h),Vector2(x+stone.z-1,stone.y+h),Color("#44382986"),1.0)
