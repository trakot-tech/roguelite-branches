extends SceneTree
## Contrôle en nouveau processus, lecture seule du profil jetable du client précédent.

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or not FileAccess.file_exists(args[0]) or not FileAccess.file_exists(args[1]):
		printerr("NET ECHEC CB28 : profil ou relevé absent avant relecture")
		quit(1)
		return
	var before := FileAccess.get_sha256(args[0])
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	var persisted := SaveStore.read(args[0], PlayerProfile.KIND)
	if not raw is Dictionary or persisted.is_empty():
		printerr("NET ECHEC CB28 : profil ou relevé illisible")
		quit(1)
		return
	var profile := PlayerProfile.from_dict(persisted)
	var mage := ProgressBook.hero(profile.progress, &"mage")
	var stable: Dictionary = raw
	var receipts: Array = profile.coop_receipts.keys()
	var wanted: Array = stable.get("receipts", [])
	receipts.sort()
	wanted.sort()
	var ok := int(mage.get("xp", -1)) == int(stable.get("xp", -2)) \
		and int(profile.progress.get("gold", -1)) == int(stable.get("gold", -2)) \
		and int(profile.progress.get("essence", -1)) == int(stable.get("essence", -2)) \
		and int(mage["stats"].get(&"kills", -1)) == int(stable.get("kills", -2)) \
		and int(mage["stats"].get(&"elites", -1)) == int(stable.get("elites", -2)) \
		and not receipts.is_empty() and receipts == wanted and not before.is_empty() \
		and before == FileAccess.get_sha256(args[0])
	print("NET %s CB28 : XP/gains/reçus identiques dans un nouveau processus en lecture seule" % ("ok" if ok else "ECHEC"))
	quit(0 if ok else 1)
