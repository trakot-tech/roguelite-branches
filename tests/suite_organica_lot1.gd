extends RefCounted

const MESURE: GDScript = preload("res://tests/mesure_veilleur.gd")
const WEAPON: StringName = &"autel_lame_remanente"


func run(t: Node) -> void:
	var sounds := Sfx.played.duplicate()
	var corpses := Servant.corpses.duplicate()
	var error_before := SaveStore.last_error
	var warning_before := SaveStore.last_warning
	var dir := "user://test_organica_lot1_%d" % Time.get_ticks_usec()
	await _demo(t, dir.path_join("demo"))
	await _trial(t, dir.path_join("essai"))
	for subdir: String in DirAccess.get_directories_at(dir):
		var path := dir.path_join(subdir)
		for filename: String in DirAccess.get_files_at(path):
			DirAccess.remove_absolute(path.path_join(filename))
		DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(dir)
	Sfx.played = sounds
	Servant.corpses.assign(corpses)
	SaveStore.last_error = error_before
	SaveStore.last_warning = warning_before


func _open(t: Node, dir: String, trial: bool) -> TestArena:
	var arena: TestArena = MESURE.make_arena(&"sabreur", 1)
	arena.net_config.merge({"save_dir": dir, "recovery": "resume", "organica_trial": trial})
	t.add_child(arena)
	arena.set_physics_process(false)
	return arena


func _boss(t: Node, arena: TestArena) -> BossVeilleur:
	var boss := arena.tier_boss as BossVeilleur
	t.check(is_instance_valid(boss) and boss.is_alive(), "Organica 1 : Veilleur vivant au seuil d’entrée")
	if is_instance_valid(boss):
		boss.set_physics_process(false)
	return boss


func _demo(t: Node, dir: String) -> void:
	var arena := _open(t, dir, false)
	t.check(not arena.run.has(WorldGraph.EXTENDED_FIELD)
		and WorldGraph.retenue_exit(arena.run) == SectorDefs.START
		and not WorldGraph.destinations().has(WorldGraph.ORGANICA_ID),
		"Organica 1 : parcours étendu absent des départs et de la carte publics")
	MESURE.open_retenue(arena)
	await t._cleanup(arena)

	# Activer l’essai sur une ancienne reprise ne change pas le parcours déjà choisi.
	arena = _open(t, dir, true)
	var boss := _boss(t, arena)
	var gate := arena.gate_by_id(BiomeLayout.FINAL_EXIT)
	t.check(not WorldGraph.extended_enabled(arena.run) and is_instance_valid(gate)
		and gate.data.get("to", &"") == SectorDefs.START, "Organica 1 : la reprise historique garde la sortie Refuge")
	if is_instance_valid(boss):
		boss._die()
		arena._step_final_victory(0.02)
		arena._step_final_victory(2.1)
		var carton: ExpeditionReport = arena.hud.final_carton
		t.check(is_instance_valid(carton), "Organica 1 : carton public conservé")
		if is_instance_valid(carton):
			carton.close()
			await t._frames(2)
		t.check(arena.encounter == SectorDefs.START and arena.profile.retenue_note
			and arena.world.expeditions_completed == 1, "Organica 1 : Relevé et victoire publique au Refuge")
	await t._cleanup(arena)


func _trial(t: Node, dir: String) -> void:
	var arena := _open(t, dir, true)
	MESURE.open_retenue(arena)
	var path := SaveStore.recovery_path(dir)
	var entry := SaveStore.read(path, "reprise")
	var entry_run: Dictionary = entry.get("run", {})
	t.check(entry_run.get(WorldGraph.EXTENDED_FIELD, 0) == WorldGraph.EXTENDED_VERSION
		and arena.recovery_problem(entry).is_empty() and not arena._final_confirmed(entry_run),
		"Organica 1 : entrée de la Retenue versionnée avant victoire")
	var future := entry.duplicate(true)
	if not entry_run.is_empty():
		future["run"][WorldGraph.EXTENDED_FIELD] = WorldGraph.EXTENDED_VERSION + 1
		t.check(not arena.recovery_problem(future).is_empty(), "Organica 1 : version inconnue refusée")
	await t._cleanup(arena)

	arena = _open(t, dir, false)
	var boss := _boss(t, arena)
	if not is_instance_valid(boss):
		await t._cleanup(arena)
		return
	var gate := arena.gate_by_id(BiomeLayout.FINAL_EXIT)
	t.check(is_instance_valid(gate) and not gate.is_open
		and gate.data.get("to", &"") == BiomeLayout.ORGANICA_WAITING,
		"Organica 1 : reprise du parcours étendu, porte fermée avant le combat")
	arena.run["biome_gold"] = 37
	arena.hero.loadout.add_weapon_upgrade(WEAPON, &"sabreur")
	var upgrade: StringName = ProgressDefs.upgrades_of(&"sabreur")[0]
	arena.hero.add_run_upgrade(upgrade)
	var relic: StringName = &""
	for candidate: StringName in RelicDefs.ORDER:
		if RelicDefs.usable_by(candidate, &"sabreur") and arena.hero.loadout.add(candidate):
			relic = candidate
			break
	t.check(relic != &"", "Organica 1 : relique de contrôle équipée")
	boss._die()
	arena._step_final_victory(0.02)
	var receipt := SaveStore.read(path, "reprise")
	t.check(arena.recovery_problem(receipt).is_empty() and arena._final_confirmed(receipt.get("run", {}))
		and not arena._confirm_final_victory() and arena.world.expeditions_completed == 0,
		"Organica 1 : reçu intermédiaire unique, aucun crédit de clôture")
	await t._cleanup(arena)

	arena = _open(t, dir, true)
	t.check(arena.encounter == BiomeLayout.FINAL_ROOM and not is_instance_valid(arena.tier_boss),
		"Organica 1 : reprise après victoire sans rejouer le Veilleur")
	arena._step_final_victory(0.02)
	var report: ExpeditionReport = arena.hud.report_panel
	t.check(is_instance_valid(report) and String(report.data.get("title", "")).contains("Bilan intermédiaire")
		and not is_instance_valid(arena.hud.final_carton) and arena.profile.retenue_note,
		"Organica 1 : bilan intermédiaire et Relevé sans carton final")
	if is_instance_valid(report):
		report.close()
		await t._frames(2)
	gate = arena.gate_by_id(BiomeLayout.FINAL_EXIT)
	t.check(is_instance_valid(gate) and gate.is_open, "Organica 1 : porte physique ouverte par le reçu")
	if is_instance_valid(gate):
		var rect := gate.rect()
		arena.hero.position = Vector2(rect.get_center().x, rect.end.y)
		arena._step_final_victory(SectorGate.HOLD_TIME / 2.0)
		t.check(arena.encounter == BiomeLayout.FINAL_ROOM, "Organica 1 : maintien de la porte requis")
		arena._step_final_victory(SectorGate.HOLD_TIME / 2.0)
	_check_waiting(t, arena, relic, upgrade)
	await t._cleanup(arena)

	arena = _open(t, dir, true)
	_check_waiting(t, arena, relic, upgrade)
	t.check(arena.profile.retenue_note and not arena._confirm_final_victory(),
		"Organica 1 : reprise après passage, Relevé acquis et crédit non rejouable")
	if arena.encounter == BiomeLayout.ORGANICA_WAITING:
		arena.quit_after_abandon = false
		arena.confirm_voluntary_quit()
		t.check(arena.encounter == SectorDefs.START and arena.world.expeditions_completed == 0,
			"Organica 1 : quitter l’attente clôt l’expédition sans victoire")
	await t._cleanup(arena)


func _check_waiting(t: Node, arena: TestArena, relic: StringName, upgrade: StringName) -> void:
	t.check(arena.encounter == BiomeLayout.ORGANICA_WAITING and arena.expedition_live()
		and arena.world.expeditions_completed == 0 and not is_instance_valid(arena.tier_boss),
		"Organica 1 : salle d’attente sans boss ni victoire complète")
	t.check(arena.run.get("biome_gold", 0) == 37 and relic in arena.hero.loadout.relics
		and WEAPON in arena.hero.loadout.weapon_upgrades and upgrade in arena.hero.run_upgrades,
		"Organica 1 : le seuil et sa reprise gardent l’or, l’équipement et les améliorations")
