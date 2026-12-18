extends RefCounted
## G09 derrière son vrai point d'entrée natif : préparation, bail, _ready() puis profil en jeu.
## Démarre sur les mannequins : le Refuge écrirait normalement monde et profil au premier chargement.
const ARENA := preload("res://scenes/arena/test_arena.tscn")
const Migration := preload("res://scripts/progression/p04_g09_profile_migration.gd")
const FIXTURES := "res://tests/fixtures/p04_g09"
const TRAINING: StringName = &"training"
const CASES := {"neuf": [0, 0, 0], "avance": [2, 1, 0], "pre_v4": [0, 0, 0], "duo": [0, 0, 1]}
const NAMES: Array[String] = ["sabreur", "mage", "faucheuse"]
const LEGACY_COST := [0, 20, 70, 170]

var t: Node
var root_dir: String


func run(runner: Node) -> void:
	t = runner
	if OS.has_feature("web"):
		return
	root_dir = "user://test_p04_g09_runtime_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var previous := [SaveStore.test_count_all_writes, SaveStore.test_all_write_calls, SaveStore.last_error, SaveStore.last_warning]
	SaveStore.test_count_all_writes = true
	for fixture_name: String in CASES:
		var raw := _fixture(fixture_name)
		t.check(not raw.is_empty(), "G09 jeu %s : fixture native lue" % fixture_name)
		if not raw.is_empty():
			await _positive(fixture_name, raw)
	var baseline := _fixture("avance")
	if not baseline.is_empty():
		await _without_migration("défaut OFF", "off", baseline, null, true)
		await _without_migration("ON sans bail", "no_lease", baseline, true, false)
		await _without_migration("ON bail d’un autre dossier", "wrong_lease", baseline, true, true, root_dir.path_join("unrelated"))
		await _protected_bad_data(baseline)
		await _purchase_reload_reward(baseline)
		await _missing_profile()

	_rm_tree(root_dir)
	SaveStore.test_count_all_writes = previous[0]
	SaveStore.test_all_write_calls = previous[1]
	SaveStore.last_error = previous[2]
	SaveStore.last_warning = previous[3]


func _fixture(fixture_name: String) -> Dictionary:
	var raw: Variant = str_to_var(FileAccess.get_file_as_string(FIXTURES.path_join(fixture_name + ".variant")))
	return raw if raw is Dictionary else {}


func _populate(dir: String, raw: Dictionary) -> bool:
	# La fixture garde sa version, ses champs et sa progression bruts. Seuls les membres manquants
	# (neuf et historique) sont fixés avant la capture pour éviter la réparation native ensure_members().
	var payload := raw.duplicate(true)
	var members: Dictionary = payload.get("members", {})
	if not members.has("sabreur"):
		members["sabreur"] = 123
	if not members.has("mage"):
		members["mage"] = 456
	payload["members"] = members
	var world := WorldState.new()
	world.world_seed = 78
	world.expeditions_started = int(payload.get("expeditions_played", 0))
	world.techniques_unlocked.assign(payload.get("techniques", []))
	for counted: String in payload.get("counted", []):
		var parts := counted.split(":")
		if parts.size() == 2:
			world.world_seed = int(parts[0])
			world.expedition_log.append({"expedition": int(parts[1]), "outcome": "retour"})
	var path := PlayerProfile.path_for(dir)
	var old_backup := payload.duplicate(true)
	old_backup["fixture_bak_only"] = true
	return SaveStore.write(SaveStore.world_path(dir), "monde", {"world": world.to_dict()}) \
		and SaveStore.write(path, PlayerProfile.KIND, payload) \
		and SaveStore.write(path + ".bak", PlayerProfile.KIND, old_backup)


func _start(dir: String, flag: Variant, lease_required: bool = true, lease_dir: String = "") -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	var lease: SaveSessionLease
	if lease_required:
		lease = SaveSessionLease.new()
		var directories: Array[String] = [dir if lease_dir.is_empty() else lease_dir]
		if not lease.acquire(directories):
			t.check(false, "G09 jeu : acquisition du vrai bail natif (%s)" % directories[0])
			arena.free()
			return null
	arena.save_session_lease = lease
	arena.start_encounter = TRAINING
	arena.auto_respawn = false
	arena.net_config = {"mode": "solo", "save_dir": dir, "net_test": true, "guide": false}
	if flag != null:
		arena.net_config["p04_g09"] = flag
	var hero := arena.get_node("Hero") as Hero
	hero.use_device_input = false
	t.add_child(arena)
	return arena


func _close(arena: TestArena) -> void:
	var lease := arena.save_session_lease
	await t._cleanup(arena)
	if lease != null:
		lease.release()


func _playing(arena: TestArena) -> bool:
	var actor := arena.local_hero()
	return arena.encounter == TRAINING and arena.profile != null and actor != null and not actor.is_dead()


func _stages_absent(path: String) -> bool:
	for suffix: String in [Migration.STAGE_SUFFIX, Migration.STAGE_SUFFIX + ".tmp", Migration.STAGE_SUFFIX + ".bak",
			Migration.BACKUP_SUFFIX + ".tmp"]:
		if FileAccess.file_exists(path + suffix) or DirAccess.dir_exists_absolute(path + suffix):
			return false
	return true


func _marker(ranks: Array) -> Dictionary:
	var weapons := {}
	for i: int in range(NAMES.size()):
		weapons[NAMES[i]] = {"rank": ranks[i], "historical_essence": LEGACY_COST[ranks[i]]}
	return {"version": 1, "weapons": weapons}


func _positive(fixture_name: String, raw: Dictionary) -> void:
	var dir := root_dir.path_join(fixture_name)
	if not _populate(dir, raw):
		t.check(false, "G09 jeu %s : préparation du profil et du monde" % fixture_name)
		return
	var path := PlayerProfile.path_for(dir)
	var original := SaveStore.read(path, PlayerProfile.KIND)
	var expected := _marker(CASES[fixture_name])
	var sha := FileAccess.get_sha256(path)
	var old_backup := FileAccess.get_sha256(path + ".bak")
	var original_projection := PlayerProfile.from_dict(original).to_dict()
	var calls := SaveStore.test_all_write_calls
	var arena := _start(dir, true)
	if arena == null:
		return
	await t._frames(2)
	var migrated := SaveStore.read(path, PlayerProfile.KIND)
	var projection := arena.profile.to_dict() if arena.profile != null else {}
	var marker: Variant = migrated.get(Migration.FIELD)
	var read_marker: Variant = projection.get(Migration.FIELD)
	migrated.erase(Migration.FIELD)
	projection.erase(Migration.FIELD)
	t.check(_playing(arena) and arena.g09_profile_result == Migration.Result.MIGRATED
		and marker == expected and read_marker == expected and migrated == original
		and projection == original_projection and SaveStore.test_all_write_calls == calls + 1,
		"G09 jeu %s : vraie migration, extension relue et gameplay identique, une seule écriture préparatoire" % fixture_name)
	t.check(FileAccess.get_sha256(path + ".bak") == old_backup and FileAccess.get_sha256(path + Migration.BACKUP_SUFFIX) == sha
		and _stages_absent(path), "G09 jeu %s : original exact, .bak native intacte et aucun temporaire" % fixture_name)
	if fixture_name == "duo":
		t.check(arena.profile.faucheuse_unlocked() and arena.profile.coop_receipts == raw["coop_receipts"]
			and projection.get("coop_receipts") == raw["coop_receipts"],
			"G09 jeu duo : ancien reçu doublement relu, aucune mutation ni perte de déblocage")
	var after := FileAccess.get_sha256(path)
	await _close(arena)
	calls = SaveStore.test_all_write_calls
	var again := _start(dir, true)
	if again == null:
		return
	await t._frames(2)
	t.check(_playing(again) and again.g09_profile_result == Migration.Result.ALREADY
		and again.profile.to_dict().get(Migration.FIELD) == expected
		and FileAccess.get_sha256(path) == after and FileAccess.get_sha256(path + ".bak") == old_backup
		and FileAccess.get_sha256(path + Migration.BACKUP_SUFFIX) == sha
		and SaveStore.test_all_write_calls == calls and _stages_absent(path),
		"G09 jeu %s : deuxième ouverture (nouveau bail) sans aucune écriture" % fixture_name)
	if fixture_name == "avance":
		t.check(again._save_profile() and SaveStore.read(path, PlayerProfile.KIND).get(Migration.FIELD) == expected
			and FileAccess.get_sha256(path + Migration.BACKUP_SUFFIX) == sha,
			"G09 jeu avancé : une sauvegarde ordinaire préserve l’extension et la copie historique")
	await _close(again)


func _purchase_reload_reward(raw: Dictionary) -> void:
	var dir := root_dir.path_join("purchase_reload_reward")
	var payload := raw.duplicate(true)
	payload["progress"]["essence"] = 500
	if not _populate(dir, payload):
		t.check(false, "G09 achat : préparation")
		return
	var path := PlayerProfile.path_for(dir)
	var original_sha := FileAccess.get_sha256(path)
	var arena := _start(dir, true)
	if arena == null:
		return
	var hero := &"sabreur"
	var upgraded := ProgressBook.upgrade_weapon(arena.profile.progress, hero)
	t.check(arena.g09_profile_result == Migration.Result.MIGRATED and upgraded, "G09 achat : migration puis amélioration")
	arena.progress_changed()
	var bought := SaveStore.read(path, PlayerProfile.KIND)
	t.check(bought.get("progress", {}).get("heroes", {}).get(hero, {}).get("weapon") == 3,
		"G09 achat : le rang courant est écrit")
	await _close(arena)

	var again := _start(dir, true)
	if again == null:
		return
	await t._frames(2)
	var mark := _marker(CASES["avance"])
	t.check(again.g09_profile_result == Migration.Result.ALREADY and again._save_profile()
		and SaveStore.read(path, PlayerProfile.KIND).get(Migration.FIELD) == mark,
		"G09 achat : nouveau bail, sauvegarde autorisée et rang historique préservé")
	var before := int(ProgressBook.hero(again.profile.progress, hero)["xp"])
	var reward := {"cb32-achat": {"hero": "sabreur", "xp": 27}}
	var confirmed := again.commit_coop_profile_rewards(reward)
	var paid := SaveStore.read(path, PlayerProfile.KIND)
	var persisted := PlayerProfile.from_dict(paid)
	var paid_sha := FileAccess.get_sha256(path)
	t.check(confirmed == ["cb32-achat"] and persisted.coop_receipts.has("cb32-achat")
		and ProgressBook.hero(persisted.progress, hero)["xp"] == before + 27
		and paid.get(Migration.FIELD) == mark
		and FileAccess.get_sha256(path + Migration.BACKUP_SUFFIX) == original_sha,
		"G09 achat : réception du gain, reçu et XP relus sur disque")
	t.check(again.commit_coop_profile_rewards(reward) == confirmed and FileAccess.get_sha256(path) == paid_sha,
		"G09 achat : le gain répété est confirmé sans réécriture")
	await _close(again)


func _without_migration(label: String, kind: String, raw: Dictionary, flag: Variant, lease_required: bool,
		lease_dir: String = "") -> void:
	var dir := root_dir.path_join(kind)
	if not _populate(dir, raw):
		t.check(false, "G09 jeu %s : préparation" % label)
		return
	var path := PlayerProfile.path_for(dir)
	var start_sha := FileAccess.get_sha256(path)
	var backup_sha := FileAccess.get_sha256(path + ".bak")
	var calls := SaveStore.test_all_write_calls
	var arena := _start(dir, flag, lease_required, lease_dir)
	if arena == null:
		return
	await t._frames(2)
	var expected := Migration.Result.LOCK_REQUIRED if flag == true else Migration.Result.OFF
	var locked: bool = flag != true or (arena.profile.archive_blocked and _notice_visible(arena)
		and not arena._save_profile())
	t.check(_playing(arena) and arena.g09_profile_result == expected and locked
		and not arena.profile.to_dict().has(Migration.FIELD) and not FileAccess.file_exists(path + Migration.BACKUP_SUFFIX)
		and FileAccess.get_sha256(path) == start_sha and FileAccess.get_sha256(path + ".bak") == backup_sha
		and SaveStore.test_all_write_calls == calls and _stages_absent(path),
		"G09 jeu %s : zéro écriture et aucun inventaire créé" % label)
	await _close(arena)


func _protected_bad_data(raw: Dictionary) -> void:
	for kind: String in ["blocked", "unreadable", "future_profile", "future_marker", "bad_marker_rank", "bad_marker_cost", "wrong_kind"]:
		var dir := root_dir.path_join(kind)
		if not _populate(dir, raw):
			t.check(false, "G09 jeu %s : préparation" % kind)
			continue
		var path := PlayerProfile.path_for(dir)
		var payload := SaveStore.read(path, PlayerProfile.KIND)
		var expected := Migration.Result.UNSUPPORTED
		var ready := true
		match kind:
			"blocked":
				expected = Migration.Result.BACKUP_FAILED
				ready = DirAccess.make_dir_absolute(path + Migration.BACKUP_SUFFIX) == OK
			"unreadable":
				expected = Migration.Result.UNREADABLE
				var file := FileAccess.open(path, FileAccess.WRITE)
				ready = file != null
				if ready:
					file.store_string("profil abîmé de recette")
					file.close()
			"future_profile":
				payload["version"] = 999
				ready = SaveStore.write(path, PlayerProfile.KIND, payload, false, false)
			"future_marker":
				payload[Migration.FIELD] = {"version": 999}
				ready = SaveStore.write(path, PlayerProfile.KIND, payload, false, false)
			"bad_marker_rank", "bad_marker_cost":
				var invalid := _marker(CASES["avance"])
				if kind == "bad_marker_rank":
					invalid["weapons"]["sabreur"]["rank"] = 4
				else:
					invalid["weapons"]["sabreur"]["historical_essence"] = 20
				payload[Migration.FIELD] = invalid
				ready = SaveStore.write(path, PlayerProfile.KIND, payload, false, false)
			"wrong_kind":
				expected = Migration.Result.UNREADABLE
				ready = SaveStore.write(path, "monde", {"world": {}}, false, false)
		if not ready:
			t.check(false, "G09 jeu %s : fixture d’erreur préparée" % kind)
			continue
		var old := FileAccess.get_sha256(path)
		var rescue := FileAccess.get_sha256(path + ".bak")
		var calls := SaveStore.test_all_write_calls
		var arena := _start(dir, true)
		if arena == null:
			continue
		await t._frames(2)
		var readable_rescue := true
		if kind in ["unreadable", "wrong_kind"]:
			var sabre := ProgressBook.hero(arena.profile.progress, &"sabreur")
			readable_rescue = int(sabre.get("xp", 0)) == 1900
		# Échec avant toute écriture du candidat : la copie exacte était un prérequis, pas une réparation après coup.
		var write_refused := arena.profile.archive_blocked and not arena._save_profile()
		t.check(_playing(arena) and arena.g09_profile_result == expected and readable_rescue and write_refused
			and _notice_visible(arena) and FileAccess.get_sha256(path) == old and FileAccess.get_sha256(path + ".bak") == rescue
			and not FileAccess.file_exists(path + Migration.BACKUP_SUFFIX) and _stages_absent(path)
			and SaveStore.test_all_write_calls == calls,
			"G09 jeu %s : diagnostiquer et continuer sans écraser le principal ou le secours" % kind)
		await _close(arena)


func _missing_profile() -> void:
	var dir := root_dir.path_join("absent")
	var world := WorldState.new()
	world.world_seed = 78
	if not SaveStore.write(SaveStore.world_path(dir), "monde", {"world": world.to_dict()}):
		t.check(false, "G09 jeu absent : monde de recette préparé")
		return
	var path := PlayerProfile.path_for(dir)
	var arena := _start(dir, true)
	if arena == null:
		return
	await t._frames(2)
	t.check(_playing(arena) and arena.g09_profile_result == Migration.Result.ABSENT
		and not arena.profile.archive_blocked and FileAccess.file_exists(path)
		and not SaveStore.read(path, PlayerProfile.KIND).has(Migration.FIELD)
		and not FileAccess.file_exists(path + Migration.BACKUP_SUFFIX) and _stages_absent(path),
		"G09 jeu absent : création native normale, pas de faux original ni de pseudo-migration")
	await _close(arena)


func _notice_visible(arena: TestArena) -> bool:
	var notice: Variant = arena.get("g09_profile_notice")
	return not arena.hud.profile_notice.strip_edges().is_empty() or (notice is String and not notice.strip_edges().is_empty())


func _rm_tree(dir: String) -> void:
	for child: String in DirAccess.get_directories_at(dir):
		_rm_tree(dir.path_join(child))
	for item: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(item))
	DirAccess.remove_absolute(dir)
