extends RefCounted

const ARENA := preload("res://scenes/arena/test_arena.tscn")


var t: Node


func run(runner: Node) -> void:
	t = runner
	var sounds := Sfx.played.duplicate()
	var corpses := Servant.corpses.duplicate()
	var save_error := SaveStore.last_error
	var save_warning := SaveStore.last_warning
	var builds := ReachSim.builds
	var tree := runner.get_tree()
	var auto_quit := tree.auto_accept_quit
	var paused := tree.paused
	await _published()
	await _expedition(&"exit_a", BiomeLayout.PUITS, &"boss_geolier",
		[BiomeLayout.ENTRY, BiomeLayout.CACHOT, BiomeLayout.DESCENTE, BiomeLayout.BOSS, BiomeLayout.EXIT], "Le Geôlier")
	await _expedition(&"exit_b", BiomeLayout.CRETES, &"boss_souverain",
		[BiomeLayout.CRETES_ENTRY, BiomeLayout.CRETES_RAMPARTS, BiomeLayout.CRETES_PASSAGE, BiomeLayout.CRETES_BOSS, BiomeLayout.CRETES_EXIT], "Le Souverain")
	await _expedition(&"exit_c", BiomeLayout.FORET, &"boss_esprit",
		[BiomeLayout.FORET_ENTRY, BiomeLayout.FORET_ROOTS, BiomeLayout.FORET_PASSAGE, BiomeLayout.FORET_BOSS, BiomeLayout.FORET_EXIT], "L’Esprit")
	Sfx.played = sounds
	Servant.corpses.assign(corpses)
	SaveStore.last_error = save_error
	SaveStore.last_warning = save_warning
	ReachSim.builds = builds
	tree.auto_accept_quit = auto_quit
	tree.paused = paused


func _arena(dir: String, rooms: bool) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = rooms
	arena.experimental_biomes = rooms
	arena.net_config = {"save_dir": dir, "hero": &"sabreur", "recovery": "resume", "net_test": true}
	var hero := arena.get_node_or_null("Hero") as Hero
	if hero != null:
		hero.use_device_input = false
	t.add_child(arena)
	return arena


func _published() -> void:
	var arena := _arena("", false)
	for id: StringName in [&"exit_b", &"exit_c"]:
		var closed := arena.gate_by_id(id)
		t.check(closed != null and not closed.is_open and String(closed.data["label"]).ends_with("(à venir)"),
			"Départs publiés : %s est encore à venir" % id)
	var gate := arena.gate_by_id(&"exit_a")
	t.check(gate != null and gate.is_open and gate.data["to"] == &"a1"
		and gate.data["entry"] == "from_refuge", "Départs publiés : le seuil des Puits mène toujours à a1")
	await t._cleanup(arena)


func _expedition(gate_id: StringName, biome: StringName, boss_id: StringName,
		rooms: Array[StringName], title: String) -> void:
	var dir := "user://test_gen_departs_%s_%d_salles" % [gate_id, Time.get_ticks_usec()]
	var arena := _arena(dir, true)
	t.check(arena.world.expeditions_started == 1 and arena.world.expedition_log.is_empty(),
		"Départs %s : première expédition sur profil neuf" % biome)
	if _reach_boss(arena, gate_id, biome, boss_id, rooms):
		var finish := arena.gate_by_id(_gate_id(biome, rooms[4]))
		var hero := arena.local_hero()
		if finish != null and hero != null:
			hero.global_position = RunGraph.gate_foot(finish.data)
			var before := arena.sector_version
			arena._process_gates(SectorGate.HOLD_TIME)
			t.check(not finish.is_open and arena.sector_version == before,
				"Départs %s : le boss verrouille la sortie" % biome)
		else:
			t.check(false, "Départs %s : seuil de sortie et héros présents" % biome)
		var enemy: Enemy = arena.boss if biome == BiomeLayout.FORET else arena.tier_boss
		var found: bool = enemy is Geolier if biome == BiomeLayout.PUITS else false
		if biome != BiomeLayout.PUITS and enemy != null and enemy.has_method("boss_title"):
			var actual: Variant = enemy.call("boss_title")
			found = actual is String and actual == title
		t.check(found, "Départs %s : %s est instancié" % [biome, title])
		if enemy != null:
			enemy._die()
		t.check(arena.run.get("biome_boss_defeated") == String(boss_id),
			"Départs %s : le combat valide la victoire régionale" % biome)
		if hero != null:
			hero.health.hp = 37
		if _cross(arena, _gate_id(biome, rooms[4]), rooms[4]):
			if biome != BiomeLayout.PUITS:
				_check_pin(arena, dir)
			await t._cleanup(arena)
			arena = _arena(dir, true)
			hero = arena.local_hero()
			t.check(arena.encounter == rooms[4] and arena.recovered_from.get("sector") == rooms[4]
				and arena.run.get("biome") == String(biome) and arena.run.get("biome_boss_defeated") == String(boss_id)
				and hero != null and hero.health.hp == 37, "Départs %s : la reprise conserve le biome, la victoire et les PV" % biome)
			var return_id := &"puits_passage" if biome == BiomeLayout.PUITS else &"retour_refuge"
			if _cross(arena, return_id, SectorDefs.START):
				var log_entries := arena.world.expedition_log
				t.check(log_entries.size() == 1 and log_entries[0]["outcome"] == "fin_contenu"
					and arena.world.expeditions_completed == 0, "Départs %s : le retour enregistre la fin provisoire" % biome)
	await t._cleanup(arena)
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)


func _check_pin(arena: TestArena, dir: String) -> void:
	var snap := SaveStore.read(SaveStore.recovery_path(dir), "reprise")
	var pin: Variant = snap.get("biome_layout")
	if not pin is Dictionary or not pin.get("terrain") is Dictionary:
		t.check(false, "Départs : le point d’entrée contient une épingle de terrain")
		return
	t.check(arena.recovery_problem(snap).is_empty(), "Départs : le point d’entrée réel est valide")
	pin["terrain"]["c"] = 42
	t.check(not arena.recovery_problem(snap).is_empty(), "Départs : un champ de terrain mal typé est refusé")


func _reach_boss(arena: TestArena, gate_id: StringName, biome: StringName, boss_id: StringName,
		rooms: Array[StringName]) -> bool:
	if not _cross(arena, gate_id, rooms[0]):
		return false
	t.check(arena.run.get("biome") == String(biome) and arena.run.get("boss_id") == String(boss_id)
		and arena.conflict == null, "Départs %s : l'expédition sélectionne son biome et son boss" % biome)
	for step: int in range(1, 4):
		if arena.encounter == BiomeLayout.DESCENTE:
			for node: Node in arena.actors.get_children():
				var enemy := node as Enemy
				if enemy != null:
					enemy._die()
		if not _cross(arena, _gate_id(biome, rooms[step]), rooms[step]):
			return false
	return true


func _gate_id(biome: StringName, target: StringName) -> StringName:
	return &"puits_passage" if biome == BiomeLayout.PUITS else target


func _cross(arena: TestArena, id: StringName, target: StringName) -> bool:
	var gate := arena.gate_by_id(id)
	var hero := arena.local_hero()
	if gate == null or hero == null or not gate.is_open or gate.data["to"] != target:
		t.check(false, "Départs : seuil utilisable de %s vers %s" % [arena.encounter, target])
		return false
	var foot := RunGraph.gate_foot(gate.data)
	var surfaces := RunGraph.surfaces(arena.sector_def())
	var support := RunGraph.surface_at(surfaces, foot, 0.1)
	t.check(support >= 0 and not surfaces[support]["hazard"],
		"Départs : seuil sur un sol sûr vers %s" % target)
	var entry: String = gate.data["entry"]
	var before := arena.sector_version
	hero.global_position = foot
	arena._process_gates(SectorGate.HOLD_TIME)
	var arrived := arena.encounter == target and arena.sector_version == before + 1
	var arrival: Variant = arena.sector_def()["entries"].get(entry)
	t.check(arrived and arrival is Vector2 and hero.global_position == arrival,
		"Départs : passage réel et arrivée en %s" % target)
	return arrived
