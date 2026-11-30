extends RefCounted

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")


func run(t: Node) -> void:
	_check_assets(t)
	_check_anchor_edges(t)
	for sector: StringName in SectorDecor.SECTOR_PLACE:
		_check_map(t, sector, SectorDefs.SECTORS[sector], "J7")
		if SiteDug.has_site(sector):
			_check_map(t, sector, SiteDug.def(sector), "J8")
	for sector: StringName in [&"a1", &"b1"]:
		var count := MapPool.size(sector)
		t.check(count >= 3, "%s : réservoir disponible" % sector)
		if count < 3:
			continue
		for index: int in [0, floori(float(count) * 0.5), count - 1]:
			var def := MapPool.load_def(sector, index)
			t.check(not def.is_empty(), "%s : carte %d chargeable" % [sector, index])
			if def.is_empty():
				continue
			var identity := MapPool.identity(def)
			_check_map(t, sector, def, "MapPool %d" % index, identity)
			var other := MapPool.load_identity(identity)
			t.check(not other.is_empty() and DecorDresser.plan(sector, def, identity) == DecorDresser.plan(sector, other, identity),
				"%s/%d : même décor après rechargement de l'identité" % [sector, index])
			var gen: Dictionary = def["gen"]
			var rebuilt := SectorBuilder.from_grid_bytes(sector, gen, SectorBuilder.grid_bytes(def))
			t.check(not rebuilt.is_empty() and DecorDresser.plan(sector, def, identity) == DecorDresser.plan(sector, rebuilt, identity),
				"%s/%d : même décor après reconstruction invitée" % [sector, index])
	await _check_live(t, false)
	await _check_live(t, true)


func _check_assets(t: Node) -> void:
	for place: StringName in SectorDecor.PLACES:
		var atlas := SectorDecor.texture(place, "decor")
		var data := DecorDresser.manifest(place)
		var size := Vector2(float(data.get("largeur", 0)), float(data.get("hauteur", 0)))
		t.check(atlas != null and atlas.get_size() == size, "%s : atlas et dimensions du manifeste" % place)
		var elements: Array = data.get("elements", [])
		t.check(elements.size() >= 16, "%s : éléments du manifeste" % place)
		var atlas_bounds := Rect2(Vector2.ZERO, size)
		for element: Dictionary in elements:
			var r := DecorDresser.atlas_rect(element)
			t.check(atlas_bounds.encloses(r) and r.has_area() and String(element["ancrage"]) in DecorDresser.SIDES
				and float(element["poids"]) > 0 and float(element["surface_min"]) >= 0,
				"%s/%s : région, ancrage et poids" % [place, element["id"]])
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://art/props/GUIDE_MANIFEST.json"))
	t.check(data is Dictionary, "Guide : manifeste chargeable")
	if not data is Dictionary:
		return
	for prop: String in ["guide_bag", "training_dummy"]:
		var entry: Dictionary = data.get(prop + ".png", {})
		var size: Array = entry.get("taille_png", [0, 0])
		var atlas := SectorDecor.prop(prop)
		t.check(atlas != null and atlas.get_size() == Vector2(float(size[0]), float(size[1])), "%s : planche importée" % prop)
		var frames: Array = entry.get("cases", [])
		t.check(frames.size() == (6 if prop == "guide_bag" else 4), "%s : cases du guide" % prop)
		var sheet_bounds := Rect2(0, 0, float(size[0]), float(size[1]))
		for frame: Dictionary in frames:
			var r: Array = frame["rectangle"]
			t.check(sheet_bounds.encloses(Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))),
				"%s/%s : case dans la planche" % [prop, frame["id"]])


func _check_anchor_edges(t: Node) -> void:
	var box := Rect2(16, 16, 16, 16)
	for sample: Array in [
		["sol", Rect2(8, 32, 32, 8), Rect2(8, 33, 32, 8)],
		["plafond", Rect2(8, 8, 32, 8), Rect2(8, 7, 32, 8)],
		["mur_gauche", Rect2(8, 8, 8, 32), Rect2(7, 8, 8, 32)],
		["mur_droit", Rect2(32, 8, 8, 32), Rect2(33, 8, 8, 32)],
	]:
		t.check(DecorDresser.anchor_ok(box, sample[0], 20, [sample[1]], null)
			and not DecorDresser.anchor_ok(box, sample[0], 20, [sample[2]], null), "%s : contact sans jour" % sample[0])
	t.check(not DecorDresser.anchor_ok(box, "sol", 16, [Rect2(16, 32, 7, 8), Rect2(25, 32, 7, 8)], null),
		"Sol : un trou sous le sprite invalide l'ancrage")
	var terrain := TerrainGrid.new(8, 8, TerrainGrid.AIR)
	t.check(DecorDresser.anchor_ok(box, "fond", 0, [], terrain), "Fond : rectangle de caverne accepté")
	terrain.set_back(3, 3, TerrainGrid.BACK_SKY)
	t.check(not DecorDresser.anchor_ok(box, "fond", 0, [], terrain), "Fond : un coin de ciel invalide l'ancrage")


func _check_map(t: Node, sector: StringName, def: Dictionary, mode: String, identity: Dictionary = {}) -> void:
	var label := "%s %s" % [mode, sector]
	var terrain: TerrainGrid = def.get("terrain")
	var checksum := terrain.checksum() if terrain != null else ""
	var audit := SectorValidator.audit_masses(terrain) if terrain != null else {}
	var solids: Array = (def["solid"] as Array).duplicate()
	var platforms: Array = (def["platforms"] as Array).duplicate()
	var plan := DecorDresser.plan(sector, def, identity)
	t.check(not plan.is_empty(), "%s : au moins un placement" % label)
	if sector == &"a1" and terrain != null:
		var variants: Dictionary = {}
		for item: Dictionary in plan:
			variants[item["id"]] = true
		t.check(plan.size() >= 12 and variants.size() >= 4,
			"%s : au moins 12 placements et 4 variantes (%d / %d)" % [label, plan.size(), variants.size()])
	t.check(plan == DecorDresser.plan(sector, def, identity), "%s : plan déterministe" % label)
	var reserved := DecorDresser.exclusions(sector, def)
	var front_count := 0
	var landmarks := 0
	for item: Dictionary in plan:
		var box: Rect2 = item["bounds"]
		if int(item["z"]) > 0:
			front_count += 1
			t.check(sector == &"refuge" and box.size.y <= 10.0 and box.size.x <= 20.0,
				"%s : petit premier plan limité au refuge" % label)
		else:
			t.check(int(item["z"]) < -2, "%s : derrière les télégraphes" % label)
		if item["anchor"] == "sol" and box.size.y >= 28.0:
			landmarks += 1
		t.check(DecorDresser.anchor_ok(box, item["anchor"], item["surface_min"], solids, terrain),
			"%s/%s : ancrage" % [label, item["id"]])
		t.check(not reserved.any(func(zone: Rect2) -> bool: return zone.intersects(box)),
			"%s/%s : hors sorties, apparitions, PNJ, soins, récompenses, guide et dangers" % [label, item["id"]])
	t.check(front_count <= 2 and landmarks <= 1, "%s : quotas de décor" % label)
	var layer := DecorDresser.build(sector, def, identity)
	t.check(layer.get_child_count() == plan.size(), "%s : un sprite par placement" % label)
	for child: Node in layer.get_children():
		t.check(child is Sprite2D and child.get_child_count() == 0 and child.get_groups().is_empty(),
			"%s : sprite seul, sans corps ni groupe de gameplay" % label)
	layer.free()
	t.check(def["solid"] == solids and def["platforms"] == platforms, "%s : rectangles de collision inchangés" % label)
	if terrain != null:
		t.check(checksum == terrain.checksum() and audit == SectorValidator.audit_masses(terrain),
			"%s : grille et audit des masses inchangés" % label)


func _check_live(t: Node, j8: bool) -> void:
	var arena: TestArena = ARENA.instantiate()
	arena.generated_routes = j8
	arena.start_encounter = &"chef_puits"
	arena.auto_respawn = false
	arena.get_node("Hero").use_device_input = false
	t.add_child(arena)
	var decor := arena.level.get_node_or_null("DecorDresser")
	t.check(decor != null and decor.get_child_count() > 0, "Arène J8=%s : décor installé" % j8)
	var def := arena.effective_def()
	var expected: Array = (def["solid"] as Array).duplicate()
	expected.append_array(def["platforms"])
	if not j8:
		var height: float = def["height"]
		expected.append(Rect2(-16, 160 - height, 16, height + 200))
		expected.append(Rect2(float(def["width"]), 160 - height, 16, height + 200))
	var actual: Array[Rect2] = []
	for child: Node in arena.level.get_children():
		if child is StaticBody2D and child.has_meta(&"rect"):
			actual.append(child.get_meta(&"rect"))
	t.check(actual == expected, "Arène J8=%s : corps de terrain conformes à la définition" % j8)
	arena.queue_free()
	await t.get_tree().process_frame
