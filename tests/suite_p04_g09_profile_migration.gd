extends RefCounted

const Migration = preload("res://scripts/progression/p04_g09_profile_migration.gd")
const FIXTURES := "res://tests/fixtures/p04_g09"
const CASES := {"neuf": [0, 0, 0], "avance": [2, 1, 0], "pre_v4": [0, 0, 0], "duo": [0, 0, 1]}


func run(t: Node) -> void:
	var dir := "user://test_p04_g09_%d" % Time.get_ticks_usec()
	var prev_count := SaveStore.test_count_all_writes
	var prev_calls := SaveStore.test_all_write_calls
	SaveStore.test_count_all_writes = true
	for name: String in CASES:
		var fixture: Variant = str_to_var(FileAccess.get_file_as_string(FIXTURES.path_join(name + ".variant")))
		t.check(fixture is Dictionary, "G09 %s : fixture Variant native lisible" % name)
		if fixture is Dictionary:
			_exercise(t, dir, name, fixture)
	_protect_bad_data(t, dir)
	SaveStore.test_count_all_writes = prev_count
	SaveStore.test_all_write_calls = prev_calls
	for child: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(child))
	DirAccess.remove_absolute(dir.path_join("bloque.sav.avant-g09"))
	DirAccess.remove_absolute(dir)


func _exercise(t: Node, dir: String, name: String, fixture: Dictionary) -> void:
	var path := dir.path_join(name + ".sav")
	if not SaveStore.write(path, PlayerProfile.KIND, fixture) \
			or not SaveStore.write(path + ".bak", PlayerProfile.KIND, {"version": 1, "expeditions_played": 1}):
		t.check(false, "G09 %s : créer les deux fichiers de recette" % name)
		return
	var before := FileAccess.get_sha256(path)
	var old_backup := FileAccess.get_sha256(path + ".bak")
	var original := SaveStore.read(path, PlayerProfile.KIND)
	var native_before := PlayerProfile.from_dict(original)
	var calls := SaveStore.test_all_write_calls
	t.check(Migration.migrate_file(path) == Migration.Result.OFF and FileAccess.get_sha256(path) == before
		and FileAccess.get_sha256(path + ".bak") == old_backup and not FileAccess.file_exists(path + Migration.BACKUP_SUFFIX)
		and SaveStore.test_all_write_calls == calls, "G09 %s : OFF, zéro écriture et octets identiques" % name)
	t.check(Migration.migrate_file(path, true) == Migration.Result.MIGRATED,
		"G09 %s : migration explicite sur une copie" % name)
	var migrated := SaveStore.read(path, PlayerProfile.KIND)
	t.check(SaveStore.last_error == "" and not migrated.is_empty(),
		"G09 %s : nouveau principal relu et vérifié par SaveStore" % name)
	var marker: Dictionary = migrated.get(Migration.FIELD, {})
	var ranks: Dictionary = marker.get("weapons", {})
	var ranks_ok: bool = marker.get("version") == Migration.VERSION and ranks.size() == CASES[name].size()
	for i: int in Migration.HEROES.size():
		var hero := Migration.HEROES[i]
		var rank: int = CASES[name][i]
		var invested := 0
		for j: int in range(1, rank + 1):
			invested += ProgressDefs.weapon_stages(StringName(hero))[j]["cost"]
		ranks_ok = ranks_ok and ranks.get(hero, {}) == {"rank": rank, "historical_essence": invested}
	t.check(ranks_ok, "G09 %s : rang distinct, dépense passée mesurée sans nouveau débit" % name)
	var unchanged := migrated.duplicate(true)
	unchanged.erase(Migration.FIELD)
	t.check(unchanged == original and FileAccess.get_sha256(path + ".bak") == old_backup
		and FileAccess.get_sha256(path + Migration.BACKUP_SUFFIX) == before,
		"G09 %s : tous les champs bruts intacts, original exact et secours natif non écrasé" % name)
	var after := FileAccess.get_sha256(path)
	calls = SaveStore.test_all_write_calls
	t.check(Migration.migrate_file(path, true) == Migration.Result.ALREADY and FileAccess.get_sha256(path) == after
		and FileAccess.get_sha256(path + Migration.BACKUP_SUFFIX) == before
		and FileAccess.get_sha256(path + ".bak") == old_backup and SaveStore.test_all_write_calls == calls,
		"G09 %s : deuxième passage sans écriture, fichiers strictement identiques" % name)
	var native_after := PlayerProfile.from_dict(migrated)
	var gameplay_projection := native_after.to_dict()
	var carried_marker: Variant = gameplay_projection.get(Migration.FIELD)
	gameplay_projection.erase(Migration.FIELD)
	t.check(carried_marker == marker and gameplay_projection == native_before.to_dict()
		and native_after.faucheuse_unlocked() == native_before.faucheuse_unlocked(),
		"G09 %s : données ajoutées préservées, progression de jeu inchangée" % name)
	var old_copy := dir.path_join(name + ".repli.sav")
	var moved := DirAccess.copy_absolute(path + Migration.BACKUP_SUFFIX, old_copy) == OK
	t.check(moved and FileAccess.get_sha256(old_copy) == before
		and PlayerProfile.from_dict(SaveStore.read(old_copy, PlayerProfile.KIND)).to_dict() == native_before.to_dict(),
		"G09 %s : retour exact possible depuis la copie d’avant migration" % name)
	if name == "avance":
		var sabre := ProgressBook.hero(native_after.progress, &"sabreur")
		var mage := ProgressBook.hero(native_after.progress, &"mage")
		t.check(sabre["nodes"].size() == 3 and sabre["path"] == &"berserker" and mage["nodes"].size() == 2
			and mage["path"] == &"cryomancien" and migrated["progress"]["essence"] == 17 and migrated["progress"]["gold"] == 742,
			"G09 avancé : talents, voies actives et soldes attendus, pas de test égalitaire vide")
	if name == "duo":
		var previous_state := native_after.to_dict()
		calls = SaveStore.test_all_write_calls
		t.check(native_after.faucheuse_unlocked() and native_after.coop_receipts.size() == 2
			and native_after.commit_coop_rewards(path, {"fixture-duo-001": {"hero": "faucheuse", "xp": 999}}).has("fixture-duo-001")
			and native_after.to_dict() == previous_state and FileAccess.get_sha256(path) == after
			and SaveStore.test_all_write_calls == calls, "G09 duo : Faucheuse et reçus conservés, aucun double crédit")


func _protect_bad_data(t: Node, dir: String) -> void:
	var path := dir.path_join("illisible.sav")
	var backup := path + ".bak"
	SaveStore.write(backup, PlayerProfile.KIND, {"version": 1, "expeditions_played": 4})
	FileAccess.open(path, FileAccess.WRITE).store_string("profil abîmé")
	var before := FileAccess.get_sha256(path)
	var copy := FileAccess.get_sha256(backup)
	var calls := SaveStore.test_all_write_calls
	t.check(Migration.migrate_file(path, true) == Migration.Result.UNREADABLE
		and FileAccess.get_sha256(path) == before and FileAccess.get_sha256(backup) == copy
		and SaveStore.test_all_write_calls == calls and not FileAccess.file_exists(path + Migration.BACKUP_SUFFIX),
		"G09 : principal illisible jamais écrasé malgré un secours lisible")
	var missing := dir.path_join("absent.sav")
	t.check(Migration.migrate_file(missing, true) == Migration.Result.UNREADABLE and not FileAccess.file_exists(missing),
		"G09 : profil absent non créé")
	var rejected := [{
		"version": 999,
	}, {
		"version": 2, Migration.FIELD: {"version": 999},
	}, {
		"version": 2, "progress": {"heroes": {&"sabreur": {"weapon": 75}}},
	}, {
		"version": 2, "progress": {"heroes": {&"sabreur": {"weapon": "2"}}},
	}]
	for i: int in rejected.size():
		var bad := dir.path_join("inconnu_%d.sav" % i)
		SaveStore.write(bad, PlayerProfile.KIND, rejected[i])
		var hash := FileAccess.get_sha256(bad)
		calls = SaveStore.test_all_write_calls
		t.check(Migration.migrate_file(bad, true) == Migration.Result.UNSUPPORTED
			and FileAccess.get_sha256(bad) == hash and SaveStore.test_all_write_calls == calls,
			"G09 : format futur ou rang invalide %d refusé, zéro écriture" % i)

	var blocked := dir.path_join("bloque.sav")
	SaveStore.write(blocked, PlayerProfile.KIND, {"version": 1})
	var start := FileAccess.get_sha256(blocked)
	DirAccess.make_dir_absolute(blocked + Migration.BACKUP_SUFFIX)
	t.check(Migration.migrate_file(blocked, true) == Migration.Result.BACKUP_FAILED
		and FileAccess.get_sha256(blocked) == start and not FileAccess.file_exists(blocked + Migration.STAGE_SUFFIX),
		"G09 : impossibilité de sauvegarder l’original, copie de travail retirée et principal intact")
