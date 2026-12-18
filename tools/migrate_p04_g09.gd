extends SceneTree
## Outil de qualification sur une copie physique, jeu fermé ; jamais appelé par le menu.
## godot --headless --path . --script res://tools/migrate_p04_g09.gd -- \
##   --p04-g09 --profil-copie=/chemin/separe/profil.g09-copie.sav


const Migration = preload("res://scripts/progression/p04_g09_profile_migration.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.has("--p04-g09"):
		print("G09 OFF : aucun fichier ouvert ni modifié.")
		quit(0)
		return
	var copy := ""
	for arg: String in args:
		if arg.begins_with("--profil-copie="):
			copy = arg.trim_prefix("--profil-copie=").simplify_path()
	var live_root := OS.get_user_data_dir().replace("\\", "/").simplify_path().trim_suffix("/")
	var normalized := copy.replace("\\", "/")
	var comparable := normalized.to_lower() if OS.get_name() == "Windows" else normalized
	var live_comparable := live_root.to_lower() if OS.get_name() == "Windows" else live_root
	if not copy.is_absolute_path() or copy.begins_with("user://") or copy.begins_with("res://") \
			or normalized.get_file() != "profil.g09-copie.sav" or comparable.begins_with(live_comparable + "/"):
		printerr("G09 : fournir le chemin absolu d’une copie détachée nommée profil.g09-copie.sav, hors du dossier de données du jeu.")
		quit(2)
		return
	var folder := DirAccess.open(copy.get_base_dir())
	if folder != null and folder.is_link(copy.get_file()):
		printerr("G09 : copier le fichier lui-même, pas un lien.")
		quit(2)
		return
	var result := Migration.migrate_file(copy, true)
	print("G09 : ", Migration.Result.keys()[result])
	quit(0 if result in [Migration.Result.MIGRATED, Migration.Result.ALREADY] else 1)
