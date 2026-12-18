extends RefCounted

const Migration = preload("res://scripts/progression/p04_g09_profile_migration.gd")
const MENU = preload("res://scenes/ui/main_menu.tscn")


func run(t: Node) -> void:
	var dir := "user://test_cb13_g09_%d" % Time.get_ticks_usec()
	var original_path := dir.path_join("profil.sav.test-original")
	var path := PlayerProfile.path_for(dir)
	var old_error := SaveStore.last_error
	var old_warning := SaveStore.last_warning
	var original := PlayerProfile.new()
	original.members = {"sabreur": 123, "mage": 456, "faucheuse": 789}
	original.add_techniques([&"prison_givre"])
	original.count_expedition("335:7")
	original.progress["gold"] = 742
	original.progress["essence"] = 17
	var sabre := ProgressBook.hero(original.progress, &"sabreur")
	sabre["weapon"] = 2
	sabre["xp"] = 1200
	sabre["nodes"] = [&"maitrise_katana"]
	original.coop_receipts["cb13-old"] = true
	var ready: bool = original.save(original_path) and DirAccess.copy_absolute(original_path, path) == OK
	t.check(ready, "CB13 G09 : profil synthétique et copie de travail légitimes")
	if ready:
		await _exercise(t, dir, path, original_path)
	_clean(dir)
	SaveStore.last_error = old_error
	SaveStore.last_warning = old_warning


func _exercise(t: Node, dir: String, path: String, source: String) -> void:
	var initial := FileAccess.get_sha256(source)
	var legacy := PlayerProfile.load_or_migrate(path, {})
	t.check(not legacy.to_dict().has(Migration.FIELD) and legacy.save(path)
		and not SaveStore.read(path, PlayerProfile.KIND).has(Migration.FIELD),
		"CB13 G09 : charger puis sauvegarder l'ancien profil ne fabrique pas d'extension")
	# Retour à la copie originale, jamais au profil de jeu.
	if DirAccess.copy_absolute(source, path) != OK:
		t.check(false, "CB13 G09 : restaurer la copie de recette")
		return
	t.check(Migration.migrate_file(path) == Migration.Result.OFF and FileAccess.get_sha256(path) == initial
		and not FileAccess.file_exists(path + Migration.BACKUP_SUFFIX),
		"CB13 G09 : OFF sans écriture sur la copie")
	if Migration.migrate_file(path, true) != Migration.Result.MIGRATED:
		t.check(false, "CB13 G09 : la migration explicite sur copie a échoué")
		return
	var before_load := FileAccess.get_sha256(path)
	var raw := SaveStore.read(path, PlayerProfile.KIND)
	var expected := {"version": 1, "weapons": {
		"sabreur": {"rank": 2, "historical_essence": 70},
		"mage": {"rank": 0, "historical_essence": 0},
		"faucheuse": {"rank": 0, "historical_essence": 0}}}
	var loaded := PlayerProfile.load_or_migrate(path, {})
	t.check(raw.get(Migration.FIELD) == expected and FileAccess.get_sha256(path) == before_load
		and FileAccess.get_sha256(source) == initial and FileAccess.get_sha256(path + Migration.BACKUP_SUFFIX) == initial,
		"CB13 G09 : ouverture sans écriture, marqueur v1 et original exact")
	if raw.get(Migration.FIELD) != expected or loaded.to_dict().get(Migration.FIELD) != expected:
		t.check(false, "CB13 G09 : extension validée manquante")
		return
	var from_raw := PlayerProfile.from_dict(raw)
	raw[Migration.FIELD]["weapons"]["sabreur"]["rank"] = 0
	var out := from_raw.to_dict()
	out[Migration.FIELD]["weapons"]["mage"]["rank"] = 3
	t.check(from_raw.to_dict().get(Migration.FIELD) == expected,
		"CB13 G09 : aucune référence partagée avec l'entrée ou la sortie, jusque dans les rangs")
	_opaque_versions(t, dir, loaded)

	# Une évolution légitime après migration ne doit pas recapturer le rang historique.
	var sabre := ProgressBook.hero(loaded.progress, &"sabreur")
	sabre["weapon"] = 3
	loaded.progress["essence"] = 23
	t.check(loaded.save(path), "CB13 G09 : écriture du profil par le jeu")
	var saved := SaveStore.read(path, PlayerProfile.KIND)
	t.check(saved.get(Migration.FIELD) == expected and saved.get("progress") == loaded.progress
		and saved.get("coop_receipts") == {"cb13-old": true},
		"CB13 G09 : une sauvegarde ordinaire préserve l'instantané, les soldes et l'ancien reçu")

	var batch := {"cb13-new": {"hero": "sabreur", "xp": 19, "essence": 3, "stats": {}}}
	var ids := loaded.commit_coop_rewards(path, batch)
	var paid := SaveStore.read(path, PlayerProfile.KIND)
	var paid_sha := FileAccess.get_sha256(path)
	t.check(ids == ["cb13-new"] and paid.get(Migration.FIELD) == expected
		and paid.get("coop_receipts") == {"cb13-old": true, "cb13-new": true}
		and int(ProgressBook.hero(loaded.progress, &"sabreur")["xp"]) == 1219 and loaded.progress["essence"] == 26,
		"CB13 G09 : vrai nouveau reçu enregistré avec gains et extension")
	t.check(loaded.commit_coop_rewards(path, batch) == ["cb13-new"]
		and FileAccess.get_sha256(path) == paid_sha and FileAccess.get_sha256(path + Migration.BACKUP_SUFFIX) == initial,
		"CB13 G09 : relais doublé sans gain ni réécriture, copie de retour intacte")
	await _archive_via_menu(t, dir, path, expected, paid)


func _opaque_versions(t: Node, dir: String, sample: PlayerProfile) -> void:
	var future := {"version": 2, "weapons": {"autre_hero": {"tier": 19}},
		"métadonnées": {"réservé": [1, {"opaque": "à conserver"}]}}
	var future_input := sample.to_dict()
	future_input[Migration.FIELD] = future.duplicate(true)
	var future_profile := PlayerProfile.from_dict(future_input)
	future_input[Migration.FIELD]["métadonnées"]["réservé"][1]["opaque"] = "modifié"
	var output := future_profile.to_dict()
	output[Migration.FIELD]["métadonnées"]["réservé"][1]["opaque"] = "autre modification"
	var future_path := dir.path_join("profil.sav.futur")
	t.check(future_profile.save(future_path) and SaveStore.read(future_path, PlayerProfile.KIND).get(Migration.FIELD) == future,
		"CB13 G09 : version future, champs inconnus et données imbriquées conservés en écriture réelle")
	for special: Variant in [{}, null, 172, "opaque"]:
		var payload := sample.to_dict()
		payload[Migration.FIELD] = special
		var candidate := PlayerProfile.from_dict(payload)
		var saved := candidate.to_dict()
		t.check(saved.has(Migration.FIELD) and saved[Migration.FIELD] == special,
			"CB13 G09 : champ présent distinct d'un champ absent (%s)" % var_to_str(special))


func _archive_via_menu(t: Node, dir: String, path: String, expected: Dictionary, paid: Dictionary) -> void:
	var world := WorldState.new()
	world.world_seed = 335
	if not SaveStore.write(SaveStore.world_path(dir), "monde", {"world": world.to_dict()}):
		t.check(false, "CB13 G09 : créer le monde synthétique")
		return
	var archive_root := "user://archives_mondes"
	var prev_dirs := DirAccess.get_directories_at(archive_root) if DirAccess.dir_exists_absolute(archive_root) else PackedStringArray()
	var prev_intro := GameSettings.intro_seen
	var prev_auto := t.get_tree().auto_accept_quit
	var prev_message := MainMenu.last_message
	GameSettings.intro_seen = true
	var menu: MainMenu = MENU.instantiate()
	menu.save_dir = dir
	menu.guide_cards_enabled = false
	t.add_child(menu)
	menu.show_screen(&"new_world")
	var panel: Control = menu._screens[&"new_world"]
	for node: Node in panel.get_child(0).get_children():
		var button := node as Button
		if button != null and button.text.begins_with("Archiver ce monde"):
			button.pressed.emit()
			break
	var new_dirs := DirAccess.get_directories_at(archive_root) if DirAccess.dir_exists_absolute(archive_root) else PackedStringArray()
	var has_world := false
	for archive: String in new_dirs:
		if prev_dirs.has(archive):
			continue
		var folder := archive_root.path_join(archive)
		has_world = has_world or FileAccess.file_exists(SaveStore.world_path(folder))
		_clean(folder)
	var after := SaveStore.read(path, PlayerProfile.KIND)
	t.check(has_world and not FileAccess.file_exists(SaveStore.world_path(dir))
		and after.get(Migration.FIELD) == expected and after.get("coop_receipts") == paid.get("coop_receipts")
		and after.get("progress") == paid.get("progress")
		and FileAccess.get_sha256(path + Migration.BACKUP_SUFFIX) == FileAccess.get_sha256(dir.path_join("profil.sav.test-original")),
		"CB13 G09 : bouton Nouveau monde archive le monde sans perdre le marqueur, le carnet ou les reçus")
	menu.queue_free()
	await t._frames(1)
	GameSettings.intro_seen = prev_intro
	t.get_tree().auto_accept_quit = prev_auto
	MainMenu.last_message = prev_message


func _clean(dir: String) -> void:
	for file_name: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file_name))
	DirAccess.remove_absolute(dir)
