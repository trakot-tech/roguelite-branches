class_name P04G09ProfileMigration
extends RefCounted
## G09, première tranche : inventaire versionné du rang d'arme acquis et des dépenses historiques.
## Outil explicite sur une copie hors jeu ; aucun chemin de gameplay ne le charge, même sur PC.

enum Result { OFF, MIGRATED, ALREADY, UNREADABLE, UNSUPPORTED, BACKUP_FAILED, WRITE_FAILED }
const FIELD := "p04_g09"
const VERSION := 1
const HEROES: Array[String] = ["sabreur", "mage", "faucheuse"]
# Barème historique figé pour cette migration ; ce n'est ni un débit, ni un remboursement.
const LEGACY_ESSENCE: Array[int] = [0, 20, 70, 170]
const BACKUP_SUFFIX := ".avant-g09"
const STAGE_SUFFIX := ".g09-stage"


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


## OFF retourne avant toute lecture. ON refuse un principal illisible, même avec un secours lisible.
## Une copie de secours native préexistante reste intacte ; le retour G09 utilise .avant-g09.
static func migrate_file(path: String, enabled: bool = false) -> Result:
	if not enabled:
		return Result.OFF
	if not FileAccess.file_exists(path):
		return Result.UNREADABLE
	var fingerprint := FileAccess.get_sha256(path)
	if fingerprint.is_empty():
		return Result.UNREADABLE
	var original := SaveStore.read(path, PlayerProfile.KIND)
	if original.is_empty() or SaveStore.last_error != "":
		return Result.UNREADABLE
	if FileAccess.get_sha256(path) != fingerprint:
		return Result.WRITE_FAILED
	var expected := _capture(original)
	if expected.is_empty():
		return Result.UNSUPPORTED
	if original.has(FIELD):
		var mark: Variant = original[FIELD]
		if not mark is Dictionary or not mark.get("version") is int or mark["version"] != VERSION:
			return Result.UNSUPPORTED
		var ranks: Variant = mark.get("weapons")
		if not ranks is Dictionary or ranks.size() != HEROES.size():
			return Result.UNSUPPORTED
		for name: String in HEROES:
			var entry: Variant = ranks.get(name)
			if not entry is Dictionary or not entry.get("rank") is int or not entry.get("historical_essence") is int:
				return Result.UNSUPPORTED
		return Result.ALREADY if mark == expected else Result.UNSUPPORTED

	var stage := path + STAGE_SUFFIX
	if _occupied(stage) or _occupied(stage + ".tmp") or _occupied(stage + ".bak"):
		return Result.WRITE_FAILED
	# Ne pas passer par PlayerProfile.to_dict : l'ancien sérialiseur ignore les champs inconnus.
	var migrated := original.duplicate(true)
	migrated[FIELD] = expected
	if not SaveStore.write(stage, PlayerProfile.KIND, migrated, false, false):
		_remove_stage(stage)
		return Result.WRITE_FAILED
	if SaveStore.read(stage, PlayerProfile.KIND) != migrated or SaveStore.last_error != "":
		_remove_stage(stage)
		return Result.WRITE_FAILED

	var backup := path + BACKUP_SUFFIX
	if not _keep_original(path, backup, fingerprint):
		_remove_stage(stage)
		return Result.BACKUP_FAILED
	# Dernier garde si la copie a changé entre la lecture et le remplacement ; lancer hors jeu.
	if FileAccess.get_sha256(path) != fingerprint or DirAccess.rename_absolute(stage, path) != OK:
		_remove_stage(stage)
		return Result.WRITE_FAILED
	return Result.MIGRATED


static func _occupied(path: String) -> bool:
	return FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path)


static func _remove_stage(stage: String) -> void:
	if FileAccess.file_exists(stage):
		DirAccess.remove_absolute(stage)


static func _keep_original(path: String, backup: String, fingerprint: String) -> bool:
	if FileAccess.file_exists(backup):
		return FileAccess.get_sha256(backup) == fingerprint
	var tmp := backup + ".tmp"
	if _occupied(backup) or _occupied(tmp):
		return false
	var copied := DirAccess.copy_absolute(path, tmp) == OK
	if not copied or FileAccess.get_sha256(tmp) != fingerprint or _occupied(backup) \
			or DirAccess.rename_absolute(tmp, backup) != OK:
		if FileAccess.file_exists(tmp):
			DirAccess.remove_absolute(tmp)
		return false
	return true
