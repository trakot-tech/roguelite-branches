extends SceneTree
## Prépare/vérifie des profils jetables pour le témoin ENet. N'exécute pas la migration.
const FIXTURES = preload("res://tests/suite_p04_g09_runtime.gd")
const G09 = preload("res://scripts/progression/p04_g09_profile_migration.gd")


func _initialize() -> void:
	var cfg := {}
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--cb32-"):
			cfg[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	var dir: String = cfg.get("--cb32-dir", "")
	var name: String = cfg.get("--cb32-fixture", "")
	var action: String = cfg.get("--cb32-action", "")
	if not dir.is_absolute_path() or dir.begins_with("user://") or dir.begins_with("res://") \
			or not dir.get_file().begins_with("cb32-profile-") or name not in ["avance", "duo"]:
		quit(2)
		return
	var fixtures := FIXTURES.new()
	var raw := fixtures._fixture(name)
	if action == "seed":
		quit(0 if not raw.is_empty() and fixtures._populate(dir, raw) else 1)
	elif action == "verify":
		var path := PlayerProfile.path_for(dir)
		var data := SaveStore.read(path, PlayerProfile.KIND)
		var profile := PlayerProfile.from_dict(data)
		var g09: Variant = data.get(G09.FIELD)
		var ok: bool = g09 == fixtures._marker(FIXTURES.CASES[name]) and not data.is_empty()
		if name == "duo":
			ok = ok and profile.faucheuse_unlocked() and profile.coop_receipts == raw["coop_receipts"]
		print("CB32 %s %s" % ["OK" if ok else "ECHEC", name])
		quit(0 if ok else 1)
	else:
		quit(2)
