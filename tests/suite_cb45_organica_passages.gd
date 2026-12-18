extends RefCounted

func run(t: Node) -> void:
	var world := Node2D.new()
	t.add_child(world)
	var records: Array[Dictionary] = [
		{"tag":&"valve","name":"ValveBowelArt","path":"bowel_valve","mirror":false},
		{"tag":&"shortcut","name":"PortalBowelArt","path":"bowel_shortcut","mirror":false},
		{"tag":&"shortcut","name":"PortalBowelArt","path":"bowel_shortcut","mirror":true},
		{"tag":&"exit","name":"PortalBowelArt","path":"bowel_exit","mirror":false},
	]
	var unchanged := true
	var pose_safe := true
	var shape := Rect2(80,40,40,60)
	for variant: Dictionary in records:
		var g := SectorGate.new()
		g.setup({"id":&"test","rect":shape,"to":&"organica_0","label":"Test","requires_clear":false,
			"block_portal":variant["tag"],"block_art_mirror":variant["mirror"]})
		world.add_child(g)
		var spr := g.get_node_or_null(variant["name"]) as Sprite2D
		unchanged = unchanged and g.rect() == shape and g.is_open and g.hold == 0.0 and SectorGate.HOLD_TIME == 0.6
		pose_safe = pose_safe and spr != null and spr.texture.resource_path.ends_with(variant["path"]+".png") \
			and spr.flip_h == variant["mirror"] and spr.position.x == shape.get_center().x \
			and absf(spr.position.y + spr.texture.get_height()*0.5 - shape.end.y) <= 1.0 and spr.z_index < 0
	t.check(unchanged and pose_safe, "CB45 passages : cadres adaptés aux vrais seuils, rectangles et durée inchangés")
	var unknown_gate := SectorGate.new()
	unknown_gate.setup({"id":&"test","rect":shape,"to":&"test","label":"Test","requires_clear":true})
	world.add_child(unknown_gate)
	t.check(not unknown_gate.is_open and unknown_gate.get_child_count() == 0,
		"CB45 passages : aucun repère d’Organica sur un seuil non identifié")
	var arena := TestArena.new()
	var closed := arena._block_valve_label(Vector2(160,170),world,true)
	t.check(closed.has_node("ValveBowelShut") and "interdit" in closed.text
		and closed.get_children().all(func(n: Node) -> bool: return not n is SectorGate),
		"CB45 passages : côté interdit gardé comme repère et non comme seuil")
	arena.free()
	var grid := TerrainGrid.new(10,9,TerrainGrid.AIR)
	grid.style=&"puits"
	for x: int in 10:
		for y: int in [0,1,6,7,8]:
			grid.set_cell(x,y,TerrainGrid.SOLID)
	grid.set_cell(4,4,TerrainGrid.ONE_WAY)
	var before := [grid.checksum(),grid.merged_rects(TerrainGrid.SOLID),grid.one_way_rects()]
	var skin := TerrainSkin.new()
	world.add_child(skin)
	skin.build(grid, true, Vector2(-512,208))
	t.check(skin._bowel_atlas and before == [grid.checksum(),grid.merged_rects(TerrainGrid.SOLID),grid.one_way_rects()]
		and not skin.solid_layer.collision_enabled and skin.solid_layer.get_cell_atlas_coords(Vector2i(3,1)).y == 2
		and skin.solid_layer.get_cell_atlas_coords(Vector2i(3,6)).y == 0 and skin.solid_layer.get_cell_atlas_coords(Vector2i(4,4)).y == 3,
		"CB45 passages : plafond, appui et plateforme sur leurs vrais bords, terrain logique non modifié")
	world.queue_free()
