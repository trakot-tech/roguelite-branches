extends SceneTree
## Pilote autonome. Lanceur : python tools/run_cb30_tokens.py
const MENU := preload("res://scenes/ui/main_menu.tscn")
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _arg(name: String, default: String = "") -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(name + "="):
			return a.substr(name.length() + 1)
	return default

func _check(ok: bool, label: String) -> void:
	print("CB30TOKEN ", "OK " if ok else "KO ", label)
	if not ok:
		failed += 1

func _run() -> void:
	var isolated := OS.get_environment("CB30_FIXTURE_DATA")
	if isolated.is_empty() or not ProjectSettings.globalize_path("user://").begins_with(isolated + "/"):
		printerr("CB30TOKEN KO dossier de recette Linux isolé obligatoire")
		quit(1)
		return
	var kind := _arg("--cb30-case")
	var port := int(_arg("--cb30-port", "29472"))
	if kind == "durable":
		for path: String in [MainMenu.TOKEN_PATH, "user://temoin-experimental/jeton.txt"]:
			var token := MainMenu.resolve_guest_token(path, false)
			_check(NetSync.is_valid_token(token) and FileAccess.file_exists(path)
				and FileAccess.get_file_as_string(path) == token, "création/relecture durable : " + path.get_file())
			print("CB30HASH ", path.get_file(), " ", token.sha256_text())
		var test_token := MainMenu.resolve_guest_token("", true)
		_check(MainMenu.resolve_guest_token("", false).is_empty() and test_token.begins_with("essai-v4-")
			and NetSync.is_valid_token(test_token), "sans disque réservé à la recette explicite")
		quit(failed)
		return

	var menu := MENU.instantiate() as MainMenu
	root.add_child(menu)
	var opts := {"hero": &"mage", "guide": false, "no_journal": true, "port": port}
	if kind in ["normal-refusal", "experimental-refusal"]:
		var experimental := kind == "experimental-refusal"
		var dir := "user://save" if not experimental else "user://cb30-essai-avec-dossier"
		var path := MainMenu.TOKEN_PATH if not experimental else dir.path_join("jeton.txt")
		var blocked := DirAccess.make_dir_recursive_absolute(path)
		_check(blocked == OK or DirAccess.dir_exists_absolute(path), "fixture : chemin du jeton occupé par un dossier")
		opts.merge({"mode": "client", "address": "127.0.0.1"})
		if experimental:
			opts.merge({"save_dir": dir, "coop_biomes_trial": true})
		menu._launch(opts)
		await process_frame
		_check(root.get_node_or_null("TestArena") == null and menu._status.text == MainMenu.TOKEN_WRITE_REFUSAL,
			"refus visible avant la création de l'arène et du socket")
		_check(DirAccess.dir_exists_absolute(path) and not FileAccess.file_exists(PlayerProfile.path_for(dir))
			and not FileAccess.file_exists(dir.path_join("profil_coop_v4.sav"))
			and not FileAccess.file_exists(SaveStore.world_path(dir)), "aucun jeton, aucun profil ni monde créé")
		var lease := SaveSessionLease.new()
		_check(lease.acquire([dir]), "le bail profil est relâché après refus")
		lease.release()
		quit(failed)
		return
	if kind == "pilot-host":
		# Vraie arène et vrai hôte G04, sans combat ni progression.
		opts.merge({"mode": "host", "bind": "127.0.0.1", P04Troncon.FLAG: true})
		menu._launch(opts)
		var game := root.get_node_or_null("TestArena") as TestArena
		_check(game != null and game.net.is_host(), "hôte pilote en écoute")
		if game == null:
			quit(1)
			return
		var seen := [0, 0]
		game.multiplayer.peer_connected.connect(func(_peer: int) -> void: seen[0] += 1)
		game.multiplayer.peer_disconnected.connect(func(_peer: int) -> void: seen[1] += 1)
		print("CB30PILOT_READY")
		var until := Time.get_ticks_msec() + 8000
		while seen[1] == 0 and Time.get_ticks_msec() < until:
			await process_frame
		_check(seen == [1, 1] and not game.net.guest_connected() and game.net._pending_peers.is_empty(),
			"une négociation anonyme fermée, aucune admission ni pair résiduel")
		quit(failed)
		return
	if kind == "pilot-client":
		var dir := P04Troncon.duo_dir("client")
		var path := dir.path_join("jeton.txt")
		_check(DirAccess.make_dir_recursive_absolute(path) == OK, "fixture : écriture du jeton pilote refusée")
		opts.merge({"mode": "client", "address": "127.0.0.1", P04Troncon.FLAG: true, "stay_on_disconnect": true})
		menu._launch(opts)
		var game := root.get_node_or_null("TestArena") as TestArena
		_check(game != null and game.net.is_client(), "client pilote au stade transport")
		if game == null:
			quit(1)
			return
		var until := Time.get_ticks_msec() + 5000
		while game.net.is_client() and Time.get_ticks_msec() < until:
			await process_frame
		_check(not game.net.is_client() and game.net._peer == null and game.hud.banner == MainMenu.TOKEN_WRITE_REFUSAL,
			"offre pilote reçue : fermeture du transport avec diagnostic visible")
		_check(game.net._join_token.is_empty() and not FileAccess.file_exists(dir.path_join("profil_coop_v4.sav"))
			and not FileAccess.file_exists(MainMenu.TOKEN_PATH), "aucune identité choisie ou autre profil ouvert")
		quit(failed)
		return
	quit(1)
