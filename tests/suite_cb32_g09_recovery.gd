extends RefCounted

const G09 := preload("res://scripts/progression/p04_g09_profile_migration.gd")
const MENU := preload("res://scenes/ui/main_menu.tscn")
const BACKUP := G09.BACKUP_SUFFIX
const STAGE := G09.STAGE_SUFFIX
const ROLLBACK := G09.ROLLBACK_SUFFIX
const ORIGINAL := {"version": 2, "members": {"sabreur": 81, "mage": 92}, "techniques": []}

var t: Node
var root_dir: String


func run(runner: Node) -> void:
	if OS.has_feature("web"):
		return
	t = runner
	root_dir = "user://test_cb32_recovery_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	for cut: String in ["copie_partielle", "copie_temporaire", "copie_publiée", "candidat_partiel",
			"candidat_prêt", "original_écarté", "candidat_installé"]:
		_reopen_cut(cut)
	_refuse_ambiguous_recovery()
	_disk_full()
	await _menu_refuses_backup()
	for dir: String in DirAccess.get_directories_at(root_dir):
		var folder := root_dir.path_join(dir)
		for file: String in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(folder.path_join(file))
		DirAccess.remove_absolute(folder)
	DirAccess.remove_absolute(root_dir)


func _profile(name: String) -> String:
	var path := PlayerProfile.path_for(root_dir.path_join(name))
	var stale := ORIGINAL.duplicate(true)
	stale["members"]["sabreur"] = 1
	if not SaveStore.write(path, PlayerProfile.KIND, ORIGINAL) \
			or not SaveStore.write(path + ".bak", PlayerProfile.KIND, stale):
		t.check(false, "CB32 %s : profil jetable et secours distinct" % name)
		return ""
	return path


func _partial(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string("écriture interrompue")
	file.close()
	return true


func _reopen_cut(cut: String) -> void:
	var path := _profile(cut)
	if path.is_empty():
		return
	var before := FileAccess.get_sha256(path)
	var stale := FileAccess.get_sha256(path + ".bak")
	var candidate := ORIGINAL.duplicate(true)
	candidate[G09.FIELD] = G09.plan_file(path, true)["extension"]
	var ready := true
	match cut:
		"copie_partielle":
			ready = _partial(path + BACKUP + ".tmp")
		"copie_temporaire":
			ready = DirAccess.copy_absolute(path, path + BACKUP + ".tmp") == OK
		_:
			ready = DirAccess.copy_absolute(path, path + BACKUP) == OK
	if cut == "candidat_partiel":
		ready = ready and _partial(path + STAGE + ".tmp")
	if cut in ["candidat_prêt", "original_écarté", "candidat_installé"]:
		ready = ready and SaveStore.write(path + STAGE, PlayerProfile.KIND, candidate, false, false)
	if cut in ["original_écarté", "candidat_installé"]:
		ready = ready and DirAccess.rename_absolute(path, path + ROLLBACK) == OK
	if cut == "candidat_installé":
		ready = ready and DirAccess.rename_absolute(path + STAGE, path) == OK
	var lease := SaveSessionLease.new()
	if not ready or not lease.acquire([path.get_base_dir()]):
		t.check(false, "CB32 %s : état de coupure et bail" % cut)
		return
	var interrupted := FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""
	t.check(G09.prepare_native(path, false, lease) == G09.Result.OFF
		and G09.prepare_native(path, true, null) == G09.Result.LOCK_REQUIRED
		and (FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "") == interrupted,
		"CB32 %s : OFF et appel sans bail laissent le profil dans son état initial" % cut)
	if cut == "original_écarté":
		G09.test_write_failure = G09.TestWriteFailure.STAGE
		var restore := G09.prepare_native(path, true, lease)
		G09.test_write_failure = G09.TestWriteFailure.NONE
		t.check(restore == G09.Result.WRITE_FAILED and FileAccess.get_sha256(path) == before,
			"CB32 entre deux renommages Windows : original restauré octet pour octet avant la tentative")
	var status := G09.prepare_native(path, true, lease)
	var expected := G09.Result.ALREADY if cut == "candidat_installé" else G09.Result.MIGRATED
	t.check(status == expected and SaveStore.read(path, PlayerProfile.KIND) == candidate and SaveStore.last_error == ""
		and FileAccess.get_sha256(path + BACKUP) == before and FileAccess.get_sha256(path + ".bak") == stale
		and _scratch_absent(path), "CB32 %s : reprise sous bail, même original et même secours natif" % cut)
	if cut == "candidat_installé":
		t.check(FileAccess.get_sha256(path) == interrupted, "CB32 candidat installé : aucun retour à l’ancien principal")
	lease.release()


func _refuse_ambiguous_recovery() -> void:
	var path := _profile("transaction_incohérente")
	if path.is_empty():
		return
	var before := FileAccess.get_sha256(path)
	var stale := FileAccess.get_sha256(path + ".bak")
	var lease := SaveSessionLease.new()
	if DirAccess.copy_absolute(path + ".bak", path + BACKUP) != OK \
			or DirAccess.rename_absolute(path, path + ROLLBACK) != OK \
			or not lease.acquire([path.get_base_dir()]):
		t.check(false, "CB32 transaction incohérente : préparation")
		return
	t.check(G09.prepare_native(path, true, lease) == G09.Result.UNREADABLE
		and not FileAccess.file_exists(path) and FileAccess.get_sha256(path + ROLLBACK) == before
		and FileAccess.get_sha256(path + BACKUP) == stale and FileAccess.get_sha256(path + ".bak") == stale,
		"CB32 transaction incohérente : les deux originaux possibles restent disponibles")
	lease.release()


func _disk_full() -> void:
	for failure in [G09.TestWriteFailure.COPY, G09.TestWriteFailure.STAGE]:
		var path := _profile("disque_plein_%d" % failure)
		if path.is_empty():
			continue
		var lease := SaveSessionLease.new()
		if not lease.acquire([path.get_base_dir()]):
			t.check(false, "CB32 disque plein : bail")
			continue
		var before := FileAccess.get_sha256(path)
		var stale := FileAccess.get_sha256(path + ".bak")
		G09.test_write_failure = failure
		var status := G09.prepare_native(path, true, lease)
		G09.test_write_failure = G09.TestWriteFailure.NONE
		var after_copy: bool = failure == G09.TestWriteFailure.STAGE
		var copy_ok := FileAccess.get_sha256(path + BACKUP) == before if after_copy \
			else not FileAccess.file_exists(path + BACKUP)
		t.check(status == (G09.Result.WRITE_FAILED if after_copy else G09.Result.BACKUP_FAILED)
			and FileAccess.get_sha256(path) == before and FileAccess.get_sha256(path + ".bak") == stale
			and copy_ok and _scratch_absent(path), "CB32 disque plein simulé : principal intact (%d)" % failure)
		lease.release()
		var reopened := SaveSessionLease.new()
		t.check(reopened.acquire([path.get_base_dir()]) and G09.prepare_native(path, true, reopened) == G09.Result.MIGRATED
			and FileAccess.get_sha256(path + BACKUP) == before, "CB32 disque plein : nouvel essai sous un nouveau bail")
		reopened.release()


func _scratch_absent(path: String) -> bool:
	for suffix: String in [BACKUP + ".tmp", STAGE + ".tmp", STAGE, STAGE + ".bak", ROLLBACK]:
		if FileAccess.file_exists(path + suffix):
			return false
	return true


func _menu_refuses_backup() -> void:
	var path := _profile("menu")
	if path.is_empty():
		return
	var dir := path.get_base_dir()
	var world_path := SaveStore.world_path(dir)
	var world := WorldState.new()
	world.world_seed = 56
	if not SaveStore.write(world_path, "monde", {"world": world.to_dict()}) or not _partial(path):
		t.check(false, "CB32 menu : monde et principal illisible")
		return
	var corrupt := FileAccess.get_sha256(path)
	var stale := FileAccess.get_sha256(path + ".bak")
	var world_sha := FileAccess.get_sha256(world_path)
	var intro := GameSettings.intro_seen
	var auto_quit := t.get_tree().auto_accept_quit
	var message := MainMenu.last_message
	GameSettings.intro_seen = true
	var menu: MainMenu = MENU.instantiate()
	menu.save_dir = dir
	menu.guide_cards_enabled = false
	t.add_child(menu)
	menu._archive_current_world(true)
	t.check(is_instance_valid(menu._status) and menu._status.text.begins_with("Migration G09 reportée")
		and FileAccess.get_sha256(world_path) == world_sha and FileAccess.get_sha256(path) == corrupt
		and FileAccess.get_sha256(path + ".bak") == stale and not FileAccess.file_exists(path + BACKUP),
		"CB32 Nouveau monde : refus d’archiver sans réinstaller le secours natif")
	menu.queue_free()
	await t._frames(1)
	MainMenu.last_message = message
	GameSettings.intro_seen = intro
	t.get_tree().auto_accept_quit = auto_quit
