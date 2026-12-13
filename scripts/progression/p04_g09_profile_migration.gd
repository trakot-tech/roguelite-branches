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


## Lecture seule, également utilisable avant la confirmation du backup IndexedDB.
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
	var expected := _capture(original)
	if expected.is_empty():
		return {"result": Result.UNSUPPORTED}
	if original.has(FIELD):
		var mark: Variant = original[FIELD]
		if not mark is Dictionary or not mark.get("version") is int or mark["version"] != VERSION:
			return {"result": Result.UNSUPPORTED}
		var ranks: Variant = mark.get("weapons")
		if not ranks is Dictionary or ranks.size() != HEROES.size():
			return {"result": Result.UNSUPPORTED}
		for name: String in HEROES:
			var entry: Variant = ranks.get(name)
			if not entry is Dictionary or not entry.get("rank") is int or not entry.get("historical_essence") is int:
				return {"result": Result.UNSUPPORTED}
		return {"result": Result.ALREADY if mark == expected else Result.UNSUPPORTED}
	return {"result": Result.READY, "original": original, "extension": expected, "fingerprint": fingerprint}


static func original_bytes(path: String, fingerprint: String) -> PackedByteArray:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return PackedByteArray()
	var length := file.get_length()
	if length <= 0 or length > LocalData.PROFILE_SAVE_LIMIT:
		return PackedByteArray()
	var bytes := file.get_buffer(length)
	var hash_context := HashingContext.new()
	hash_context.start(HashingContext.HASH_SHA256)
	hash_context.update(bytes)
	return bytes if bytes.size() == length and hash_context.finish().hex_encode() == fingerprint else PackedByteArray()


## OFF ne lit aucun fichier. Le jeu natif a déjà le bail du dossier ; en Web
## l'appelant prouve en outre la copie dans IndexedDB sous le verrou navigateur.
static func migrate_file(path: String, enabled: bool = false, required_fingerprint: String = "",
		web_lock: Callable = Callable()) -> Result:
	var plan := plan_file(path, enabled)
	var result: Result = plan["result"]
	if result != Result.READY:
		return Result.UNREADABLE if result == Result.ABSENT else result
	var fingerprint: String = plan["fingerprint"]
	if not required_fingerprint.is_empty() and fingerprint != required_fingerprint:
		return Result.WRITE_FAILED
	if OS.has_feature("web") and (required_fingerprint.is_empty() or not web_lock.is_valid() or not web_lock.call()):
		return Result.LOCK_REQUIRED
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
	# Ne pas lancer un sync Web avec le brouillon : une fois le principal installé,
	# le menu demande une seule persistance des fichiers définitifs.
	if not SaveStore.write(stage, PlayerProfile.KIND, migrated, false, false, Callable(), false):
		_remove_stage(stage)
		return Result.WRITE_FAILED
	if SaveStore.read(stage, PlayerProfile.KIND) != migrated or SaveStore.last_error != "":
		_remove_stage(stage)
		return Result.WRITE_FAILED
	if _bounded_fingerprint(path) != fingerprint or _bounded_fingerprint(backup) != fingerprint \
			or (web_lock.is_valid() and not web_lock.call()) or not _replace_primary(stage, path, fingerprint):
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
	var copied := DirAccess.copy_absolute(path, tmp) == OK
	if not copied or _bounded_fingerprint(tmp) != fingerprint or _occupied(backup) \
			or DirAccess.rename_absolute(tmp, backup) != OK:
		if FileAccess.file_exists(tmp):
			DirAccess.remove_absolute(tmp)
		return false
	return _bounded_fingerprint(backup) == fingerprint
