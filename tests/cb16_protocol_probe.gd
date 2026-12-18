extends SceneTree
## Observateur de la vraie scène MainMenu -> TestArena. Aucun protocole surchargé,
## pas de substitution de RPC, pas de simulation de connexion.

const MENU := "res://scenes/ui/main_menu.tscn"
const UPDATE_TEXT := "Mettez le jeu à jour"
const MISMATCH := "Version incompatible"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var role := _arg("--cb16-role=")
	var expected := _arg("--cb16-expect=")
	var ready_path := _arg("--cb16-ready=")
	if not role in ["host", "guest"] or not expected in ["legacy", "notice", "accepted"]:
		_fail("paramètres de recette absents")
		return
	if change_scene_to_file(MENU) != OK:
		_fail("menu non chargé")
		return
	print("CB16 SOURCE role=%s proto=%d attendu=%s" % [role, NetSync.PROTOCOL, expected])
	var start := Time.get_ticks_msec()
	var host_marked := false
	var refusal_seen := false
	var last_text := ""
	while Time.get_ticks_msec() - start < 18000:
		await process_frame
		var scene := current_scene
		if scene is TestArena:
			var arena := scene as TestArena
			var net := arena.net
			if not is_instance_valid(net):
				continue
			if role == "host":
				if not host_marked and net.is_host():
					var file := FileAccess.open(ready_path, FileAccess.WRITE)
					if file == null:
						_fail("marqueur hôte non créé")
						return
					file.store_string("prêt")
					file.close()
					host_marked = true
				if expected == "accepted":
					if net.guest_connected() and net.snapshots_sent > 1:
						await create_timer(1.0).timeout
						_pass("hôte connecté, simulation active")
						return
				elif net.refusals > 0:
					if net.guest_connected() or not net._guest_token.is_empty() or arena.hero_for_slot(NetSync.GUEST_SLOT) != null:
						_fail("invité incompatible admis")
						return
					if expected == "legacy":
						await create_timer(0.7).timeout  # laisser ENet vider le refus fiable avant de fermer l'hôte
						_pass("hôte 11 refuse l'invité 12 sans place occupée")
						return
					last_text = arena.hud._banner.text
					if arena.hud._banner.visible and last_text.contains(UPDATE_TEXT):
						await create_timer(0.7).timeout  # même fenêtre pour le pair ancien
						_pass("message local visible hôte 12 : " + last_text)
						return
				continue
			if expected == "accepted":
				if net.local_slot == NetSync.GUEST_SLOT and net.snapshots_received > 1:
					_pass("invité connecté, états répliqués")
					return
			else:
				if net.snapshots_received != 0:
					_fail("invité incompatible a reçu des états de jeu")
					return
				last_text = arena.hud.banner
				if MISMATCH in last_text:
					refusal_seen = true
					if expected == "legacy" and "même version" in last_text:
						_pass("invité 11 reçoit le refus : " + last_text)
						return
		elif role == "guest" and expected == "notice" and refusal_seen and scene is MainMenu:
			var menu := scene as MainMenu
			if is_instance_valid(menu._status):
				last_text = menu._status.text
				var home: ScrollContainer = menu._screens.get(&"main")
				if menu._status.is_visible_in_tree() and is_instance_valid(home) \
						and home.get_global_rect().encloses(menu._status.get_global_rect()) \
						and MISMATCH in last_text and UPDATE_TEXT in last_text:
					# Le raccourci --join aurait relancé une arène s'il n'était pas neutralisé.
					await create_timer(0.35).timeout
					if not is_instance_valid(menu) or current_scene != menu:
						_fail("reconnexion automatique malgré le refus")
						return
					_pass("menu invité 12 visible : " + last_text)
					return
	_fail("aucune confirmation dans le délai ; dernier texte : " + last_text)


func _arg(prefix: String) -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			return arg.substr(prefix.length())
	return ""


func _pass(detail: String) -> void:
	print("CB16 OK ", detail)
	quit(0)


func _fail(detail: String) -> void:
	printerr("CB16 ECHEC ", detail)
	quit(1)
