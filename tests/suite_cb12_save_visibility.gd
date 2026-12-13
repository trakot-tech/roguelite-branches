extends RefCounted

const MENU := preload("res://scenes/ui/main_menu.tscn")
const ARENA := preload("res://scenes/arena/test_arena.tscn")


func run(t: Node) -> void:
	var tree := t.get_tree()
	var runner := tree.current_scene
	var intro := GameSettings.intro_seen
	var accepts_quit := tree.auto_accept_quit
	GameSettings.intro_seen = true
	await tree.process_frame
	var root := "user://test_cb12_d4_%d" % Time.get_ticks_usec()
	var dir := root.path_join("ordinary")
	DirAccess.make_dir_recursive_absolute(dir)
	var profile_path := PlayerProfile.path_for(dir)
	var checkpoint := SaveStore.recovery_path(dir)
	_write(profile_path, "profil coupé, premier")
	_write(checkpoint, "reprise tronquée")
	_write(checkpoint + ".bak", "secours tronqué")
	var arena := await _play(tree, dir)
	t.check(arena != null and arena.encounter == SectorDefs.START, "D4 : Jouer en solo ouvre effectivement le Refuge")
	if arena != null:
		t.check(arena.hud.banner.contains("Profil illisible") and arena.hud.banner.contains("Point de reprise illisible"),
			"D4 : les deux diagnostics restent visibles après chargement du Refuge")
		t.check(arena.world.expedition_log.size() == 1 and arena.world.expedition_log[0]["outcome"] == "abandon",
			"D4 : une seule fermeture de l’expédition interrompue")
	t.check(_archived(profile_path).has("profil coupé, premier")
		and _archived(checkpoint).has("reprise tronquée") and _archived(checkpoint + ".bak").has("secours tronqué")
		and not SaveStore.recovery_exists(dir), "D4 : principal et secours archivés avant retrait, octets intacts")
	await _close(tree, runner, arena)
	_write(profile_path, "profil coupé, deuxième")
	var previous := _archived(profile_path)
	arena = await _play(tree, dir)
	var after := _archived(profile_path)
	t.check(previous.size() == 1 and after.size() == 2 and after.has("profil coupé, premier")
		and after.has("profil coupé, deuxième"), "D4 : deux incidents gardent deux archives à noms distincts")
	await _close(tree, runner, arena)
	await _backup(t, tree, runner, root.path_join("backup"))
	await _io_failure(t, tree, runner, root.path_join("io"))
	GameSettings.intro_seen = intro
	tree.auto_accept_quit = accepts_quit
	for name: String in DirAccess.get_directories_at(root):
		var sub := root.path_join(name)
		for file: String in DirAccess.get_files_at(sub):
			DirAccess.remove_absolute(sub.path_join(file))
		DirAccess.remove_absolute(sub)
	DirAccess.remove_absolute(root)


func _backup(t: Node, tree: SceneTree, runner: Node, dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	var path := SaveStore.recovery_path(dir)
	var source := await _play(tree, dir)
	if source == null:
		t.check(false, "D4 : préparation du seuil réel")
		return
	var gate := source.gate_by_id(&"exit_a")
	if gate != null:
		source._take_gate(gate)
	var crossed := source.encounter == BiomeLayout.ENTRY
	t.check(crossed and FileAccess.file_exists(path), "D4 : le secours est préparé par le véritable seuil V4")
	if not crossed:
		await _close(tree, runner, source)
		return
	var seed := source.world.world_seed
	var original := FileAccess.get_sha256(path)
	await _close(tree, runner, source)
	if DirAccess.copy_absolute(path, path + ".bak") != OK:
		t.check(false, "D4 : copie de secours valide préparée")
		return
	_write(path, "principal tronqué")
	var damaged := FileAccess.get_sha256(path)
	var resume := await _play(tree, dir, true)
	t.check(resume != null and resume.encounter == BiomeLayout.ENTRY and resume.world.world_seed == seed
		and resume.hud.banner.contains("Copie de secours de la reprise relue"),
		"D4 : bouton Reprendre, secours réellement chargé et message visible")
	t.check(FileAccess.get_sha256(path + ".bak") == original and FileAccess.get_sha256(path) == damaged,
		"D4 : chargement sans écrasement du principal ou de la bonne copie")
	await _close(tree, runner, resume)


func _io_failure(t: Node, tree: SceneTree, runner: Node, dir: String) -> void:
	# Sur Linux un nom de 240 octets est possible, le suffixe d'archive dépasse 255.
	# Dossier privé de test, aucune modification de permissions et aucune sauvegarde réelle.
	if not OS.has_feature("linux"):
		return
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join("a".repeat(240))
	if not _write(path, "profil coupé, archive impossible"):
		t.check(false, "D4 : fixture d’erreur I/O préparée")
		return
	var sha := FileAccess.get_sha256(path)
	var arena := ARENA.instantiate() as TestArena
	arena.net_config = {"mode": "solo", "save_dir": dir, "coop_profile_path": path, "guide": false, "no_journal": true}
	tree.root.add_child(arena)
	await tree.process_frame
	t.check(arena.profile.archive_blocked and arena.hud.banner.contains("copie de sécurité impossible") and not arena._profile_synced,
		"D4 : échec d’archive signalé, aucune reconstruction persistée")
	t.check(not arena._save_profile() and FileAccess.get_sha256(path) == sha and _archived(path).is_empty(),
		"D4 : même une sauvegarde ultérieure ne remplace pas l’original après échec I/O")
	await _close(tree, runner, arena)


func _play(tree: SceneTree, dir: String, resume: bool = false) -> TestArena:
	var menu := MENU.instantiate() as MainMenu
	menu.save_dir = dir
	menu.guide_cards_enabled = false
	tree.root.add_child(menu)
	tree.current_scene = menu
	var button := menu.find_child("ResumeExpedition", true, false) as Button if resume else menu._solo_button
	if button == null:
		menu.queue_free()
		return null
	button.pressed.emit()
	await tree.process_frame
	return tree.current_scene as TestArena


func _close(tree: SceneTree, runner: Node, arena: TestArena) -> void:
	tree.current_scene = runner
	if is_instance_valid(arena):
		arena.queue_free()
	await tree.process_frame


func _write(path: String, text: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(text)
	file.close()
	return true


func _archived(path: String) -> Array[String]:
	var result: Array[String] = []
	for file: String in DirAccess.get_files_at(path.get_base_dir()):
		if file.begins_with(path.get_file() + ".") and file.ends_with(".illisible") \
				and not (not path.ends_with(".bak") and file.begins_with(path.get_file() + ".bak.")):
			result.append(FileAccess.get_file_as_string(path.get_base_dir().path_join(file)))
	return result
