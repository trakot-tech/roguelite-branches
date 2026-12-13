extends RefCounted

const MENU := preload("res://scenes/ui/main_menu.tscn")


func run(t: Node) -> void:
	var tree := t.get_tree()
	var runner := tree.current_scene
	var auto_quit := tree.auto_accept_quit
	var normal := "user://test_normal_for_organica_web_%d" % Time.get_ticks_usec()
	var preview := "user://test_organica_web_%d" % Time.get_ticks_usec()
	var world_path := SaveStore.world_path(normal)
	var recovery_path := SaveStore.recovery_path(normal)
	var profile_path := PlayerProfile.path_for(normal)
	SaveStore.write(world_path, "monde", {"world": {"world_seed": 78}})
	SaveStore.write(recovery_path, "reprise", {"preuve": "ne pas modifier"})
	PlayerProfile.new().save(profile_path)
	var normal_before := [FileAccess.get_sha256(world_path), FileAccess.get_sha256(recovery_path), FileAccess.get_sha256(profile_path)]
	var before_flag := MainMenu.force_organica_web
	var before_dir := MainMenu.test_organica_web_dir
	var before_intro := GameSettings.intro_seen
	var before_message := MainMenu.last_message
	var before_autopilot := ParcoursWeb.force_mode
	GameSettings.intro_seen = true  # démarrer au menu plutôt qu'à la première ouverture
	MainMenu.force_organica_web = false
	var desktop := MENU.instantiate() as MainMenu
	t.add_child(desktop)
	t.check(desktop.find_child("TryOrganicaWeb", true, false) == null,
		"Organica Web : aucun bouton d’essai Organica en PC")
	desktop.queue_free()
	await tree.process_frame

	MainMenu.force_organica_web = true
	MainMenu.test_organica_web_dir = preview
	ParcoursWeb.force_mode = "autopilote"
	SaveStore.write(SaveStore.world_path(preview), "monde", {"world": {"world_seed": 12345}})
	var web := MENU.instantiate() as MainMenu
	web.save_dir = normal
	tree.root.add_child(web)
	tree.current_scene = web  # le pilote reste un frère vivant pendant les vrais changements de scène
	var button := _button(web)
	t.check(button != null and button.text == "Essayer Organica (solo, essai)"
		and button.get_parent().get_child(button.get_index() - 1).text.begins_with("Essayer la refonte : les Puits"),
		"Organica Web : bouton forcé derrière l’essai Les Puits")
	await _exercise_travel(t, tree, preview)
	_test_archive_source_change(t)
	t.check(normal_before == [FileAccess.get_sha256(world_path), FileAccess.get_sha256(recovery_path), FileAccess.get_sha256(profile_path)],
		"Organica Web : monde, profil et reprise ordinaires inchangés octet pour octet")
	var close := tree.current_scene
	tree.current_scene = runner
	if is_instance_valid(close) and close != runner:
		close.queue_free()
	await tree.process_frame
	tree.auto_accept_quit = auto_quit
	MainMenu.force_organica_web = before_flag
	MainMenu.test_organica_web_dir = before_dir
	MainMenu.last_message = before_message
	GameSettings.intro_seen = before_intro
	ParcoursWeb.force_mode = before_autopilot
	for dir: String in [preview, normal]:
		for child: String in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(child))
		DirAccess.remove_absolute(dir)


func _button(menu: MainMenu) -> Button:
	return menu.find_child("TryOrganicaWeb", true, false) as Button if menu != null else null


func _click(tree: SceneTree) -> TestArena:
	var button := _button(tree.current_scene as MainMenu)
	if button == null:
		return null
	button.pressed.emit()
	await tree.process_frame
	return tree.current_scene as TestArena


func _return_to_menu(tree: SceneTree, arena: TestArena) -> MainMenu:
	arena.toggle_pause()
	arena.pause_menu._btn_menu.pressed.emit()
	arena.pause_menu._btn_b.pressed.emit()
	for i: int in range(8):
		await tree.process_frame
		if tree.current_scene is MainMenu:
			return tree.current_scene as MainMenu
	return null


func _reach_beast(tree: SceneTree, arena: TestArena) -> bool:
	var previous := BiomeLayout.ORGANICA_WAITING
	var door := arena.gate_by_id(&"organica_entree")
	for i: int in range(5):
		if not is_instance_valid(door):
			break
		var from := arena.encounter
		arena._take_gate(door)
		await tree.physics_frame
		if arena.actors.get_children().any(func(n: Node) -> bool: return n is OrganicaBeast):
			return arena._organica_room_id(arena.encounter) >= 0
		previous = from
		door = null
		for candidate: SectorGate in arena.gates:
			if candidate.is_open and candidate.data.get("to") != previous and candidate.data.get("to") != &"sortie":
				door = candidate
				break
	return false


func _run_id(arena: TestArena) -> Variant:
	return arena.run.get(SaveStore.DEFEAT_RUN_ID)


func _exercise_travel(t: Node, tree: SceneTree, dir: String) -> void:
	var arena := await _click(tree)
	t.check(is_instance_valid(arena) and arena.encounter == BiomeLayout.ORGANICA_WAITING
		and arena.organica_rooms_on() and arena.save_dir == dir and arena.net_config.get("mode") == "solo"
		and not arena.dev_mode and not arena.coop_biomes_active and not arena.net_config.get("guide", true),
		"Organica Web : vrai clic → MainMenu._start_arena → arène solo isolée au hall")
	if not is_instance_valid(arena):
		return
	t.check(ParcoursWeb.requested_mode() == "autopilote" and arena.get_node_or_null("ParcoursWeb") == null
		and arena.local_hero().use_device_input, "Organica Web : l’autopilote demandé ne prive jamais le joueur des commandes")
	var path := SaveStore.recovery_path(dir)
	var first := SaveStore.read(path, "reprise")
	var hero := arena.local_hero()
	t.check(not first.is_empty() and arena.recovery_problem(first) == "" and not arena.profile.retenue_note
		and not arena.run.has("final_flow") and arena.run.get("completed_biomes", []) == [] and hero.health.hp == hero.health.max_hp,
		"Organica Web : reprise valide et héros neuf, aucun Relevé ou victoire Retenue")
	arena.net_config.erase("organica_web_trial")
	t.check(not arena._organica_waiting_valid(arena.run), "Organica Web : point de l’essai rejeté par le lancement normal")
	arena.net_config["organica_web_trial"] = true
	t.check(await _reach_beast(tree, arena), "Organica Web : les portes natives mènent à une salle peuplée")
	var saved := SaveStore.read(path, "reprise")
	var saved_id: Variant = _run_id(arena)
	t.check(saved.get("sector") == BiomeLayout.ORGANICA_WAITING and arena.recovery_problem(saved) == ""
		and saved.get("run", {}).has(TestArena.ORGANICA_FIELD) and not arena.quit_is_abandon()
		and arena.quit_effect() == &"checkpoint", "Organica Web : carte sauvegardée ; quitter conserve le seuil")
	var menu := await _return_to_menu(tree, arena)
	t.check(is_instance_valid(menu) and _button(menu) != null, "Organica Web : les boutons de pause rouvrent le vrai menu")
	arena = await _click(tree)
	t.check(is_instance_valid(arena) and arena.encounter == BiomeLayout.ORGANICA_WAITING
		and arena.organica_rooms_on() and _run_id(arena) == saved_id and arena.organica != null
		and not arena.profile.retenue_note, "Organica Web : nouveau clic, même essai et même carte au seuil")
	if not is_instance_valid(arena):
		return
	t.check(await _reach_beast(tree, arena), "Organica Web : nouvelle entrée dans une salle peuplée après reprise")
	hero = arena.local_hero()
	hero.health.invulnerable_time = 0.0
	hero.receive_hit(DamageInfo.make(hero.health.max_hp + 5, &"recette_organica_web"), null)
	var terminal := SaveStore.apply_recovery_defeat(path, SaveStore.read(path, "reprise"))
	t.check(hero.is_dead() and terminal.get("failed", false) and _run_id(arena) == saved_id,
		"Organica Web : vraie mort en salle, reprise terminale avant le retour automatique")
	menu = await _return_to_menu(tree, arena)
	t.check(is_instance_valid(menu) and SaveStore.apply_recovery_defeat(path, SaveStore.read(path, "reprise")).get("failed", false),
		"Organica Web : retour au menu avant le délai, défaite toujours enregistrée")
	arena = await _click(tree)
	t.check(is_instance_valid(arena) and arena.encounter == BiomeLayout.ORGANICA_WAITING
		and _run_id(arena) != saved_id and arena.hero.health.hp == arena.hero.health.max_hp
		and arena.world.expedition_log.filter(func(e: Dictionary) -> bool:
			return e.get("outcome") == "echec" and e.get(SaveStore.DEFEAT_RUN_ID) == saved_id).size() == 1
		and not SaveStore.apply_recovery_defeat(path, SaveStore.read(path, "reprise")).get("failed", false),
		"Organica Web : clic après mort, nouvel essai vivant au hall, défaite clôturée une seule fois")
	if not is_instance_valid(arena):
		return
	# Attendre aussi la relance automatique (le joueur peut ne pas ouvrir la pause).
	var previous_id: Variant = _run_id(arena)
	t.check(await _reach_beast(tree, arena), "Organica Web : salle peuplée pour le cas sans quitter")
	hero = arena.local_hero()
	hero.health.invulnerable_time = 0.0
	hero.receive_hit(DamageInfo.make(hero.health.max_hp + 5, &"recette_organica_web"), null)
	for i: int in range(int(ceilf(TestArena.RESPAWN_DELAY * 60.0)) + 15):
		await tree.physics_frame
		if arena.encounter == BiomeLayout.ORGANICA_WAITING and _run_id(arena) != previous_id:
			break
	t.check(arena.encounter == BiomeLayout.ORGANICA_WAITING and _run_id(arena) != previous_id
		and arena.hero.health.hp == arena.hero.health.max_hp,
		"Organica Web : sans quitter, la défaite ramène aussi dans un nouvel essai au hall")
	menu = await _return_to_menu(tree, arena)
	if not is_instance_valid(menu):
		t.check(false, "Organica Web : revenir avant le scénario de fichier incompatible")
		return
	var current := SaveStore.read(path, "reprise")
	var previous_run: String = current["run"][SaveStore.DEFEAT_RUN_ID]
	var receipt := path + ".defaite"
	t.check(SaveStore.record_recovery_defeat(path, current["world"]["world_seed"],
		current["run"]["expedition"], [], previous_run),
		"Organica Web : reçu de défaite indépendant créé avant la corruption")
	var receipt_before := FileAccess.get_sha256(receipt)
	current["world"] = "format-incompatible"
	t.check(SaveStore.write(path, "reprise", current, true, false),
		"Organica Web : fixture de reprise à en-tête incompatible")
	var raw_backup := FileAccess.open(path + ".bak", FileAccess.WRITE)
	if raw_backup != null:
		raw_backup.store_string("Sauvegarde interrompue – été\n")
		raw_backup.close()
	var main_before := FileAccess.get_sha256(path)
	var backup_before := FileAccess.get_sha256(path + ".bak")
	arena = await _click(tree)
	t.check(is_instance_valid(arena) and arena.encounter == BiomeLayout.ORGANICA_WAITING
		and _run_id(arena) != previous_run and arena.recovery_problem(SaveStore.read(path, "reprise")) == "",
		"Organica Web : clic avec reprise incompatible, nouvel essai valide sans impasse au Refuge")
	var archives := _archives(dir)
	t.check(archives.size() == 2 and not main_before.is_empty() and not backup_before.is_empty()
		and main_before != backup_before and main_before in archives.values() and backup_before in archives.values(),
		"Organica Web : les deux archives uniques contiennent exactement leurs octets d’origine, accents inclus")
	if not is_instance_valid(arena):
		return
	t.check(not receipt_before.is_empty() and FileAccess.file_exists(receipt)
		and FileAccess.get_sha256(receipt) == receipt_before
		and arena.world.expedition_log.all(func(e: Dictionary) -> bool:
			return e.get(SaveStore.DEFEAT_RUN_ID) != previous_run),
		"Organica Web : une reprise incompatible ne permet ni d’effacer le reçu ni d’inventer la clôture")


func _archives(dir: String) -> Dictionary:
	var result := {}
	for f: String in DirAccess.get_files_at(dir):
		if f.ends_with(".illisible"):
			result[f] = FileAccess.get_sha256(dir.path_join(f))
	return result


func _test_archive_source_change(t: Node) -> void:
	var dir := "user://test_organica_web_archive_%d" % Time.get_ticks_usec()
	var path := SaveStore.recovery_path(dir)
	DirAccess.make_dir_recursive_absolute(dir)
	for candidate: String in [path, path + ".bak"]:
		var raw := FileAccess.open(candidate, FileAccess.WRITE)
		if raw != null:
			raw.store_string("Enregistrement interrompu : " + candidate)
			raw.close()
	var a := SaveStore.prepare_organica_archive(path)
	var b := SaveStore.prepare_organica_archive(path)
	t.check(not a.is_empty() and not b.is_empty() and a.get("key") != b.get("key")
		and _archives(dir).size() == 4 and FileAccess.file_exists(path) and FileAccess.file_exists(path + ".bak"),
		"Organica Web : préparation répétée, quatre noms uniques, aucun original retiré")
	var changed := FileAccess.open(path + ".bak", FileAccess.WRITE)
	if changed != null:
		changed.store_string("Nouvelle copie reçue entre-temps")
		changed.close()
	t.check(not SaveStore.retire_archived_organica_recovery(path, a)
		and FileAccess.file_exists(path) and FileAccess.file_exists(path + ".bak")
		and FileAccess.get_file_as_string(path + ".bak") == "Nouvelle copie reçue entre-temps",
		"Organica Web : remplacement d’un original pendant l’attente détecté, aucun retrait")
	for f: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)
