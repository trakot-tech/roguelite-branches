extends RefCounted

const MESURE: GDScript = preload("res://tests/mesure_veilleur.gd")
const TOKEN: String = "jeton-retenue-lot6"


func run(t: Node) -> void:
	var sounds := Sfx.played.duplicate()
	var corpses := Servant.corpses.duplicate()
	var error_before := SaveStore.last_error
	var warning_before := SaveStore.last_warning
	var dir := "user://test_final_lot6_%d" % Time.get_ticks_usec()
	await _air_and_measure(t)
	await _carton(t)
	await _crash(t, dir.path_join("panne"))
	await _defeat_and_abandon(t, dir.path_join("echec"))
	await _guest(t, dir.path_join("coop"))
	await _history(t, dir.path_join("historique"))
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


func _open(t: Node, dir: String = "", coop: bool = false, hero_id: StringName = &"sabreur") -> TestArena:
	var arena: TestArena = MESURE.make_arena(hero_id, 1)
	if not dir.is_empty():
		arena.net_config.merge({"save_dir": dir, "recovery": "resume"})
	if coop:
		arena.net_config.merge({"mode": "host", "bind": "127.0.0.1", "port": 24995, "coop_biomes": true})
	t.add_child(arena)
	arena.set_physics_process(false)
	return arena


func _enter(t: Node, arena: TestArena) -> BossVeilleur:
	if arena.coop_biomes_active:
		arena.run["biome"] = String(WorldGraph.FINAL_ID)
		arena.run["boss_id"] = String(WorldGraph.FINAL_ID)
		arena.run["completed_biomes"] = [String(BiomeLayout.PUITS), String(BiomeLayout.CRETES), String(BiomeLayout.FORET)]
		arena.load_sector(BiomeLayout.FINAL_ROOM, "arrival")
	else:
		MESURE.open_retenue(arena)
	arena.write_recovery("arrival")
	var boss := arena.tier_boss as BossVeilleur
	t.check(is_instance_valid(boss), "Final 6 : Veilleur monté")
	if is_instance_valid(boss):
		boss.set_physics_process(false)
	return boss


func _air_and_measure(t: Node) -> void:
	var arena := _open(t, "", false, &"faucheuse")
	var boss := _enter(t, arena)
	t.check(arena.profile.faucheuse_unlocked() and arena.hero.data.hero_id == &"faucheuse" and arena.save_dir.is_empty(),
		"Final 6 : la mesure garde la Faucheuse dans un profil de test isolé")
	if is_instance_valid(boss):
		var guest := arena.spawn_guest(&"mage")
		arena.hero.position = Vector2(90, 100)
		guest.position = Vector2(130, 120)
		await t._frames(3)
		var far: Array[Rect2] = [Rect2(540, 0, 52, 320)]
		var near: Array[Rect2] = [Rect2(120, 0, 52, 320)]
		t.check(not arena.hero.is_on_floor() and not guest.is_on_floor() and boss._heroes_can_escape(far, boss.valve),
			"Final 6 : deux héros en vol hors de portée laissent passer l’annonce")
		t.check(not boss._heroes_can_escape(near, boss.valve),
			"Final 6 : un héros en vol à portée reporte une annonce sans issue vérifiée")
	await t._cleanup(arena)


func _carton(t: Node) -> void:
	var arena := _open(t)
	var boss := _enter(t, arena)
	if is_instance_valid(boss):
		boss._die()
		arena._step_final_victory(0.02)
		arena._step_final_victory(2.1)
		var carton: ExpeditionReport = arena.hud.final_carton
		t.check(is_instance_valid(carton) and arena.encounter == BiomeLayout.FINAL_ROOM,
			"Final 6 : le carton précède le retour")
		if is_instance_valid(carton):
			var pad := InputEventJoypadButton.new()
			pad.button_index = JOY_BUTTON_A
			pad.pressed = true
			carton._unhandled_input(pad)
			await t._frames(2)
		t.check(arena.encounter == SectorDefs.START and arena.profile.retenue_note and arena.world.expeditions_completed == 1,
			"Final 6 : le bouton A passe le carton et retrouve le Refuge")
		t.check(is_instance_valid(arena.hud.report_panel) and arena.hud.report_panel.data.get("title", "") == "Hautcreux traversé"
			and not NpcLines.boxes("vernelle.retenue.releve").is_empty(), "Final 6 : bilan propre et note lisible")
		boss = _enter(t, arena)
		if is_instance_valid(boss):
			boss._die()
			arena._step_final_victory(0.02)
			arena._step_final_victory(2.1)
			t.check(arena.encounter == SectorDefs.START and not is_instance_valid(arena.hud.final_carton)
				and arena.world.expeditions_completed == 2, "Final 6 : victoire suivante sans second carton ni découverte")
	await t._cleanup(arena)


func _crash(t: Node, dir: String) -> void:
	var arena := _open(t, dir)
	var boss := _enter(t, arena)
	var path := SaveStore.recovery_path(dir)
	var entry := SaveStore.read(path, "reprise")
	t.check(not entry.is_empty() and arena.recovery_problem(entry).is_empty()
		and not arena._final_confirmed(entry.get("run", {})), "Final 6 : seuil initial écrit et reprenable")
	if not is_instance_valid(boss) or entry.is_empty():
		await t._cleanup(arena)
		return
	DirAccess.make_dir_absolute(path + ".tmp")
	boss._die()
	arena._step_final_victory(0.02)
	var before := SaveStore.read(path, "reprise")
	t.check(before == entry and arena._final_pending and not arena.profile.retenue_note
		and arena.hud.banner.contains("n’a pas pu être écrit"),
		"Final 6 : écriture du reçu refusée, point de reprise et profil d’entrée intacts")
	DirAccess.remove_absolute(path + ".tmp")
	await t._cleanup(arena)
	arena = _open(t, dir)
	boss = arena.tier_boss as BossVeilleur
	t.check(arena.encounter == BiomeLayout.FINAL_ROOM and is_instance_valid(boss) and boss.is_alive(),
		"Final 6 : reprise au seuil avant confirmation")
	if not is_instance_valid(boss):
		await t._cleanup(arena)
		return
	boss._die()
	arena._step_final_victory(0.02)
	var confirmed := SaveStore.read(path, "reprise")
	t.check(arena._final_confirmed(confirmed.get("run", {})) and arena.world.expeditions_completed == 0,
		"Final 6 : reçu confirmé avant la clôture du monde")
	await t._cleanup(arena)
	var profile_path := PlayerProfile.path_for(dir)
	DirAccess.make_dir_absolute(profile_path + ".tmp")
	arena = _open(t, dir)
	t.check(arena.encounter == SectorDefs.START and arena.world.expeditions_completed == 1
		and SaveStore.recovery_exists(dir), "Final 6 : panne entre écritures du monde et du profil, reçu conservé")
	await t._cleanup(arena)
	DirAccess.remove_absolute(profile_path + ".tmp")
	arena = _open(t, dir)
	t.check(arena.encounter == SectorDefs.START and arena.world.expeditions_completed == 1 and arena.profile.retenue_note
		and not SaveStore.recovery_exists(dir), "Final 6 : reprise du bilan, réparation du profil, aucun double crédit")
	var carton := arena.hud.show_final_carton()
	var key := InputEventKey.new()
	key.physical_keycode = KEY_ENTER
	key.pressed = true
	carton._unhandled_input(key)
	t.check(not carton.visible, "Final 6 : Entrée ferme le carton")
	await t._cleanup(arena)


func _defeat_and_abandon(t: Node, dir: String) -> void:
	var arena := _open(t, dir)
	var boss := _enter(t, arena)
	if is_instance_valid(boss):
		boss._die()
		arena.hero.state = Hero.State.DEAD
		arena._on_hero_died()
		arena._step_final_victory(0.02)
		var path := SaveStore.recovery_path(dir)
		var failed := SaveStore.read(path, "reprise")
		t.check(failed.get("failed", false) and not arena._final_confirmed(failed.get("run", {})),
			"Final 6 : la chute simultanée prime sur une victoire en attente")
		await t._cleanup(arena)
		arena = _open(t, dir)
		t.check(arena.encounter == SectorDefs.START and arena.world.expedition_log[-1].get("outcome", "") == "echec",
			"Final 6 : la chute confirmée retrouve le bilan de défaite")
		_enter(t, arena)
		arena.quit_after_abandon = false
		arena.confirm_voluntary_quit()
		t.check(arena.world.expeditions_completed == 0 and not arena.profile.retenue_note
			and arena.world.expedition_log[-1].get("outcome", "") == "abandon",
			"Final 6 : abandon avant la victoire, aucune note ni crédit")
	await t._cleanup(arena)


func _guest(t: Node, dir: String) -> void:
	var arena := _open(t, dir, true)
	var guest := arena.spawn_guest(&"mage")
	arena.net.reserve_for(TOKEN)
	guest.set_absent(true)
	var boss := _enter(t, arena)
	if not is_instance_valid(boss):
		await t._cleanup(arena)
		return
	boss._die()
	arena._step_final_victory(0.02)
	var recipient := arena.net.coop_reward_recipient(NetSync.GUEST_SLOT)
	var snap := SaveStore.read(SaveStore.recovery_path(dir), "reprise")
	var pending: Dictionary = snap.get("coop_threshold_rewards", {})
	var batch: Dictionary = pending.get(recipient, {})
	t.check(not batch.is_empty() and arena.net._coop_pending_batch(recipient).is_empty(),
		"Final 6 : part de l’invité absent inscrite avant le versement")
	await t._cleanup(arena)
	arena = _open(t, dir, true)
	t.check(arena.encounter == SectorDefs.START and arena.net._coop_pending_batch(recipient) == batch,
		"Final 6 : le reçu de l’invité passe dans la file après la panne de l’hôte")
	var guest_path := dir.path_join("invite.sav")
	var profile := PlayerProfile.new()
	var progress_before := profile.progress.duplicate(true)
	var first := profile.commit_coop_rewards(guest_path, batch)
	profile = PlayerProfile.from_dict(SaveStore.read(guest_path, PlayerProfile.KIND))
	var repeated := profile.commit_coop_rewards(guest_path, batch)
	arena.net._ack_coop_profile_rewards(recipient, repeated)
	arena.net._ack_coop_profile_rewards(recipient, repeated)
	t.check(first.size() == 1 and first == repeated and profile.retenue_note and profile.progress == progress_before
		and arena.net._coop_pending_batch(recipient).is_empty() and arena.world.expeditions_completed == 1,
		"Final 6 : une panne avant l’acquittement et deux acquittements laissent une seule note, sans puissance")
	await t._cleanup(arena)


func _history(t: Node, dir: String) -> void:
	var world := WorldState.from_dict({"expeditions_started": 1})
	world.record_expedition_end("fin_contenu")
	t.check(world.expeditions_completed == 0 and world.content_end_returns == 1
		and ExpeditionReport.build("fin_contenu", {}).get("title", "") == "PALIER 1 FRANCHI"
		and not PlayerProfile.from_dict({}).retenue_note and RunFlow.from_dict({}).state == RunFlow.State.REFUGE,
		"Final 6 : l’ancienne fin de contenu et les anciennes sauvegardes gardent leur sens")
	world.expeditions_started += 1
	world.record_expedition_end(WorldState.HAUTCREUX_TRAVERSE)
	world.record_expedition_end(WorldState.HAUTCREUX_TRAVERSE)
	world = WorldState.from_dict(world.to_dict())
	world.shift_corruption("A", 100)
	t.check(world.expeditions_completed == 1 and world.corruption_of("A") == WorldState.CORRUPTION_BEGINNER_CAP,
		"Final 6 : le journal déduplique la clôture et garde le plafond historique")

	var arena: TestArena = MESURE.make_arena(&"sabreur", 1)
	arena.biome_mode = false
	arena.biome_rooms_enabled = false
	arena.net_config.merge({"save_dir": dir, "recovery": "resume"})
	t.add_child(arena)
	var gate := arena.gate_by_id(&"exit_a")
	arena._take_gate(gate)
	var path := SaveStore.recovery_path(dir)
	var old := SaveStore.read(path, "reprise")
	var sector: StringName = arena.encounter
	if not old.is_empty():
		old.erase("flow")
		SaveStore.write(path, "reprise", old)
	await t._cleanup(arena)
	arena = MESURE.make_arena(&"sabreur", 1)
	arena.biome_mode = false
	arena.biome_rooms_enabled = false
	arena.net_config.merge({"save_dir": dir, "recovery": "resume"})
	t.add_child(arena)
	t.check(not old.is_empty() and sector != SectorDefs.START and arena.encounter == sector
		and not arena.biome_run and arena.world.expeditions_completed == 0,
		"Final 6 : un ancien point de reprise sans champ de déroulé restaure le secteur historique")
	await t._cleanup(arena)
