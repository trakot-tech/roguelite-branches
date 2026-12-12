extends RefCounted

const MENU := preload("res://scenes/ui/main_menu.tscn")
const ARENA := preload("res://scenes/arena/test_arena.tscn")


func run(t: Node) -> void:
	var normal := "user://test_normal_for_organica_web_%d" % Time.get_ticks_usec()
	var preview := "user://test_organica_web_%d" % Time.get_ticks_usec()
	var world_path := SaveStore.world_path(normal)
	var recovery_path := SaveStore.recovery_path(normal)
	SaveStore.write(world_path, "monde", {"world": {"world_seed": 78}})
	SaveStore.write(recovery_path, "reprise", {"preuve": "ne pas modifier"})
	var normal_before := [FileAccess.get_sha256(world_path), FileAccess.get_sha256(recovery_path)]
	var before_flag := MainMenu.force_organica_web
	var before_intro := GameSettings.intro_seen
	GameSettings.intro_seen = true  # première ouverture déjà lue dans cette fixture
	var launches: Array[Dictionary] = []
	MainMenu.force_organica_web = false
	var desktop := _menu(t, normal, launches)
	t.check(desktop.find_child("TryOrganicaWeb", true, false) == null,
		"Organica Web : aucun bouton d’essai Organica en PC")
	desktop.queue_free()
	await t.get_tree().process_frame
	MainMenu.force_organica_web = true
	var web := _menu(t, normal, launches)
	var button := web.find_child("TryOrganicaWeb", true, false) as Button
	t.check(button != null and button.text == "Essayer Organica (solo, essai)"
		and button.get_parent().get_child(button.get_index() - 1).text.begins_with("Essayer la refonte : les Puits"),
		"Organica Web : bouton forcé derrière l’essai Les Puits")
	if button != null:
		button.pressed.emit()
	var cfg: Dictionary = launches[0].duplicate(true) if launches.size() == 1 else {}
	t.check(cfg.get("mode") == "solo" and cfg.get("organica_web_trial") == true
		and cfg.get("save_dir") == TestArena.ORGANICA_WEB_SAVE_DIR and cfg.get("biome_rooms") == true
		and cfg.get("dev") == false and cfg.get("guide") == false and cfg.get("recovery") == "resume",
		"Organica Web : le vrai bouton lance le solo isolé sans développeur")
	web.queue_free()
	await t.get_tree().process_frame
	if not cfg.is_empty():
		# La fixture garde les vrais drapeaux et ne remplace que le dossier de
		# l’essai ; une exécution locale des tests ne touche pas à son profil.
		cfg["save_dir"] = preview
		SaveStore.write(SaveStore.world_path(preview), "monde", {"world": {"world_seed": 12345}})
		await _exercise_travel(t, cfg, preview)
	t.check(normal_before == [FileAccess.get_sha256(world_path), FileAccess.get_sha256(recovery_path)],
		"Organica Web : monde et reprise ordinaires inchangés octet pour octet")
	MainMenu.force_organica_web = before_flag
	GameSettings.intro_seen = before_intro
	for dir: String in [preview, normal]:
		for child: String in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(child))
		DirAccess.remove_absolute(dir)


func _menu(t: Node, dir: String, launches: Array[Dictionary]) -> MainMenu:
	var menu: MainMenu = MENU.instantiate()
	menu.dry_run = true
	menu.save_dir = dir
	menu.launch_requested.connect(func(cfg: Dictionary) -> void: launches.append(cfg))
	t.add_child(menu)
	return menu


func _arena(t: Node, cfg: Dictionary) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.net_config = cfg.duplicate(true)
	arena.biome_mode = true
	arena.biome_rooms_enabled = true
	arena.organica_rooms = true
	t.add_child(arena)
	return arena


func _exercise_travel(t: Node, cfg: Dictionary, dir: String) -> void:
	var arena := _arena(t, cfg)
	var path := SaveStore.recovery_path(dir)
	var first := SaveStore.read(path, "reprise")
	var hero := arena.local_hero()
	t.check(arena.encounter == BiomeLayout.ORGANICA_WAITING and arena.organica_rooms_on()
		and not arena.dev_mode and not arena.coop_biomes_active and arena.recovery_problem(first) == "",
		"Organica Web : démarrage réel dans le hall et point de reprise valide")
	t.check(not arena.profile.retenue_note and not arena.run.has("final_flow")
		and arena.run.get("completed_biomes", []) == [] and hero.health.hp == hero.health.max_hp,
		"Organica Web : héros à ses PV natifs, pas de victoire ou récompense Retenue inventée")
	arena.net_config.erase("organica_web_trial")
	t.check(not arena._organica_waiting_valid(arena.run), "Organica Web : point de l’essai rejeté par le lancement normal")
	arena.net_config["organica_web_trial"] = true
	var previous := BiomeLayout.ORGANICA_WAITING
	var door := arena.gate_by_id(&"organica_entree")
	var saw_beast := false
	for i: int in range(5):
		if not is_instance_valid(door):
			break
		var from := arena.encounter
		arena._take_gate(door)
		await t.get_tree().physics_frame
		saw_beast = arena.actors.get_children().any(func(n: Node) -> bool: return n is OrganicaBeast)
		if saw_beast:
			break
		previous = from
		door = null
		for candidate: SectorGate in arena.gates:
			if candidate.is_open and candidate.data.get("to") != previous and candidate.data.get("to") != &"sortie":
				door = candidate
				break
	t.check(saw_beast and arena._organica_room_id(arena.encounter) >= 0,
		"Organica Web : le seuil et les portes natives permettent d’atteindre une salle peuplée")
	var saved := SaveStore.read(path, "reprise")
	var saved_id: Variant = saved.get("run", {}).get(SaveStore.DEFEAT_RUN_ID)
	t.check(saved.get("sector") == BiomeLayout.ORGANICA_WAITING and arena.recovery_problem(saved) == ""
		and saved.get("run", {}).has(TestArena.ORGANICA_FIELD) and not arena.quit_is_abandon()
		and arena.quit_effect() == &"checkpoint", "Organica Web : carte sauvegardée ; quitter conserve le seuil")
	arena.quit_after_abandon = false  # ne pas fermer le pilote de la suite
	arena.confirm_return_to_menu()
	arena.queue_free()
	await t.get_tree().process_frame
	var resumed := _arena(t, cfg)
	t.check(resumed.encounter == BiomeLayout.ORGANICA_WAITING and resumed.organica_rooms_on()
		and resumed.run.get(SaveStore.DEFEAT_RUN_ID) == saved_id and resumed.organica != null
		and not resumed.profile.retenue_note, "Organica Web : reprise réelle du même essai, au hall, sans progression normale")
	resumed.queue_free()
	await t.get_tree().process_frame
