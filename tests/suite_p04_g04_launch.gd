extends RefCounted

const MENU := preload("res://scenes/ui/main_menu.tscn")


func run(t: Node) -> void:
	var menu := MENU.instantiate() as MainMenu
	menu.dry_run = true
	await t.get_tree().process_frame
	t.add_child(menu)
	var outputs: Array[Dictionary] = []
	menu.launch_requested.connect(func(cfg: Dictionary) -> void: outputs.append(cfg.duplicate(true)))
	for mode: String in ["host", "solo"]:
		menu._launch({"mode": mode, "recovery": "abandon", "net_test": "g04_fixture", P04Troncon.FLAG: true})
		var out: Dictionary = outputs.back()
		t.check(out.get("recovery") == "abandon", "G04 %s : abandon explicite conservé" % mode)
		menu._launch({"mode": mode, "net_test": "g04_fixture", P04Troncon.FLAG: true})
		t.check(outputs.back().get("recovery") == "resume", "G04 %s : reprise par défaut" % mode)
	menu._launch({"mode": "client", "net_test": "g04_fixture", "save_dir": "user://g04-test-normal", P04Troncon.FLAG: true})
	var client: Dictionary = outputs.back()
	t.check(not client.has("token") and not client.has("coop_profile_path"),
		"G04 : aucune identité lue ou créée avant la négociation")
	t.check(client.get("save_dir", "") == "user://g04-test-normal",
		"G04 : le lancement garde le dossier normal comme solution native")
	menu.queue_free()
	await t.get_tree().process_frame
	await _abandon_actual_pilot(t)


func _abandon_actual_pilot(t: Node) -> void:
	var tree := t.get_tree()
	var runner := tree.current_scene
	var original_dir := P04Troncon.test_save_dir
	var dir := "user://test_p04_g04_abandon_%d" % Time.get_ticks_usec()
	var helper: RefCounted = preload("res://tests/suite_p04_g04_live.gd").new()
	helper.seed_fixture(dir)
	var arena: TestArena = await helper.launch(tree, dir, "sabreur", true)
	var ready: bool = await helper.enter_descente(tree, arena)
	var cp := SaveStore.recovery_path(dir)
	t.check(ready and SaveStore.read(cp, "reprise").get("sector") == BiomeLayout.DESCENTE,
		"G04 abandon : un vrai seuil se trouve sur disque")
	await helper.close(tree, runner, arena)
	var menu := MENU.instantiate() as MainMenu
	tree.root.add_child(menu)
	tree.current_scene = menu
	menu._launch({"mode": "solo", "recovery": "abandon", "guide": false, "save_dir": dir,
		P04Troncon.FLAG: true})
	await tree.process_frame
	arena = tree.current_scene as TestArena
	var world_save: Dictionary = SaveStore.read(SaveStore.world_path(dir), "monde").get("world", {})
	var entries := WorldState._dicts(world_save.get("expedition_log", []))
	t.check(is_instance_valid(arena) and arena.encounter == SectorDefs.START and not SaveStore.recovery_exists(dir)
		and entries.any(func(e: Dictionary) -> bool: return e.get("outcome") == "abandon"),
		"G04 abandon : revient au Refuge et clôt réellement la reprise")
	await helper.close(tree, runner, arena)
	for name: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(name))
	DirAccess.remove_absolute(dir)
	P04Troncon.test_save_dir = original_dir
