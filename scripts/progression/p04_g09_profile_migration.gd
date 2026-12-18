class_name P04G09ProfileMigration
extends RefCounted
## G09, première tranche : inventaire versionné du rang d'arme acquis et des dépenses historiques.
## Même transaction pour l'outil sur une copie et pour la candidate P04 au chargement.

enum Result { OFF, MIGRATED, ALREADY, UNREADABLE, UNSUPPORTED, BACKUP_FAILED, WRITE_FAILED, ABSENT, READY, LOCK_REQUIRED }
const FIELD := "p04_g09"
const VERSION := 1
const HEROES: Array[String] = ["sabreur", "mage", "faucheuse"]
# Barème historique figé pour cette migration ; ce n'est ni un débit, ni un remboursement.
const LEGACY_ESSENCE: Array[int] = [0, 20, 70, 170]
const BACKUP_SUFFIX := ".avant-g09"
const STAGE_SUFFIX := ".g09-stage"
const ROLLBACK_SUFFIX := ".g09-original"
const LocalData = preload("res://scripts/core/local_data_reader.gd")

enum TestWriteFailure { NONE, COPY, STAGE }
# Injection de refus d'écriture pour la recette native, sans saturer le disque de la CI.
static var test_write_failure := TestWriteFailure.NONE


static func _capture(payload: Dictionary) -> Dictionary:
	var profile_version: Variant = payload.get("version")
	if not profile_version is int or profile_version not in [1, 2]:
		return {}
	var progress: Variant = payload.get("progress", {})
	if not progress is Dictionary or not progress.get("heroes", {}) is Dictionary:
		return {}
	var heroes: Dictionary = progress.get("heroes", {})
	var ranks := {}
	for name: String in HEROES:
		var info: Variant = heroes.get(StringName(name), heroes.get(name, {}))
		if not info is Dictionary:
			return {}
		var rank: Variant = info.get("weapon", 0)
		if not rank is int or rank < 0 or rank >= LEGACY_ESSENCE.size():
			# Un stade non reconnu n'est ni borné ni réinterprété par la migration.
			return {}
		ranks[name] = {"rank": rank, "historical_essence": LEGACY_ESSENCE[rank]}
	return {"version": VERSION, "weapons": ranks}


## Lecture seule, utilisable sur une copie de recette.
## Ne jamais accepter les données de secours comme original de la migration.
static func plan_file(path: String, enabled: bool = false) -> Dictionary:
	if not enabled:
		return {"result": Result.OFF}
	if _is_link(path):
		return {"result": Result.UNSUPPORTED}
	if not FileAccess.file_exists(path):
		var anything := _occupied(path) or _occupied(path + ".bak") or _occupied(path + ROLLBACK_SUFFIX)
		return {"result": Result.UNREADABLE if anything else Result.ABSENT}
	var fingerprint := _bounded_fingerprint(path)
	if fingerprint.is_empty():
		return {"result": Result.UNREADABLE}
	var original := SaveStore.read(path, PlayerProfile.KIND)
	if original.is_empty() or SaveStore.last_error != "":
		return {"result": Result.UNREADABLE}
	if _bounded_fingerprint(path) != fingerprint:
		return {"result": Result.WRITE_FAILED}
	if original.get("version") is int and original["version"] in [1, 2] and original.has(FIELD):
		return {"result": Result.ALREADY if _valid_marker(original[FIELD]) else Result.UNSUPPORTED}
	var expected := _capture(original)
	if expected.is_empty():
		return {"result": Result.UNSUPPORTED}
	return {"result": Result.READY, "original": original, "extension": expected, "fingerprint": fingerprint}


static func _valid_marker(mark: Variant) -> bool:
	if not mark is Dictionary or mark.size() != 2 or not mark.get("version") is int or mark["version"] != VERSION:
		return false
	var weapons: Variant = mark.get("weapons")
	if not weapons is Dictionary or weapons.size() != HEROES.size():
		return false
	for name: String in HEROES:
		var entry: Variant = weapons.get(name)
		if not entry is Dictionary or entry.size() != 2:
			return false
		var rank: Variant = entry.get("rank")
		var cost: Variant = entry.get("historical_essence")
		if not rank is int or rank < 0 or rank >= LEGACY_ESSENCE.size() \
				or not cost is int or cost != LEGACY_ESSENCE[rank]:
			return false
	return true


## Point d'entrée commun du jeu et du menu. Tout nettoyage ou renommage exige CB-29.
static func prepare_native(path: String, enabled: bool, lease: SaveSessionLease) -> Result:
	if not enabled or path.is_empty() or OS.has_feature("web"):
		return Result.OFF
	if lease == null or not lease.owns_directory(path.get_base_dir()):
		return Result.LOCK_REQUIRED
	var rollback := path + ROLLBACK_SUFFIX
	var backup := path + BACKUP_SUFFIX
	var scratch: Array[String] = [backup + ".tmp", path + STAGE_SUFFIX, path + STAGE_SUFFIX + ".tmp",
		path + STAGE_SUFFIX + ".bak", rollback]
	if _is_link(path):
		return Result.UNSUPPORTED
	if _occupied(rollback) or _is_link(rollback):
		# La copie permanente a été vérifiée avant le premier renommage Windows.
		if _is_link(rollback) or _is_link(backup):
			return Result.UNREADABLE
		var digest := _bounded_fingerprint(rollback)
		if digest.is_empty() or _bounded_fingerprint(backup) != digest \
				or SaveStore.read(rollback, PlayerProfile.KIND).is_empty() or SaveStore.last_error != "":
			return Result.UNREADABLE
		if not _occupied(path):
			if DirAccess.rename_absolute(rollback, path) != OK or _bounded_fingerprint(path) != digest:
				return Result.WRITE_FAILED
	var plan := plan_file(path, true)
	var result: Result = plan["result"]
	if result == Result.ABSENT:
		# Sans principal, les traces seules ne justifient pas de recréer un profil.
		for candidate: String in scratch + [backup]:
			if _occupied(candidate) or _is_link(candidate):
				return Result.UNREADABLE
	if result != Result.READY and result != Result.ALREADY:
		return result
	for candidate: String in scratch:
		if _is_link(candidate) or DirAccess.dir_exists_absolute(candidate):
			return Result.WRITE_FAILED
	for candidate: String in scratch:
		if FileAccess.file_exists(candidate) and DirAccess.remove_absolute(candidate) != OK:
			return Result.WRITE_FAILED
	return _install(path, plan) if result == Result.READY else result


## Outil de recette sur copie isolée. Le jeu natif passe par prepare_native().
static func migrate_file(path: String, enabled: bool = false) -> Result:
	if enabled and OS.has_feature("web"):
		return Result.OFF
	var plan := plan_file(path, enabled)
	var result: Result = plan["result"]
	if result != Result.READY:
		return Result.UNREADABLE if result == Result.ABSENT else result
	return _install(path, plan)


static func _install(path: String, plan: Dictionary) -> Result:
	var fingerprint: String = plan["fingerprint"]
	var stage := path + STAGE_SUFFIX
	if _occupied(stage) or _occupied(stage + ".tmp") or _occupied(stage + ".bak") or _occupied(path + ROLLBACK_SUFFIX):
		return Result.WRITE_FAILED
	# Avant d'écrire le candidat : une copie brute, indépendante du .bak natif.
	var backup := path + BACKUP_SUFFIX
	if not _keep_original(path, backup, fingerprint):
		return Result.BACKUP_FAILED
	# Ne pas passer par PlayerProfile.to_dict : l'ancien sérialiseur ignore les champs inconnus.
	var migrated: Dictionary = plan["original"].duplicate(true)
	migrated[FIELD] = plan["extension"]
	# Écrire et relire le brouillon avant de remplacer le principal.
	if test_write_failure == TestWriteFailure.STAGE \
			or not SaveStore.write(stage, PlayerProfile.KIND, migrated, false, false, Callable(), false):
		_remove_stage(stage)
		return Result.WRITE_FAILED
	if SaveStore.read(stage, PlayerProfile.KIND) != migrated or SaveStore.last_error != "":
		_remove_stage(stage)
		return Result.WRITE_FAILED
	if _bounded_fingerprint(path) != fingerprint or _bounded_fingerprint(backup) != fingerprint \
			or not _replace_primary(stage, path, fingerprint):
		_remove_stage(stage)
		return Result.WRITE_FAILED
	return Result.MIGRATED


static func _replace_primary(stage: String, path: String, fingerprint: String) -> bool:
	if OS.get_name() != "Windows":
		return DirAccess.rename_absolute(stage, path) == OK
	# Godot peut supprimer une destination existante avant un renommage Windows.
	# Écarter d'abord l'original exact, puis remettre ce fichier si l'installation échoue.
	var rollback := path + ROLLBACK_SUFFIX
	if _occupied(rollback) or DirAccess.rename_absolute(path, rollback) != OK:
		return false
	if _bounded_fingerprint(rollback) == fingerprint and DirAccess.rename_absolute(stage, path) == OK:
		DirAccess.remove_absolute(rollback)
		return true
	if not _occupied(path):
		DirAccess.rename_absolute(rollback, path)
	# Si le disque refuse aussi la remise, .g09-original et .avant-g09 sont laissés en place.
	return false


static func _bounded_fingerprint(path: String) -> String:
	# La migration tourne au démarrage : ne pas hacher un fichier hors budget.
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return ""
	var length := file.get_length()
	file.close()
	return FileAccess.get_sha256(path) if length > 0 and length <= LocalData.PROFILE_SAVE_LIMIT else ""


static func _occupied(path: String) -> bool:
	return FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path)


static func _is_link(path: String) -> bool:
	var folder := DirAccess.open(path.get_base_dir())
	return folder != null and folder.is_link(path.get_file())


static func _remove_stage(stage: String) -> void:
	if FileAccess.file_exists(stage):
		DirAccess.remove_absolute(stage)


static func _keep_original(path: String, backup: String, fingerprint: String) -> bool:
	if _is_link(backup):
		return false
	if FileAccess.file_exists(backup):
		return _bounded_fingerprint(backup) == fingerprint
	var tmp := backup + ".tmp"
	if _occupied(backup) or _occupied(tmp):
		return false
	var copied := test_write_failure != TestWriteFailure.COPY and DirAccess.copy_absolute(path, tmp) == OK
	if not copied or _bounded_fingerprint(tmp) != fingerprint or _occupied(backup) \
			or DirAccess.rename_absolute(tmp, backup) != OK:
		if FileAccess.file_exists(tmp):
			DirAccess.remove_absolute(tmp)
		return false
	return _bounded_fingerprint(backup) == fingerprint
