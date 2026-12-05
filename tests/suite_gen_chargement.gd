extends RefCounted

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")


func run(t: Node) -> void:
	await _check_existing_route(t, false)
	await _check_existing_route(t, true)
	var bestiary_was: bool = Bestiary.enabled
	Bestiary.enabled = false
	await _check_rooms(t)
	Bestiary.enabled = bestiary_was


func _arena(t: Node, biomes: bool) -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = biomes
	arena.auto_respawn = false
	arena.net_config = {"net_test": true}
	var hero: Hero = arena.get_node("Hero")
	hero.use_device_input = false
	t.add_child(arena)
	return arena


func _check_existing_route(t: Node, biomes: bool) -> void:
	var arena := _arena(t, biomes)
	var start_gate := arena.gate_by_id(&"exit_a")
	var branch_b := arena.gate_by_id(&"exit_b")
	t.check(start_gate != null and start_gate.is_open and start_gate.data["to"] == &"a1"
		and branch_b != null and branch_b.is_open == (not biomes) and branch_b.data["to"] == &"b1",
		"Chargement V4 : destinations et disponibilité des départs existants (biomes=%s)" % biomes)
	if start_gate != null:
		arena._take_gate(start_gate)
	var version: int = arena.sector_version
	arena.load_sector(BiomeLayout.CACHOT)
	t.check(arena.encounter == &"a1" and arena.sector_version == version and arena.biome_run == biomes
		and arena.sector_def()["solid"] == SectorDefs.SECTORS[&"a1"]["solid"],
		"Chargement V4 : chargement direct refusé par défaut, terrain A conservé (biomes=%s)" % biomes)
	var end_gate := arena.gate_by_id(&"a1_exit")
	var expected: StringName = SectorDefs.LAIR if biomes else SectorDefs.CONVERGENCE
	var entry: String = "from_carrefour" if biomes else "from_a"
	t.check(end_gate != null and end_gate.data["to"] == expected and end_gate.data["entry"] == entry,
		"Chargement V4 : porte A vers la destination historique du mode (biomes=%s)" % biomes)
	if end_gate != null and end_gate.data["to"] == expected:
		arena._take_gate(end_gate)
	t.check(arena.encounter == expected, "Chargement V4 : passage effectif de la porte A (biomes=%s)" % biomes)
	await t._cleanup(arena)


func _check_rooms(t: Node) -> void:
	var arena := _arena(t, true)
	arena.biome_rooms_enabled = true
	var draw := SectorBuilder.draw_puits_descent(arena.world.world_seed, int(arena.run["expedition"]))
	var card := MapPool.load_identity(draw)
	var site: Dictionary = SiteDug.def(SectorDefs.LAIR)
	t.check(not card.is_empty(), "Chargement V4 : la carte de descente existe dans le réservoir")
	if card.is_empty():
		await t._cleanup(arena)
		return

	arena.load_sector(BiomeLayout.DESCENTE, "arrival")
	_check_arrival(t, arena, BiomeLayout.DESCENTE, card, "from_refuge")
	var old_actors: Array[Node] = arena.actors.get_children()
	var old_level: Array[Node] = arena.level.get_children()
	var count: int = (card["grunts"] as Array).size() + (card["lanceurs"] as Array).size()
	t.check(count > 1 and old_actors.size() == count and arena._remaining == count - 1
		and arena.biome_miniboss != null,
		"Chargement V4 : la descente remplace un poste par le Ferrailleur facultatif")

	arena.load_sector(BiomeLayout.CACHOT, "inconnue")
	_check_arrival(t, arena, BiomeLayout.CACHOT, site, "from_carrefour")
	t.check(arena._remaining == 0 and arena.tier_boss == null
		and arena.actors.get_child_count() == (site["fragile"] as Array).size(),
		"Chargement V4 : le cachot reprend les obstacles du site et remplace la rencontre précédente")
	old_actors.append_array(old_level)
	t.check(not old_actors.is_empty() and old_actors.all(
		func(node: Node) -> bool: return node.get_parent() == null and node.is_queued_for_deletion()),
		"Chargement V4 : anciens acteurs et décor retirés de l'arbre pendant la transition")
	await t._cleanup(arena)


func _check_arrival(t: Node, arena: TestArena, id: StringName, source: Dictionary, source_entry: String) -> void:
	var def: Dictionary = arena.sector_def()
	var point: Vector2 = source["entries"][source_entry]
	var terrain: TerrainGrid = def.get("terrain")
	var source_terrain: TerrainGrid = source["terrain"]
	t.check(arena.encounter == id and terrain != null and terrain.checksum() == source_terrain.checksum()
		and arena.terrain_skin != null and arena.hud.encounter_name == def["title"]
		and arena.gates.size() == 1 and arena.current_gen.is_empty(),
		"Chargement V4 : terrain réemployé et habillé pour %s, avec une porte et sans identité historique" % id)
	var surfaces := RunGraph.surfaces(def)
	var support: int = RunGraph.surface_at(surfaces, point, 0.1)
	t.check(def["entries"].get("arrival") == point and arena.local_hero().global_position.is_equal_approx(point)
		and support >= 0 and not surfaces[support]["hazard"],
		"Chargement V4 : arrivée effective sur un appui sans danger dans %s" % id)
