extends RefCounted




func run(t: Node) -> void:
	var plan := BiomeLayout.build_cretes(20)
	_check_plan(t, plan)
	_check_rooms(t, plan)
	_check_passages(t, plan)
	var availability: Variant = WorldGraph.biome(BiomeLayout.CRETES).get("status")
	t.check(availability is StringName and availability == &"a_venir"
		and not WorldGraph.is_available(BiomeLayout.CRETES)
		and not WorldGraph.can_travel(BiomeLayout.PUITS, BiomeLayout.CRETES,
			{"biome_id": BiomeLayout.PUITS, "defeated_boss_id": &"boss_geolier"}),
		"Crêtes : le biome reste fermé, même après la victoire sur le Geôlier")


func _check_plan(t: Node, plan: Dictionary) -> void:
	var links := [
		[BiomeLayout.CRETES_ENTRY, BiomeLayout.CRETES_RAMPARTS],
		[BiomeLayout.CRETES_RAMPARTS, BiomeLayout.CRETES_CAVE],
		[BiomeLayout.CRETES_RAMPARTS, BiomeLayout.CRETES_PASSAGE],
		[BiomeLayout.CRETES_PASSAGE, BiomeLayout.CRETES_BOSS],
		[BiomeLayout.CRETES_BOSS, BiomeLayout.CRETES_EXIT],
	]
	t.check(BiomeLayout.validate_cretes(plan).is_empty() and plan["connections"] == links,
		"Crêtes : axe des remparts au bastion, cave en détour et sortie derrière le boss")
	var fingerprint := BiomeLayout.fingerprint(plan)
	var reordered := BiomeLayout.build_cretes(20)
	reordered["connections"].reverse()
	reordered["connections"][0].reverse()
	t.check(fingerprint.length() == 64 and BiomeLayout.validate_cretes(reordered).is_empty()
		and BiomeLayout.fingerprint(reordered) == fingerprint and plan["connections"] == links,
		"Crêtes : l’ordre des liaisons ne change pas l’empreinte et les plans sont indépendants")

	var broken := plan.duplicate(true)
	broken["connections"].pop_back()
	t.check(not BiomeLayout.validate_cretes(broken).is_empty(),
		"Crêtes : une sortie isolée invalide le plan")
	broken["connections"].append([BiomeLayout.CRETES_PASSAGE, BiomeLayout.CRETES_EXIT])
	t.check(not BiomeLayout.validate_cretes(broken).is_empty(),
		"Crêtes : impossible de relier la sortie en contournant le bastion")
	broken = plan.duplicate(true)
	broken["connections"].append([BiomeLayout.CRETES_CAVE, BiomeLayout.CRETES_RAMPARTS])
	t.check(not BiomeLayout.validate_cretes(broken).is_empty(),
		"Crêtes : la liaison inverse du détour ne peut pas être déclarée deux fois")
	broken = plan.duplicate(true)
	broken["passage"] = "0"
	t.check(not BiomeLayout.validate_cretes(broken).is_empty()
		and BiomeLayout.cretes_room_def(BiomeLayout.CRETES_PASSAGE, broken).is_empty(),
		"Crêtes : une variante mal typée est refusée au chargement")


func _check_rooms(t: Node, plan: Dictionary) -> void:
	var defs: Dictionary = {}
	for room_id: StringName in plan["rooms"]:
		var definition := BiomeLayout.cretes_room_def(room_id, plan)
		t.check(not definition.is_empty(), "Crêtes : définition chargeable de %s" % room_id)
		if definition.is_empty():
			return
		defs[room_id] = definition
		var grid: TerrainGrid = definition.get("terrain")
		t.check(grid != null, "Crêtes : grille présente pour %s" % room_id)
		if grid == null:
			return
		_check_ground(t, room_id, grid, definition)

	for id: StringName in defs:
		var room: Dictionary = defs[id]
		var expected: Array[StringName] = []
		for link: Array in plan["connections"]:
			if id == link[0]:
				expected.append(link[1])
			elif id == link[1]:
				expected.append(link[0])
		for gate: Dictionary in room["gates"]:
			var to: Variant = gate.get("to")
			var known: bool = to is StringName and to in expected
			t.check(known, "Crêtes : seuil unique prévu par le plan depuis %s" % id)
			if not known:
				continue
			expected.erase(to)
			var arrival: Variant = defs[to]["entries"].get(gate["entry"])
			var requires_clear: Variant = gate.get("requires_clear")
			t.check(arrival is Vector2 and requires_clear is bool
				and requires_clear == (id == BiomeLayout.CRETES_BOSS and to == BiomeLayout.CRETES_EXIT),
				"Crêtes : arrivée valide et verrou réservé à la sortie du Souverain (%s → %s)" % [id, to])
			var foot := RunGraph.gate_foot(gate)
			for start: Vector2 in room["entries"].values():
				t.check(not Rect2(gate["rect"]).has_point(start - Vector2(0, 20))
					and not RunGraph.surface_path(room, start, foot, true).is_empty(),
					"Crêtes : arrivée hors du seuil et accès au passage (%s → %s)" % [id, to])
		t.check(expected.is_empty(), "Crêtes : toutes les liaisons de %s ont un seuil" % id)
		var boss: Variant = room.get("boss")
		var boss_id: Variant = room.get("boss_id")
		var chief: Variant = room.get("chief")
		t.check((boss is Vector2 and boss_id is StringName and boss_id == &"boss_souverain"
			and chief is StringName and chief == &"cretes") if id == BiomeLayout.CRETES_BOSS else boss == null,
			"Crêtes : le Souverain est placé uniquement dans le bastion (%s)" % id)


func _check_ground(t: Node, id: StringName, grid: TerrainGrid, room: Dictionary) -> void:
	var anchored := grid.anchored()
	var solid_mass := true
	for index: int in grid.cells.size():
		var material: int = grid.cells[index]
		if material == TerrainGrid.ONE_WAY or (material == TerrainGrid.SOLID and anchored[index] == 0):
			solid_mass = false
			break
	t.check(solid_mass, "Crêtes : aucune plateforme ni masse flottante dans %s" % id)
	var feet: Array = room["entries"].values()
	for gate: Dictionary in room["gates"]:
		feet.append(RunGraph.gate_foot(gate))
	for point: Vector2 in feet:
		var cell := grid.to_cell(point)
		var safe := grid.in_bounds(cell.x, cell.y) and is_equal_approx(grid.cell_rect(cell.x, cell.y).position.y, point.y)
		for dx: int in range(-1, 2):
			safe = safe and grid.is_solid(cell.x + dx, cell.y)
			for dy: int in range(1, 7):
				safe = safe and grid.get_cell(cell.x + dx, cell.y - dy) == TerrainGrid.AIR
		t.check(safe, "Crêtes : appui plein et dégagement à %s dans %s" % [point, id])


func _check_passages(t: Node, plan: Dictionary) -> void:
	var other := BiomeLayout.build_cretes(21)
	var fallback := BiomeLayout.build_cretes(20, [])
	t.check(BiomeLayout.build_cretes(20) == plan and plan != other
		and BiomeLayout.build_cretes(20, [2]) == other
		and BiomeLayout.build_cretes(21, []) == fallback and fallback != plan and fallback != other,
		"Crêtes : tirage stable, seconde variante disponible puis repli fixe")
	var checksums: Dictionary = {}
	var fingerprints: Dictionary = {}
	for selected: Dictionary in [plan, other, fallback]:
		var room := BiomeLayout.cretes_room_def(BiomeLayout.CRETES_PASSAGE, selected)
		var reloaded := BiomeLayout.cretes_room_def(BiomeLayout.CRETES_PASSAGE, selected.duplicate(true))
		t.check(not room.is_empty() and not reloaded.is_empty(), "Crêtes : passage reconstructible")
		if room.is_empty() or reloaded.is_empty():
			continue
		var identity: Dictionary = room["room_terrain"]
		var checksum: Variant = identity.get("c")
		t.check(checksum is String and not checksum.is_empty() and identity == reloaded["room_terrain"]
			and room["entries"] == reloaded["entries"] and room["gates"] == reloaded["gates"],
			"Crêtes : terrain, arrivées et seuils identiques au rechargement du passage")
		if checksum is String:
			checksums[checksum] = true
		fingerprints[BiomeLayout.fingerprint(selected)] = true
		var grid: TerrainGrid = room.get("terrain")
		t.check(grid != null, "Crêtes : grille du passage présente")
		if grid == null:
			continue
		_check_ground(t, BiomeLayout.CRETES_PASSAGE, grid, room)
		var builds := ReachSim.builds
		var sim := ReachSim.new(grid)
		sim.build()
		sim.build_links()
		ReachSim.builds = builds
		var west := sim.nearest_spot(room["entries"][String(BiomeLayout.CRETES_RAMPARTS)])
		var east := sim.nearest_spot(room["entries"][String(BiomeLayout.CRETES_BOSS)])
		t.check(west != east and not sim.human_path(west, east).is_empty()
			and not sim.human_path(east, west).is_empty(),
			"Crêtes : le passage relie les remparts au bastion dans les deux sens")
	t.check(checksums.size() == 3 and fingerprints.size() == 3,
		"Crêtes : les deux variantes et le repli ont des terrains et des plans distincts")
