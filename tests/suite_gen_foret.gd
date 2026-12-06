extends RefCounted


const LINKS: Array = [
	[BiomeLayout.FORET_ENTRY, BiomeLayout.FORET_ROOTS], [BiomeLayout.FORET_ROOTS, BiomeLayout.FORET_GLADE],
	[BiomeLayout.FORET_ROOTS, BiomeLayout.FORET_PASSAGE], [BiomeLayout.FORET_PASSAGE, BiomeLayout.FORET_BOSS],
	[BiomeLayout.FORET_BOSS, BiomeLayout.FORET_EXIT],
]


func run(t: Node) -> void:
	var plan := BiomeLayout.build_foret(20)
	_check_plan(t, plan)
	_check_rooms(t, plan)
	_check_passages(t, plan)
	var victory := {"biome_id": BiomeLayout.PUITS, "defeated_boss_id": &"boss_geolier"}
	t.check(WorldGraph.is_available(BiomeLayout.FORET)
		and WorldGraph.can_travel(BiomeLayout.PUITS, BiomeLayout.FORET, victory)
		and not WorldGraph.can_travel(BiomeLayout.PUITS, BiomeLayout.FORET, victory, false, true, false),
		"Forêt : ouverte après les Puits dans les nouvelles expéditions, fermée dans les anciennes")


func _check_plan(t: Node, plan: Dictionary) -> void:
	var connections: Variant = plan.get("connections")
	t.check(BiomeLayout.validate_foret(plan).is_empty() and connections is Array and connections == LINKS,
		"Forêt : axe des racines vers l’Esprit, clairière facultative et sortie derrière le boss")
	var reordered := BiomeLayout.build_foret(20)
	reordered["connections"].reverse()
	reordered["connections"][0].reverse()
	var fingerprint := BiomeLayout.fingerprint(plan)
	t.check(BiomeLayout.validate_foret(reordered).is_empty() and fingerprint.length() == 64
		and BiomeLayout.fingerprint(reordered) == fingerprint and plan["connections"] == LINKS,
		"Forêt : empreinte canonique et connexions indépendantes entre plans")

	var broken := plan.duplicate(true)
	broken["connections"].pop_back()
	t.check(not BiomeLayout.validate_foret(broken).is_empty(), "Forêt : sortie isolée refusée")
	broken["connections"].append([BiomeLayout.FORET_GLADE, BiomeLayout.FORET_EXIT])
	t.check(not BiomeLayout.validate_foret(broken).is_empty(), "Forêt : contournement du boss refusé")
	broken = plan.duplicate(true)
	broken["connections"].append([BiomeLayout.FORET_GLADE, BiomeLayout.FORET_ROOTS])
	t.check(not BiomeLayout.validate_foret(broken).is_empty(), "Forêt : détour en double refusé")
	broken = plan.duplicate(true)
	broken["passage"] = "0"
	t.check(not BiomeLayout.validate_foret(broken).is_empty()
		and BiomeLayout.foret_room_def(BiomeLayout.FORET_PASSAGE, broken).is_empty(),
		"Forêt : variante mal typée refusée à la reconstruction")


func _check_rooms(t: Node, plan: Dictionary) -> void:
	var rooms: Dictionary = {}
	for id: StringName in plan["rooms"]:
		var definition := BiomeLayout.foret_room_def(id, plan)
		var grid: Variant = definition.get("terrain")
		t.check(grid is TerrainGrid, "Forêt : terrain reconstructible pour %s" % id)
		if not grid is TerrainGrid:
			return
		rooms[id] = definition
		_check_ground(t, definition)

	var station_labels: Array[String] = []
	for id: StringName in rooms:
		var room: Dictionary = rooms[id]
		var expected: Array[StringName] = []
		for link: Array in LINKS:
			if id == link[0]:
				expected.append(link[1])
			elif id == link[1]:
				expected.append(link[0])
		_check_gates(t, id, rooms, expected)
		var station: Variant = room.get("travel_station")
		if id == BiomeLayout.FORET_ENTRY or id == BiomeLayout.FORET_GLADE:
			var kind: Variant = station.get("kind") if station is Dictionary else null
			var entry: Variant = station.get("entry") if station is Dictionary else null
			var label: Variant = station.get("label") if station is Dictionary else null
			t.check(kind is StringName and kind == &"passage_racines" and entry is String
				and entry == "root_station" and room["entries"].get(entry) is Vector2
				and label is String and label.begins_with("Racine"),
				"Forêt : le repère naturel de %s possède une arrivée dédiée" % id)
			if label is String:
				station_labels.append(label)
		else:
			t.check(not room.has("travel_station"), "Forêt : aucun voyage rapide vers %s" % id)
		var boss: Variant = room.get("boss")
		var boss_id: Variant = room.get("boss_id")
		var world_boss: Variant = WorldGraph.biome(BiomeLayout.FORET).get("boss_id")
		if id == BiomeLayout.FORET_BOSS:
			t.check(boss is Vector2 and _safe_foot(room["terrain"], boss)
				and boss_id is StringName and world_boss is StringName and boss_id == world_boss,
				"Forêt : l’Esprit a un poste au sol au pied du grand arbre")
		else:
			t.check(not room.has("boss_id") and boss == null, "Forêt : aucun boss dans %s" % id)
	t.check(station_labels.size() == 2 and station_labels[0] != station_labels[1],
		"Forêt : les deux repères de voyage sont reconnaissables par des noms distincts")


func _check_gates(t: Node, id: StringName, rooms: Dictionary, expected: Array[StringName]) -> void:
	var room: Dictionary = rooms[id]
	for gate: Dictionary in room["gates"]:
		var to: Variant = gate.get("to")
		var known: bool = to is StringName and to in expected
		t.check(known, "Forêt : seuil unique prévu par le plan depuis %s" % id)
		if not known:
			continue
		expected.erase(to)
		var entry: Variant = gate.get("entry")
		var locked: Variant = gate.get("requires_clear")
		t.check(entry is String and entry == String(id) and rooms[to]["entries"].get(entry) is Vector2
			and locked is bool and locked == (id == BiomeLayout.FORET_BOSS and to == BiomeLayout.FORET_EXIT),
			"Forêt : arrivée réciproque et verrou réservé à la sortie du boss (%s → %s)" % [id, to])
		var foot := RunGraph.gate_foot(gate)
		for start: Vector2 in room["entries"].values():
			t.check(not Rect2(gate["rect"]).has_point(start - Vector2(0, 20))
				and not RunGraph.surface_path(room, start, foot, true).is_empty(),
				"Forêt : arrivée hors du seuil et accès au passage (%s → %s)" % [id, to])
	t.check(expected.is_empty(), "Forêt : toutes les liaisons de %s ont un seuil" % id)


func _check_ground(t: Node, room: Dictionary) -> void:
	var grid: TerrainGrid = room["terrain"]
	var anchored := grid.anchored()
	var solid_mass := true
	for index: int in grid.cells.size():
		var material: int = grid.cells[index]
		if material == TerrainGrid.ONE_WAY or material == TerrainGrid.HAZARD 				or (material == TerrainGrid.SOLID and anchored[index] == 0):
			solid_mass = false
			break
	t.check(solid_mass and room["platforms"].is_empty() and room["hazards"].is_empty()
		and room["fragile"].is_empty(), "Forêt : terrain stable et ancré dans %s" % room["title"])
	var feet: Array = room["entries"].values()
	for gate: Dictionary in room["gates"]:
		feet.append(RunGraph.gate_foot(gate))
	for point: Vector2 in feet:
		t.check(_safe_foot(grid, point), "Forêt : sol et dégagement à %s dans %s" % [point, room["title"]])


func _safe_foot(grid: TerrainGrid, point: Vector2) -> bool:
	if not point.is_finite():
		return false
	var cell := grid.to_cell(point)
	if not grid.in_bounds(cell.x, cell.y) or not is_equal_approx(grid.cell_rect(cell.x, cell.y).position.y, point.y):
		return false
	for dx: int in range(-1, 2):
		if not grid.is_solid(cell.x + dx, cell.y):
			return false
		for dy: int in range(1, 7):
			if grid.get_cell(cell.x + dx, cell.y - dy) != TerrainGrid.AIR:
				return false
	return true


func _check_passages(t: Node, plan: Dictionary) -> void:
	var other := BiomeLayout.build_foret(21)
	var fallback := BiomeLayout.build_foret(20, [])
	var fallback_id: Variant = fallback.get("passage")
	t.check(BiomeLayout.build_foret(20) == plan and plan != other
		and BiomeLayout.build_foret(20, [2]) == other and BiomeLayout.build_foret(21, [1]) == plan
		and fallback_id is int and fallback_id == BiomeLayout.FORET_FALLBACK
		and BiomeLayout.build_foret(21, []) == fallback,
		"Forêt : tirage stable, autre variante disponible puis repli fixe")
	var checksums: Dictionary = {}
	var fingerprints: Dictionary = {}
	for selected: Dictionary in [plan, other, fallback]:
		var room := BiomeLayout.foret_room_def(BiomeLayout.FORET_PASSAGE, selected)
		var reloaded := BiomeLayout.foret_room_def(BiomeLayout.FORET_PASSAGE, selected.duplicate(true))
		var grid: Variant = room.get("terrain")
		var identity: Variant = room.get("room_terrain")
		var checksum: Variant = identity.get("c") if identity is Dictionary else null
		var loaded_identity: Variant = reloaded.get("room_terrain")
		var reconstructed: bool = grid is TerrainGrid and identity is Dictionary and loaded_identity is Dictionary 			and checksum is String and not checksum.is_empty() and identity == loaded_identity 			and room["entries"] == reloaded["entries"] and room["gates"] == reloaded["gates"]
		t.check(reconstructed, "Forêt : empreinte, seuils et arrivées reconstruits à l’identique")
		if not reconstructed:
			continue
		checksums[checksum] = true
		fingerprints[BiomeLayout.fingerprint(selected)] = true
		_check_ground(t, room)
		var builds := ReachSim.builds
		var sim := ReachSim.new(grid)
		sim.build()
		sim.build_links()
		var west := sim.nearest_spot(room["entries"][String(BiomeLayout.FORET_ROOTS)])
		var east := sim.nearest_spot(room["entries"][String(BiomeLayout.FORET_BOSS)])
		var traversable := sim.spots.has(west) and sim.spots.has(east) and west != east 			and not sim.human_path(west, east).is_empty() and not sim.human_path(east, west).is_empty()
		ReachSim.builds = builds
		t.check(traversable, "Forêt : la galerie relie les racines au grand arbre dans les deux sens")
	t.check(checksums.size() == 3 and fingerprints.size() == 3,
		"Forêt : deux variantes et un repli aux terrains et plans distincts")
