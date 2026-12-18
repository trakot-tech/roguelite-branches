extends SceneTree
## Recette native autonome : godot --headless --path . --script res://tests/cb17_receipts_check.gd
## Utiliser un XDG_DATA_HOME de recette. Aucun fichier de joueur n'est lu.
var failed: int = 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	print("CB17-P4 %s %s" % ["OK" if ok else "KO", label])
	if not ok:
		failed += 1


func receipt(i: int) -> String:
	# Même forme et même dérivation que les événements historiques CB16 ; monde jetable.
	return "legacy:" + JSON.stringify(["2384546134", 1 + floori(i / 64.0), "monde-de-recette", "a1", "kill:grunt:%d" % (i % 64)]).sha256_text()


func old_write(path: String, data: Dictionary) -> bool:
	# Historique exact de l'enveloppe (SaveStore.FORMAT et var_to_str), sans la
	# relecture post-écriture A1 qui était absente de l'ancien lecteur.
	var body := var_to_str(data)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(var_to_str({"format": 1, "kind": PlayerProfile.KIND, "body": body, "check": body.hash()}))
	f.close()
	return true


func run() -> void:
	var dir := "user://cb17-p4-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	DirAccess.make_dir_recursive_absolute(dir)
	var path := PlayerProfile.path_for(dir)
	var profile := PlayerProfile.new()
	ProgressBook.add_rewards(profile.progress, &"mage", 37, 13, 4)
	var sample := profile.to_dict()
	sample["p04_g09"] = {"version": 7, "future": {"kept": true}}
	var receipts: Dictionary = {}
	var first_id := receipt(0)
	var new_id := receipt(190_000)
	var reward := {"hero": &"mage", "xp": 10, "legacy_gold": 3, "essence": 2, "stats": {&"kills": 1}}
	for i: int in range(75_010):
		receipts[receipt(i)] = true
	sample["coop_receipts"] = receipts
	check(old_write(path, sample), "ancien format réellement écrit (75 010 reçus)")
	if "--baseline" in OS.get_cmdline_user_args():
		var old := SaveStore.read(path, PlayerProfile.KIND)
		check(old.is_empty() and SaveStore.last_error.contains("structure hors limites"), "contre-épreuve base CB12 exacte")
		quit(failed)
		return
	var before_load := Time.get_ticks_msec()
	var loaded := PlayerProfile.load_or_migrate(path, {})
	print("CB17-P4 lecture %d ms" % (Time.get_ticks_msec() - before_load))
	check(loaded.origin == "relu" and loaded.coop_receipts == receipts and not loaded.archive_blocked, "historique exact relu au-delà de l'ancien budget")
	var before := FileAccess.get_sha256(path)
	var p_before := loaded.progress.duplicate(true)
	check(loaded.commit_coop_rewards(path, {first_id: reward}) == [first_id]
		and FileAccess.get_sha256(path) == before and loaded.progress == p_before, "rejeu connu confirmé sans écriture ni double crédit")
	check(loaded.commit_coop_rewards(path, {new_id: reward}) == [new_id]
		and loaded.progress["gold"] == 16 and loaded.progress["essence"] == 6 and loaded.coop_receipts.size() == 75_011,
		"nouveau gain normal réellement écrit (or/essence/reçu atomiques)")
	var live := PlayerProfile.load_or_migrate(path, {})
	check(live.coop_receipts.has(new_id) and live.progress == loaded.progress
		and live.to_dict().get("p04_g09") == sample["p04_g09"], "relecture durable et G09 opaque inchangé")
	for i: int in range(75_010, 102_000):
		receipts[receipt(i)] = true
	check(old_write(path, sample), "ancien format réellement écrit (102 000 reçus)")
	var f := FileAccess.open(path, FileAccess.READ)
	var size := f.get_length()
	f.close()
	print("CB17-P4 octets ancien format %d" % size)
	loaded = PlayerProfile.load_or_migrate(path, {})
	check(size > 8 * 1024 * 1024 and loaded.coop_receipts == receipts, "valide au-delà de l'ancien plafond en octets")
	before = FileAccess.get_sha256(path)
	check(loaded.commit_coop_rewards(path, {new_id: reward}).is_empty()
		and loaded.last_coop_reward_cap, "saturation : nouveau gain laissé à l'hôte sans faux ACK")
	check(loaded.commit_coop_rewards(path, {new_id: reward, first_id: reward}) == [first_id]
		and loaded.last_coop_reward_cap and loaded.coop_receipts == receipts and FileAccess.get_sha256(path) == before,
		"saturation : ancien lot toujours confirmable, octets intacts")
	check(loaded.commit_coop_rewards(path, {first_id: reward}) == [first_id] and not loaded.last_coop_reward_cap,
		"diagnostic borné à l'appel, un rejeu seul ne le réactive pas")
	for i: int in range(102_000, 128_001):
		receipts[receipt(i)] = true
	check(old_write(path, sample) and old_write(path + ".bak", profile.to_dict()), "historique hors budget, ancien secours distinct")
	before = FileAccess.get_sha256(path)
	loaded = PlayerProfile.load_or_migrate(path, {})
	check(loaded.archive_blocked and loaded.read_problem.contains("profil hors budget")
		and loaded.commit_coop_rewards(path, {first_id: reward}).is_empty() and not loaded.save(path)
		and FileAccess.get_sha256(path) == before, "hors budget : pas de recul vers le secours, nouvel ACK ou écrasement")
	quit(failed)
