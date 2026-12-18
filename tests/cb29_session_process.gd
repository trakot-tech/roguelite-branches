extends SceneTree
## Recette native : ouvre le véritable menu, puis observe l'arène ou le refus.

var role := ""
var control_dir := ""
var deadline := 0
var state := ""
var archive_clicked := false


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--cb29-role="):
			role = arg.get_slice("=", 1)
		elif arg.begins_with("--cb29-control="):
			control_dir = arg.get_slice("=", 1)
	if role.is_empty() or control_dir.is_empty() or OS.has_feature("web"):
		quit(2)
		return
	SaveStore.test_count_all_writes = true
	deadline = Time.get_ticks_msec() + (20000 if role in ["refuse", "archive"] else 80000)
	change_scene_to_file.call_deferred("res://scenes/ui/main_menu.tscn")


func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() > deadline:
		return _finish(false, "attente " + role + "/" + state)
	var m := current_scene as MainMenu
	var arena := current_scene as TestArena
	if role in ["refuse", "archive"]:
		if arena != null:
			return _finish(false, "une arène s'est ouverte malgré l'occupation")
		if m == null:
			return false
		if role == "archive" and not archive_clicked:
			archive_clicked = true
			m.show_screen(&"new_world")
			var found := false
			for button: Node in m._screens[&"new_world"].find_children("*", "Button", true, false):
				if String(button.text).begins_with("Archiver ce monde"):
					found = true
					button.pressed.emit()
					break
			if not found:
				return _finish(false, "bouton d’archive absent")
			if m.current_screen() != &"main" or m._status.text != SaveSessionLease.REFUSAL:
				return _finish(false, "archive : écran %s, message %s" % [m.current_screen(), m._status.text])
		if m.current_screen() != &"main" or m._status == null or m._status.text != SaveSessionLease.REFUSAL:
			return false
		return _finish(SaveStore.test_all_write_calls == 0, "message visible ; écritures SaveStore : %d" % SaveStore.test_all_write_calls)
	if state == "retour":
		if m != null:
			_mark("menu", "")
			state = "pret_menu"
		return false
	if state == "pret_menu" and FileAccess.file_exists(control_dir.path_join("quit")):
		return _finish(true, "menu toujours actif")
	if arena == null:
		return false
	if state.is_empty():
		var admitted := arena.net.local_slot == NetSync.GUEST_SLOT if role == "guest" 			else arena.net.is_host() if role == "host" else not arena.net.is_client() and not arena.net.is_host()
		if admitted and (role == "guest" or FileAccess.file_exists(SaveStore.world_path(arena.save_dir))):
			_mark("ready", arena.save_dir)
			state = "pret"
	if state == "pret":
		if role == "host":
			var recovery := SaveStore.recovery_path(arena.save_dir)
			if FileAccess.file_exists(control_dir.path_join("seed-recovery")) and not FileAccess.file_exists(control_dir.path_join("recovery-seeded")):
				if not SaveStore.write(recovery, "reprise", {"mode": "host", "biome_layout": {"p": "coop_v4"}}):
					return _finish(false, "témoin de menu impossible")
				_mark("recovery-seeded", "")
			if FileAccess.file_exists(control_dir.path_join("clear-recovery")) and not FileAccess.file_exists(control_dir.path_join("recovery-cleared")):
				SaveStore.clear(recovery)
				_mark("recovery-cleared", "")
		if FileAccess.file_exists(control_dir.path_join("retour")):
			state = "retour"
			MainMenu.suppress_direct_launch_once = true
			arena.confirm_return_to_menu.call_deferred()
		elif FileAccess.file_exists(control_dir.path_join("quit")):
			arena.confirm_voluntary_quit.call_deferred()
			state = "fermeture"
	return false


func _mark(file: String, value: String) -> void:
	var path := control_dir.path_join(file)
	var handle := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if handle != null:
		handle.store_string(value)
		handle.close()
		DirAccess.rename_absolute(path + ".tmp", path)


func _finish(ok: bool, detail: String) -> bool:
	print("CB29 %s %s" % ["OK" if ok else "ECHEC", detail])
	quit(0 if ok else 1)
	return true
