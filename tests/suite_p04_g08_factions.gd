extends RefCounted
## P04 · G08, cas « Factions » de la recette : un monde ancien, avec les deux communautés à couteaux tirés
## (forte tension, rancunes, dernier pillage connu), part en expédition V4 dans les Puits.
## Attendu : aucun conflit ne se rallume, aucune corruption au départ, la tension n'est pas touchée,
## et c'est toujours vrai après une reprise. (Le cas « Faune » est déjà couvert par suite_gen_retours.)

const ARENA := preload("res://scenes/arena/test_arena.tscn")

var t: Node


func run(runner: Node) -> void:
	t = runner
	var save_error := SaveStore.last_error
	var save_warning := SaveStore.last_warning
	var dir := "user://test_p04_g08_%d" % Time.get_ticks_usec()
	var arena := _arena(dir)
	arena.world.tension = 9
	arena.world.last_attacker = WorldState.CRETES
	arena.world.relations[WorldState.PUITS]["grudge"] = 6
	arena.world.relations[WorldState.CRETES]["grudge"] = 6
	var tension: int = arena.world.tension
	var gate := arena.gate_by_id(&"exit_a")
	var hero := arena.local_hero()
	if gate == null or hero == null or not gate.is_open:
		t.check(false, "G08 · départ des Puits disponible au Refuge")
	else:
		hero.global_position = RunGraph.gate_foot(gate.data)
		arena._process_gates(SectorGate.HOLD_TIME)
		await t._frames(2)
		t.check(arena.run.get("biome") == String(BiomeLayout.PUITS) and arena.conflict == null
			and int(arena.run.get("corruption", 0)) == 0 and arena.world.tension == tension,
			"G08 · monde ancien et tendu, expédition V4 : aucun conflit rallumé, corruption 0, tension inchangée (%s, %s, %d)"
			% [arena.encounter, arena.conflict, arena.world.tension])
		await t._cleanup(arena)
		arena = _arena(dir)
		t.check(arena.conflict == null and int(arena.run.get("corruption", 0)) == 0,
			"G08 · après reprise : toujours aucun conflit, corruption 0 (%s)" % arena.encounter)
	await t._cleanup(arena)
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
	SaveStore.last_error = save_error
	SaveStore.last_warning = save_warning


func _arena(dir: String) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = true
	arena.experimental_biomes = true
	arena.net_config = {"save_dir": dir, "hero": &"sabreur", "recovery": "resume", "net_test": true}
	var hero := arena.get_node_or_null("Hero") as Hero
	if hero != null:
		hero.use_device_input = false
	t.add_child(arena)
	return arena
