extends RefCounted

const ROUTE: StringName = &"a1"
const SEED: int = 5183
const EXPEDITION: int = 2


func run(t: Node) -> void:
	var count := MapPool.size(ROUTE)
	t.check(count >= 3, "Tirage Puits : au moins trois cartes disponibles pour éprouver les tentatives")
	if count < 3:
		return
	_check_variants(t)
	_check_fallback(t, count)


func _check_variants(t: Node) -> void:
	var chosen := SectorBuilder.draw_puits_descent(SEED, EXPEDITION)
	var plan := BiomeLayout.build_puits(chosen)
	var second := BiomeLayout.build_puits(SectorBuilder.draw_puits_descent(SEED, EXPEDITION))
	var fingerprint := BiomeLayout.fingerprint(plan)
	t.check(plan == second and plan.get("version") == BiomeLayout.VERSION
		and fingerprint.length() == 64 and fingerprint == BiomeLayout.fingerprint(second)
		and BiomeLayout.validate(plan).is_empty(),
		"Tirage Puits : deux constructions de même graine et version donnent le même plan valide")
	t.check(chosen == MapPool.identity(MapPool.load_def(ROUTE, MapPool.pick(SEED, EXPEDITION, ROUTE))),
		"Tirage Puits : la première carte valide du réservoir est retenue")
	var geometries: Dictionary = {}
	var fingerprints: Dictionary = {}
	for seed: int in [SEED, SEED + 1, SEED + 2, SEED + 3]:
		var selection := SectorBuilder.draw_puits_descent(seed, EXPEDITION)
		var room := BiomeLayout.room_def(BiomeLayout.DESCENTE, selection)
		t.check(selection.get("sector") == String(ROUTE) and not room.is_empty(),
			"Tirage Puits : la graine %d charge la descente depuis le réservoir" % seed)
		if not room.is_empty():
			var grid: TerrainGrid = room["terrain"]
			geometries[grid.checksum()] = true
			fingerprints[BiomeLayout.fingerprint(BiomeLayout.build_puits(selection))] = true
	t.check(geometries.size() > 1 and fingerprints.size() > 1,
		"Tirage Puits : plusieurs graines produisent des grilles et empreintes de plan distinctes")


func _check_fallback(t: Node, count: int) -> void:
	var first := MapPool.pick(SEED, EXPEDITION, ROUTE)
	var attempts: Array[int] = []
	var recovered := SectorBuilder.draw_puits_descent(SEED, EXPEDITION,
		func(id: StringName, index: int) -> Dictionary:
			attempts.append(index)
			return {} if attempts.size() == 1 else MapPool.load_def(id, index))
	var next := (first + 1) % count
	var next_identity := MapPool.identity(MapPool.load_def(ROUTE, next))
	t.check(attempts == [first, next] and not next_identity.is_empty() and recovered == next_identity,
		"Tirage Puits : une carte illisible fait essayer la suivante puis arrête la recherche")
	attempts.clear()
	var broken := func(_id: StringName, index: int) -> Dictionary:
		attempts.append(index)
		return {}
	var fallback := SectorBuilder.draw_puits_descent(SEED, EXPEDITION, broken)
	t.check(attempts == [first, next, (first + 2) % count],
		"Tirage Puits : trois échecs distincts déclenchent le repli")
	t.check(fallback.get("p") == "site:puits_descente"
		and fallback == SectorBuilder.draw_puits_descent(SEED + 1, EXPEDITION + 1, broken),
		"Tirage Puits : le repli fixe est indépendant de la graine et de l'expédition")
	var altered := fallback.duplicate()
	altered["c"] = "empreinte erronée"
	t.check(BiomeLayout.room_def(BiomeLayout.DESCENTE, altered).is_empty(),
		"Tirage Puits : une épingle de repli altérée ne lance aucun nouveau tirage")
	_check_fixed_passage(t, fallback)


func _check_fixed_passage(t: Node, fallback: Dictionary) -> void:
	var room := BiomeLayout.room_def(BiomeLayout.DESCENTE, fallback)
	var boss := BiomeLayout.room_def(BiomeLayout.BOSS, fallback)
	t.check(not room.is_empty() and not boss.is_empty(), "Tirage Puits : repli et antre rechargeables")
	if room.is_empty() or boss.is_empty():
		return
	var gate: Dictionary = room["gates"][0]
	var arrival: Vector2 = room["entries"]["arrival"]
	var exit := RunGraph.gate_foot(gate)
	var boss_arrival: Vector2 = boss["entries"].get(gate["entry"], Vector2.INF)
	t.check(room["room_terrain"] == fallback and gate["to"] == BiomeLayout.BOSS and gate["requires_clear"]
		and _safe_foot(room, arrival) and _safe_foot(room, exit) and _safe_foot(boss, boss_arrival),
		"Tirage Puits : porte de repli verrouillée vers une arrivée sûre dans l'antre")
	var builds := ReachSim.builds
	var sim := ReachSim.new(room["terrain"])
	sim.build()
	sim.build_links()
	var start := sim.nearest_spot(arrival)
	var finish := sim.nearest_spot(exit)
	t.check(not sim.human_path(start, finish).is_empty(),
		"Tirage Puits : un trajet tolérant relie l'arrivée et la porte du repli")
	for post: Vector2 in room["grunts"]:
		var combat := sim.nearest_spot(post)
		t.check(_safe_foot(room, post) and not sim.human_path(start, combat).is_empty()
			and not sim.human_path(combat, finish).is_empty(),
			"Tirage Puits : le poste %s est accessible et permet de rejoindre la porte" % post)
	ReachSim.builds = builds


func _safe_foot(def: Dictionary, point: Vector2) -> bool:
	var surfaces := RunGraph.surfaces(def)
	var support := RunGraph.surface_at(surfaces, point, 0.1)
	return support >= 0 and not surfaces[support]["hazard"]
