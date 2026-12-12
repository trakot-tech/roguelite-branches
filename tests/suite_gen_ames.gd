extends RefCounted

const ARENA := preload("res://scenes/arena/test_arena.tscn")

var t: Node


func run(runner: Node) -> void:
	t = runner
	var bestiary_enabled := Bestiary.enabled
	var sounds := Sfx.played.duplicate()
	var corpses := Servant.corpses.duplicate()
	var save_error := SaveStore.last_error
	var save_warning := SaveStore.last_warning
	var builds := ReachSim.builds
	var tree := runner.get_tree()
	var auto_quit := tree.auto_accept_quit
	var paused := tree.paused
	Bestiary.enabled = false

	var dir := "user://test_gen_ames_%d" % Time.get_ticks_usec()
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = true
	arena.experimental_biomes = true
	arena.net_config = {"save_dir": dir, "hero": &"sabreur", "recovery": "resume", "net_test": true}
	var hero := arena.get_node("Hero") as Hero
	hero.use_device_input = false
	t.add_child(arena)

	if _expedition(arena, &"exit_b", &"mini_boss_cretes",
			[BiomeLayout.CRETES_ENTRY, BiomeLayout.CRETES_RAMPARTS],
			[BiomeLayout.CRETES_PASSAGE, BiomeLayout.CRETES_BOSS, BiomeLayout.CRETES_EXIT], 1, true):
		if _expedition(arena, &"exit_c", &"mini_boss_foret",
				[BiomeLayout.FORET_ENTRY, BiomeLayout.FORET_ROOTS, BiomeLayout.FORET_GLADE],
				[BiomeLayout.FORET_PASSAGE, BiomeLayout.FORET_BOSS, BiomeLayout.FORET_EXIT], 2, true):
			_check_sanctuary(arena)
			_expedition(arena, &"exit_c", &"mini_boss_foret",
				[BiomeLayout.FORET_ENTRY, BiomeLayout.FORET_ROOTS, BiomeLayout.FORET_GLADE],
				[BiomeLayout.FORET_PASSAGE, BiomeLayout.FORET_BOSS, BiomeLayout.FORET_EXIT], 3, false)

	await t._cleanup(arena)
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
	Bestiary.enabled = bestiary_enabled
	Sfx.played = sounds
	Servant.corpses.assign(corpses)
	SaveStore.last_error = save_error
	SaveStore.last_warning = save_warning
	ReachSim.builds = builds
	tree.auto_accept_quit = auto_quit
	tree.paused = paused


func _expedition(arena: TestArena, departure: StringName, kind: StringName, approach: Array[StringName],
		finish: Array[StringName], souls: int, fresh: bool) -> bool:
	if not _cross(arena, departure, approach[0]):
		return false
	for i: int in range(1, approach.size()):
		if not _cross(arena, approach[i], approach[i]):
			return false

	var room: StringName = approach.back()
	var previous: StringName = approach[approach.size() - 2]
	var mb := arena.biome_miniboss
	var ready: bool = mb != null and mb.species == kind and mb.is_alive()
	t.check(ready and arena.profile.souls_count() == (souls - 1 if fresh else souls),
		"Âmes : %s est vivant et le profil a le nombre d’âmes attendu avant le combat" % kind)
	if not ready:
		return false

	var gate := arena.gate_by_id(previous)
	t.check(gate != null and gate.is_open and arena._remaining == 0 and mb.is_alive(),
		"Âmes : la sortie de %s est ouverte pendant que le mini-boss vit" % room)
	if not _cross(arena, previous, previous) or not _cross(arena, room, room):
		return false
	mb = arena.biome_miniboss
	if mb == null or mb.species != kind or not mb.is_alive():
		t.check(false, "Âmes : le mini-boss épargné est encore présent au retour")
		return false

	var post := mb.position
	mb._die()
	var saved := _saved_profile(arena)
	var message := ("%d/3" % souls) if fresh else "déjà"
	var announced: bool = message in arena.hud.banner
	t.check(announced and arena.profile.souls_count() == souls and saved.souls_count() == souls,
		"Âmes : %s crédite le profil sur disque à la première victoire seulement" % kind)
	t.check(BiomeRoomState.defeated(BiomeRoomState.read(arena.run, room), post),
		"Âmes : le poste de %s est enregistré comme vaincu" % kind)

	if not _cross(arena, previous, previous):
		return false
	var checkpoint := SaveStore.read(SaveStore.recovery_path(arena.save_dir), "reprise")
	var read_error := SaveStore.last_error
	var saved_run: Variant = checkpoint.get("run", {})
	# Relevés séparés : reprise trop ancienne (écriture ratée), reprise refusée, ou victoire absente.
	var fresh_checkpoint: bool = int(checkpoint.get("sector_version", -1)) == arena.sector_version
	var problem: String = arena.recovery_problem(checkpoint)
	var kept: bool = saved_run is Dictionary and BiomeRoomState.defeated(BiomeRoomState.read(saved_run, room), post)
	t.check(fresh_checkpoint and problem.is_empty() and kept,
		"Âmes : le point de reprise suivant conserve la victoire de %s (à jour %s, problème « %s », victoire %s, erreur « %s », journal %s)"
		% [kind, fresh_checkpoint, problem, kept, read_error, arena.save_log.slice(-3)])
	if not _cross(arena, room, room):
		return false
	t.check(arena.biome_miniboss == null, "Âmes : %s reste absent à la revisite après sa défaite" % kind)

	if room == BiomeLayout.FORET_GLADE and not _cross(arena, previous, previous):
		return false
	if not _cross(arena, finish[0], finish[0]) or not _cross(arena, finish[1], finish[1]):
		return false
	var boss: Enemy = arena.tier_boss
	if boss == null:
		t.check(false, "Âmes : le boss principal est présent pour terminer l’expédition")
		return false
	boss._die()
	return _cross(arena, finish[2], finish[2]) and _cross(arena, &"retour_refuge", SectorDefs.START)


func _check_sanctuary(arena: TestArena) -> void:
	var profile_on_disk := _saved_profile(arena)
	var quest := ReaperQuest.from_dict(profile_on_disk.reaper_quest)
	var soul_map: Dictionary = quest.to_dict()["souls"]
	var biomes: Array[StringName] = []
	for biome: String in soul_map:
		biomes.append(StringName(biome))
	biomes.sort()
	# Correctif CI : sort() ne range pas les StringName par ordre alphabétique ; on compare comme un ensemble.
	t.check(biomes.size() == 2 and biomes.has(&"biome_cretes") and biomes.has(&"biome_foret") and not quest.sanctuary_open(),
		"Âmes : les Crêtes et la Forêt donnent deux âmes distinctes et le Sanctuaire reste fermé")
	var puits_awarded := arena.profile.record_soul(BiomeLayout.PUITS, &"mini_boss_puits")
	var saved := arena._save_profile()
	quest = ReaperQuest.from_dict(_saved_profile(arena).reaper_quest)
	t.check(puits_awarded and saved and quest.souls_count() == 3 and quest.sanctuary_open(),
		"Âmes : l’âme des Puits complète le trio et ReaperQuest ouvre le Sanctuaire")


func _saved_profile(arena: TestArena) -> PlayerProfile:
	return PlayerProfile.from_dict(SaveStore.read(arena.profile_path, PlayerProfile.KIND))


func _cross(arena: TestArena, id: StringName, destination: StringName) -> bool:
	var gate := arena.gate_by_id(id)
	var hero := arena.local_hero()
	if gate == null or hero == null or not gate.is_open:
		t.check(false, "Âmes : seuil utilisable de %s vers %s" % [arena.encounter, destination])
		return false
	var before := arena.sector_version
	hero.global_position = RunGraph.gate_foot(gate.data)
	arena._process_gates(SectorGate.HOLD_TIME)
	var arrived := arena.encounter == destination and arena.sector_version == before + 1
	t.check(arrived, "Âmes : franchissement du seuil vers %s" % destination)
	return arrived
