extends "res://tests/suite_gen_visible_lot1.gd"


func run(runner: Node) -> void:
	t = runner
	tree = runner.get_tree()
	runner_scene = tree.current_scene
	var intro_seen := GameSettings.intro_seen
	var auto_quit := tree.auto_accept_quit
	var old_message := MainMenu.last_message
	var old_error := SaveStore.last_error
	var old_warning := SaveStore.last_warning
	var sounds := Sfx.played.duplicate()
	var corpses := Servant.corpses.duplicate()
	GameSettings.intro_seen = true
	await _check_switch_and_gains("host")
	await _check_switch_and_gains("solo")
	await _check_archive()
	GameSettings.intro_seen = intro_seen
	MainMenu.last_message = old_message
	tree.auto_accept_quit = auto_quit
	SaveStore.last_error = old_error
	SaveStore.last_warning = old_warning
	Sfx.played = sounds
	Servant.corpses.assign(corpses)


func _check_switch_and_gains(mode: String) -> void:
	var dir := "user://test_gen_visible_switch_%s_%d" % [mode, Time.get_ticks_usec()]
	SaveStore.write(SaveStore.world_path(dir), "monde", {"world": {"world_seed": SEED}})
	var arena := _launch(dir)
	if not is_instance_valid(arena):
		t.check(false, "Correctifs Puits : lancement de la partie source")
		return
	if not (_cross(arena, &"exit_a", BiomeLayout.ENTRY)
			and _cross(arena, &"puits_passage", BiomeLayout.CACHOT)
			and _cross(arena, &"puits_passage", BiomeLayout.DESCENTE)):
		await _close(arena)
		_clean_dir(dir)
		return
	_kill_miniboss(arena)
	arena.award(NetSync.HOST_SLOT, HERO, 43, 0, 7, {})
	var xp := _xp(arena.profile)
	var essence := int(arena.profile.progress.get("essence", 0))
	var path := PlayerProfile.path_for(dir)
	var before := SaveStore.read(path, PlayerProfile.KIND)
	t.check(_xp(PlayerProfile.from_dict(before)) < xp and essence >= 7,
		"Correctifs Puits : les gains attendent la clôture")
	if not _cross(arena, &"puits_retour", BiomeLayout.CACHOT):
		await _close(arena)
		_clean_dir(dir)
		return
	var checkpoint := SaveStore.read(SaveStore.recovery_path(dir), "reprise")
	await _close(arena)

	var menu := _fresh_menu(dir)
	# biomes=false reproduit la demande de déroulé de ?historique=1 hors navigateur.
	menu._launch({"mode": mode, "biomes": false, "port": 0, "guide": false, "no_journal": true})
	t.check(menu._screens[&"room_switch"].visible and tree.root.get_node_or_null("TestArena") == null
		and SaveStore.read(SaveStore.recovery_path(dir), "reprise") == checkpoint,
		"Correctifs Puits : %s propose les deux choix avant de toucher à la reprise" % mode)
	(menu._first_focus[&"room_switch"] as Button).pressed.emit()
	arena = tree.root.get_node_or_null("TestArena") as TestArena
	if not is_instance_valid(arena):
		t.check(false, "Correctifs Puits : reprise depuis le choix de mode")
		menu.queue_free()
		await t._frames(1)
		_clean_dir(dir)
		return
	t.check(arena.encounter == BiomeLayout.CACHOT and _xp(arena.profile) == xp
		and int(arena.profile.progress.get("essence", 0)) == essence and arena.profile.souls_count() == 1,
		"Correctifs Puits : seuil, XP, essence et première âme relus après panne")
	await _close(arena)

	menu = _fresh_menu(dir)
	menu._launch({"mode": mode, "biomes": false, "port": 0, "guide": false, "no_journal": true})
	_press(menu, &"room_switch", "Clore l’expédition et changer de mode")
	arena = tree.root.get_node_or_null("TestArena") as TestArena
	if not is_instance_valid(arena):
		t.check(false, "Correctifs Puits : lancement après clôture confirmée")
		menu.queue_free()
		await t._frames(1)
		_clean_dir(dir)
		return
	var log_entries := arena.world.expedition_log
	var hosting := mode == "host"
	var expected_flow: bool = arena.biome_run == hosting and arena.coop_biomes_active == hosting
	if hosting:
		for i: int in TestArena.BIOME_EXITS.size():
			var gate := arena.gate_by_id(TestArena.BIOME_EXITS[i])
			expected_flow = expected_flow and is_instance_valid(gate) and gate.is_open \
				and gate.data.get("to", &"") == WorldGraph.room_start(WorldGraph.starts()[i])
	t.check(arena.encounter == SectorDefs.START and expected_flow and arena.save_dir == dir
		and arena.net.is_host() == hosting and log_entries.size() == 1
		and log_entries[0].get("outcome", "") == "abandon" and not FileAccess.file_exists(SaveStore.recovery_path(dir))
		and _xp(arena.profile) == xp and int(arena.profile.progress.get("essence", 0)) == essence,
		"Correctifs Puits : clôture sauvegardée et mode %s ouvert" % mode)
	if arena.net.is_host():
		arena.net.close()
	await _close(arena)

	# Reconstitue la fenêtre de panne entre monde et profil, puis relit deux fois.
	t.check(SaveStore.write(path, PlayerProfile.KIND, before, true)
		and SaveStore.write(SaveStore.recovery_path(dir), "reprise", checkpoint),
		"Correctifs Puits : état disque d’une clôture partielle")
	for retry: int in range(2):
		arena = _launch(dir, {"recovery": "resume"})
		if not is_instance_valid(arena):
			t.check(false, "Correctifs Puits : relance de la clôture")
			break
		t.check(arena.world.expedition_log.size() == 1 and arena.profile.expeditions_played == 1
			and _xp(arena.profile) == xp and int(arena.profile.progress.get("essence", 0)) == essence,
			"Correctifs Puits : gains de clôture appliqués une seule fois (lecture %d)" % retry)
		await _close(arena)
	_clean_dir(dir)


func _check_archive() -> void:
	var dir := "user://test_gen_visible_archive_%d" % Time.get_ticks_usec()
	var rooms := dir + "_salles"
	SaveStore.write(SaveStore.world_path(dir), "monde", {"world": {"world_seed": SEED + 1}})
	SaveStore.write(SaveStore.world_path(rooms), "monde", {"world": {"world_seed": SEED}})
	var source := _launch(rooms)
	if not is_instance_valid(source):
		t.check(false, "Correctifs Puits : lancement du monde à archiver")
		return
	_cross(source, &"exit_a", BiomeLayout.ENTRY)
	var snap := SaveStore.read(SaveStore.recovery_path(rooms), "reprise")
	await _close(source)
	var archives := DirAccess.get_directories_at("user://archives_mondes")
	var menu := _fresh_menu(dir, true)
	var focus := menu._first_focus[&"main"] as Button
	t.check(is_instance_valid(focus) and focus.text == "Reprendre l'expédition",
		"Correctifs Puits : le menu montre la reprise du dossier suffixé")
	_press(menu, &"new_world", "Archiver ce monde et en commencer un nouveau")
	t.check(FileAccess.file_exists(SaveStore.world_path(dir)) and not FileAccess.file_exists(SaveStore.world_path(rooms))
		and not FileAccess.file_exists(SaveStore.recovery_path(rooms)),
		"Correctifs Puits : seul le monde suffixé est archivé")
	var found := false
	for archive: String in DirAccess.get_directories_at("user://archives_mondes"):
		if archives.has(archive):
			continue
		found = true
		var folder := "user://archives_mondes".path_join(archive)
		t.check(not snap.is_empty() and SaveStore.read(SaveStore.recovery_path(folder), "reprise") == snap,
			"Correctifs Puits : l’archive contient la reprise affichée")
		_clean_dir(folder)
	t.check(found, "Correctifs Puits : l’archive a été créée")
	menu.queue_free()
	await t._frames(1)
	_clean_dir(dir)
	_clean_dir(rooms)


func _fresh_menu(dir: String, experimental: bool = false) -> MainMenu:
	var menu: MainMenu = MENU.instantiate()
	menu.save_dir = dir
	menu.experimental_rooms = experimental
	menu.guide_cards_enabled = false
	t.add_child(menu)
	return menu


func _press(menu: MainMenu, screen: StringName, caption: String) -> void:
	var scroll := menu._screens[screen] as ScrollContainer
	for node: Node in scroll.get_child(0).get_children():
		var button := node as Button
		if is_instance_valid(button) and button.text == caption:
			button.pressed.emit()
			return
	t.check(false, "Correctifs Puits : bouton absent " + caption)
