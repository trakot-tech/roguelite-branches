extends SceneTree
## Recette ciblée sur les textures et la vraie topologie du seed d'Organica.
## Exécuter --headless -s res://tests/organica_raccord_room1_probe.gd. Pas une recette visuelle à l'écran.

const PILOT = preload("res://scripts/visual/organica_viscera_sprite_pilot.gd")
const GUIDE = preload("res://scripts/visual/organica_membrane_pilot.gd")
var problems := 0


func _initialize() -> void:
	OrganicaBlockMount.living_flesh_all = false  # sonde du pilote seul
	call_deferred("_run")


func _ck(ok: bool, label: String) -> void:
	if not ok:
		problems += 1
		printerr("FAIL ", label)


func _top(im: Image, x: int, y0: int) -> int:
	for y: int in PILOT.JOIN_H:
		if im.get_pixel(x, y0 + y).a >= 0.5:
			return y
	return PILOT.JOIN_H


func _run() -> void:
	var seed_value := hash([51803, 1, "organica"])
	var layout := OrganicaGridLayout.place(OrganicaLayout.generate(seed_value), seed_value)
	var index := OrganicaGridTerrain.compile(layout)
	var cell := Vector2i(-1, -1)
	_ck(seed_value == 2922613655 and index.owners.get(cell) == 1, "graine et salle 1")
	var variant := OrganicaTerrain.base_variant(seed_value, 1)
	var grid := OrganicaGridTerrain.cell_grid(index, cell, variant)
	if grid == null:
		quit(1)
		return
	var before := grid.merged_rects(TerrainGrid.SOLID).duplicate()
	var platforms := grid.one_way_rects().duplicate()
	var offset := OrganicaGridTerrain.cell_origin(cell)
	_ck(platforms == [Rect2(216, 160, 80, 8)] and offset + platforms[0].position == Vector2(-296, -48), "appui unique réel")
	var art := PILOT.new()
	root.add_child(art)
	art.position = offset
	art.setup(grid, offset, true)
	var source := PILOT.ATLAS.get_image()
	var cuts := 0
	var old_worst := 0
	var new_worst := 0
	var results: Array[Dictionary] = []
	for edge: Dictionary in GUIDE.contours(grid):
		var a: Vector2 = edge.start
		var b: Vector2 = edge.end
		var direction := (b - a).normalized()
		var spans: Array[Dictionary] = PILOT.bank_spans(offset + a, direction, floori(a.distance_to(b)), edge.inward)
		for j: int in range(1, spans.size()):
			var l := spans[j - 1]
			var r := spans[j]
			var li := PILOT._tile_origin(l.id)
			var ri := PILOT._tile_origin(r.id)
			var bridge := PILOT.bake_join(source, l.id, l.w, r.id)
			for y: int in PILOT.JOIN_H:
				_ck(bridge.get_pixel(0, y) == source.get_pixel(li.x + l.w - PILOT.JOIN_HALF, li.y + y), "bord gauche exact")
				_ck(bridge.get_pixel(15, y) == source.get_pixel(ri.x + 7, ri.y + y), "bord droit exact")
			var old := absi(_top(source, li.x + l.w - 1, li.y) - _top(source, ri.x, ri.y))
			var now := absi(_top(bridge, 7, 0) - _top(bridge, 8, 0))
			old_worst = maxi(old_worst, old)
			new_worst = maxi(new_worst, now)
			results.append({"cell_px":str(a + direction * int(r.x)), "old_alpha_step":old, "new_alpha_step":now})
			cuts += 1
	_ck(cuts == 7, "les sept jointures réelles")
	_ck(new_worst < old_worst, "diminution du saut médian maximal")
	var tendon := PILOT.DETAIL.get_image()
	for phase: int in 4:
		for x: int in [0, 79]:
			for y: int in range(36):
				var a := tendon.get_pixel(x, y)
				var b := tendon.get_pixel(80 * phase + x, y)
				_ck(a.a == b.a and (a.a == 0.0 or a == b), "racines visibles du tendon inchangées")
	_ck(grid.merged_rects(TerrainGrid.SOLID) == before and grid.one_way_rects() == platforms, "grille et collisions inchangées")
	art.queue_free()
	print("RACCORD ", JSON.stringify({"cuts":cuts, "old_worst":old_worst, "new_worst":new_worst,
		"results":results, "problems":problems, "native_render":false}))
	quit(0 if problems == 0 else 1)
