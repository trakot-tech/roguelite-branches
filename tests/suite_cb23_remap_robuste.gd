extends RefCounted


func run(t: Node) -> void:
	GameSettings.ensure_loaded()
	var previous_path := GameSettings.path_override
	var previous_volume := GameSettings.volume
	var previous_custom := InputRemap.custom.duplicate(true)
	var previous_pad := InputRemap.saved_pad.duplicate(true)
	var previous_stick := InputRemap.move_right_stick
	var directory := "user://test_cb23_remap_%d" % Time.get_ticks_usec()
	var target := directory.path_join("reglages.cfg")
	var tmp := target + ".tmp"
	var backup := target + ".bak"
	t.check(DirAccess.make_dir_absolute(directory) == OK, "CB-23 · répertoire isolé")
	GameSettings.path_override = target
	var options := OptionsPanel.new()
	t.add_child(options)
	options._open_remap()
	var panel := options._remap
	InputRemap.reset_all()

	t.check(GameSettings.save_settings() == OK, "CB-23 · fichier initial enregistré")
	var initial := FileAccess.get_file_as_string(target)
	t.check(not initial.is_empty(), "CB-23 · fichier initial lisible")
	t.check(DirAccess.make_dir_absolute(tmp) == OK, "CB-23 · écriture temporaire bloquée")
	panel._start_listening(&"jump", false)
	panel.commit(KEY_G)
	t.check(panel._status.text == GameSettings.SAVE_ERROR_MESSAGE, "CB-23 · échec de remappage affiché")
	t.check(FileAccess.get_file_as_string(target) == initial, "CB-23 · dernier fichier valide préservé")
	options._close_remap()
	GameSettings.volume = 0.35
	options._changed()
	t.check(options._save_status.text == GameSettings.SAVE_ERROR_MESSAGE, "CB-23 · échec affiché dans Options")
	DirAccess.remove_absolute(tmp)
	options._changed()
	t.check(options._save_status.text.is_empty() and not FileAccess.file_exists(tmp), "CB-23 · nouvel essai réussi")
	var saved := ConfigFile.new()
	t.check(saved.load(target) == OK and is_equal_approx(float(saved.get_value("audio", "volume", 0.0)), 0.35),
		"CB-23 · fichier remplacé et relu")
	t.check(DirAccess.rename_absolute(target, backup) == OK and GameSettings._read_settings() != null,
		"CB-23 · récupération si seul le dernier fichier valide subsiste")

	options._open_remap()
	var cell: Button = panel._buttons["zone|p"]
	cell.grab_focus()
	var original := InputRemap.pad_of(&"zone").duplicate()
	panel._input(_button(0, JOY_BUTTON_A))
	t.check(panel.is_listening() and panel._listen_device == 0, "CB-23 · la validation arme la manette 0")
	panel._input(_button(1, JOY_BUTTON_X))
	var trigger := InputEventJoypadMotion.new()
	trigger.device = 1
	trigger.axis = JOY_AXIS_TRIGGER_RIGHT
	trigger.axis_value = 0.95
	panel._input(trigger)
	Input.joy_connection_changed.emit(1, false)
	t.check(panel.is_listening() and InputRemap.pad_of(&"zone") == original,
		"CB-23 · bouton, gâchette et déconnexion de l'autre manette ignorés")
	Input.joy_connection_changed.emit(0, false)
	t.check(not panel.is_listening() and "Manette déconnectée" in panel._status.text,
		"CB-23 · déconnexion de la manette initiatrice et annulation affichée")
	panel._input(_button(1, JOY_BUTTON_X))
	t.check(not panel.is_listening() and InputRemap.pad_of(&"zone") == original,
		"CB-23 · l'autre manette ne valide pas l'ancienne capture")
	panel._input(_button(1, JOY_BUTTON_A))
	trigger.device = 1
	panel._input(trigger)
	t.check(not panel.is_listening() and InputRemap.PAD_RT in InputRemap.pad_of(&"zone"),
		"CB-23 · une nouvelle capture fonctionne sur la seconde manette")
	t.check(FileAccess.file_exists(target) and not FileAccess.file_exists(backup),
		"CB-23 · nouvel enregistrement après récupération du fichier de secours")

	options.free()
	DirAccess.remove_absolute(target)
	if FileAccess.file_exists(backup):
		DirAccess.remove_absolute(backup)
	DirAccess.remove_absolute(directory)
	GameSettings.path_override = previous_path
	GameSettings.volume = previous_volume
	InputRemap.custom = previous_custom
	InputRemap.saved_pad = previous_pad
	InputRemap.move_right_stick = previous_stick
	GameSettings.apply()


func _button(device: int, code: JoyButton) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = code
	event.pressed = true
	return event
