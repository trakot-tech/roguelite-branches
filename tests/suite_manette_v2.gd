extends RefCounted
## V2.1 étape 1 : gâchettes remappables, stick de déplacement au choix, zone morte 15 %.
## Événements simulés : ne remplace pas un essai avec une vraie manette.

var t: Node


func _motion(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var m := InputEventJoypadMotion.new()
	m.axis = axis
	m.axis_value = value
	return m


func _is(axis: JoyAxis, value: float, action: StringName) -> bool:
	return InputMap.event_is_action(_motion(axis, value), action)


func _pressed(axis: JoyAxis, value: float, action: StringName) -> bool:
	return _motion(axis, value).is_action_pressed(action)


func run(runner: Node) -> void:
	t = runner
	var custom0: Dictionary = InputRemap.custom.duplicate(true)
	var saved0: Dictionary = InputRemap.saved_pad.duplicate(true)
	var stick0: bool = InputRemap.move_right_stick
	var path0: String = GameSettings.path_override
	var style0: int = GameSettings.pad_style_mode
	GameSettings.path_override = "user://test_manette_v2.cfg"
	GameSettings.pad_style_mode = 1
	InputRemap.reset_all()
	InputRemap.saved_pad.clear()

	# Zone morte.
	for a: StringName in [&"move_left", &"move_right", &"move_up", &"move_down"]:
		t.check(is_equal_approx(InputMap.action_get_deadzone(a), 0.15), "Manette V2 : zone morte 15 %% (%s)" % a)
	t.check(not _pressed(JOY_AXIS_LEFT_X, 0.14, &"move_right") and _pressed(JOY_AXIS_LEFT_X, 0.17, &"move_right"), "Manette V2 : stick à 14 % ignoré, à 17 % pris en compte")

	# Gâchettes.
	var r: Dictionary = InputRemap.rebind(&"dodge", InputRemap.PAD_LT, true)
	t.check(r["ok"] and _pressed(JOY_AXIS_TRIGGER_LEFT, 0.8, &"dodge") and not _pressed(JOY_AXIS_TRIGGER_LEFT, 0.2, &"dodge"), "Manette V2 : esquive sur LT, sans déclenchement au simple effleurement")
	t.check(not _is(JOY_AXIS_TRIGGER_RIGHT, 1.0, &"dodge") and InputRemap.pad_text(&"dodge") == "LT", "Manette V2 : RT reste libre, invite « LT »")
	GameSettings.pad_style_mode = 2
	t.check(InputRemap.pad_text(&"dodge") == "L2", "Manette V2 : nom PlayStation « L2 »")
	GameSettings.pad_style_mode = 1
	r = InputRemap.rebind(&"attack", InputRemap.PAD_LT, true)
	t.check(r["ok"] and r["swapped"] == &"dodge" and _only(&"dodge", JOY_BUTTON_X), "Manette V2 : conflit sur LT, les deux commandes s'échangent")
	t.check(InputRemap.keys_of(&"attack") == InputRemap.default_keys(&"attack"), "Manette V2 : clavier inchangé")
	for bad: int in [1000, 1001, 1002, 1003, 1006, 22]:
		t.check(not InputRemap.rebind(&"jump", bad, true)["ok"], "Manette V2 : code %d refusé" % bad)

	# Tous les boutons par défaut doivent pouvoir être réattribués, et l'échange survivre à une relecture.
	for id: StringName in InputRemap._pad_ids():
		for c: int in InputRemap.default_pad(id):
			t.check(not InputRemap.is_reserved(c, true), "Manette V2 : %s (bouton par défaut de %s) réattribuable" % [InputRemap.pad_name(c), id])
	InputRemap.reset_all()
	r = InputRemap.rebind(&"jump", JOY_BUTTON_X, true)
	GameSettings.save_settings()
	GameSettings.load_settings()
	t.check(r["ok"] and _only(&"jump", JOY_BUTTON_X) and _only(&"attack", JOY_BUTTON_A), "Manette V2 : échange saut/attaque (A/X) conservé après relecture")
	InputRemap.reset_all()
	InputRemap.rebind(&"attack", InputRemap.PAD_LT, true)

	# Stick de déplacement.
	InputRemap.move_right_stick = true
	InputRemap.apply()
	t.check(_is(JOY_AXIS_RIGHT_X, 1.0, &"move_right") and _is(JOY_AXIS_RIGHT_Y, -1.0, &"move_up") and not _is(JOY_AXIS_LEFT_X, 1.0, &"move_right"), "Manette V2 : déplacement au stick droit")
	t.check(_is(JOY_AXIS_LEFT_X, 1.0, &"ui_right") and InputMap.event_is_action(_pad(JOY_BUTTON_DPAD_LEFT), &"move_left"), "Manette V2 : menus au stick gauche et croix conservés")

	# Enregistrement puis relecture.
	GameSettings.save_settings()
	InputRemap.reset_all()
	t.check(_is(JOY_AXIS_LEFT_X, -1.0, &"move_left") and not _is(JOY_AXIS_RIGHT_X, -1.0, &"move_left") and not _is(JOY_AXIS_TRIGGER_LEFT, 1.0, &"attack"), "Manette V2 : « Par défaut » rétablit sticks et boutons")
	GameSettings.load_settings()
	t.check(InputRemap.move_right_stick and _only(&"attack", InputRemap.PAD_LT) and _is(JOY_AXIS_TRIGGER_LEFT, 1.0, &"attack"), "Manette V2 : réglages relus après enregistrement")

	# Ancien fichier (V1) : aucun des nouveaux réglages.
	var old := ConfigFile.new()
	old.set_value("commandes", "manette_jump", [JOY_BUTTON_LEFT_STICK])
	old.save(GameSettings.path())
	GameSettings.load_settings()
	t.check(not InputRemap.move_right_stick and _only(&"jump", JOY_BUTTON_LEFT_STICK) and _only(&"attack", JOY_BUTTON_X), "Manette V2 : fichier de réglages V1 toujours lu")

	# Ancien fichier dont les boutons sont ceux des actions V2.2 : les choix du joueur restent, les nouvelles s'écartent.
	old.set_value("commandes", "manette_jump", [InputRemap.PAD_LT])
	old.set_value("commandes", "manette_dodge", [InputRemap.PAD_RT])
	old.set_value("commandes", "clavier_jump", [KEY_U])
	old.set_value("manette_perso", "jump", [JOY_BUTTON_LEFT_STICK])
	for id: StringName in [&"attack", &"zone", &"dodge", &"interact"]:
		old.set_value("manette_perso", id, InputRemap.default_pad(id))
	old.save(GameSettings.path())
	GameSettings.load_settings()
	t.check(_only(&"jump", InputRemap.PAD_LT) and _only(&"dodge", InputRemap.PAD_RT) and InputRemap.keys_of(&"jump") == ([KEY_U] as Array[int]),
		"Manette V2 : anciens choix sur LT, RT et U conservés")
	t.check(_no_double(false) and _no_double(true), "Manette V2 : actions V2.2 placées sans conflit avec un ancien fichier")
	t.check(InputRemap.saved_pad.size() == InputRemap._pad_ids().size(), "Manette V2 : anciens boutons mémorisés complétés")
	for id: StringName in InputRemap.V2_2_IDS:
		for c: int in InputRemap.default_keys(id):
			t.check(not InputRemap.is_reserved(c, false), "Manette V2 : touche par défaut de %s réattribuable" % id)
	old.clear()
	InputRemap.saved_pad.clear()
	# V3.4b : fichier enregistré en préréglage Équilibrée avant le bouton de voie : le préréglage reste reconnu.
	for id: StringName in InputRemap._pad_ids():
		if id != &"voie":
			old.set_value("commandes", "manette_%s" % id, InputRemap.preset_pad(&"equilibree", id))
	old.save(GameSettings.path())
	GameSettings.load_settings()
	t.check(InputRemap.current_preset() == &"equilibree" and _only(&"voie", JOY_BUTTON_LEFT_STICK),
		"Manette V3.4b : ancien fichier en Équilibrée, la voie prend L3 et le préréglage reste reconnu")
	old.clear()
	InputRemap.reset_all()
	InputRemap.saved_pad.clear()
	GameSettings.save_settings()  # le fichier d'essai ne déborde pas sur les tests suivants

	# Écran « Commandes ».
	InputRemap.reset_all()
	var panel := RemapPanel.new()
	t.add_child(panel)
	panel._start_listening(&"zone", true)
	panel._input(_motion(JOY_AXIS_LEFT_X, 1.0))
	t.check(panel.is_listening(), "Manette V2 : un stick ne valide pas la capture")
	panel._held_triggers["0|%d" % InputRemap.PAD_RT] = true
	panel._input(_motion(JOY_AXIS_TRIGGER_RIGHT, 0.9))
	t.check(panel.is_listening(), "Manette V2 : gâchette déjà enfoncée ignorée")
	panel._input(_motion(JOY_AXIS_TRIGGER_RIGHT, 0.0))
	panel._input(_motion(JOY_AXIS_TRIGGER_RIGHT, 0.9))
	t.check(not panel.is_listening() and _only(&"zone", InputRemap.PAD_RT), "Manette V2 : RT capturée dans l'écran Commandes")
	panel._stick.pressed.emit()
	t.check(InputRemap.move_right_stick and panel._stick.text == "Stick : droit", "Manette V2 : choix du stick dans l'écran Commandes")
	panel._reset.pressed.emit()
	t.check(not InputRemap.move_right_stick and panel._stick.text == "Stick : gauche", "Manette V2 : « Par défaut » remet le stick gauche")

	# Préréglages (étape 2).
	InputRemap.saved_pad.clear()
	t.check(InputRemap.current_preset() == &"classique" and panel._preset.text == "Manette : Classique", "Manette V2 : boutons V1 par défaut (Classique)")
	InputRemap.rebind(&"jump", KEY_G, false)
	for p: StringName in [&"equilibree", &"action", &"souls", &"visee"]:
		panel._preset.pressed.emit()
		t.check(InputRemap.current_preset() == p and panel._preset.text == "Manette : %s" % PadPresets.LABELS[p], "Manette V2 : préréglage %s choisi" % p)
		var used: Array[int] = []
		var clean: bool = true
		for id: StringName in InputRemap._pad_ids():
			for c: int in InputRemap.pad_of(id):
				clean = clean and c not in used and InputRemap.valid_code(c, true) and not InputRemap.is_reserved(c, true)
				used.append(c)
			clean = clean and not InputRemap.pad_of(id).is_empty()
		t.check(clean, "Manette V2 : préréglage %s sans conflit, aucune action sans bouton" % p)
		for id: StringName in PadPresets.MAPS[p]:
			t.check(_only(id, PadPresets.MAPS[p][id]), "Manette V2 : %s, %s sur %s" % [p, id, InputRemap.pad_text(id)])
		GameSettings.load_settings()
		t.check(InputRemap.current_preset() == p, "Manette V2 : préréglage %s relu après enregistrement" % p)
	t.check(InputRemap.keys_text(&"jump") == InputRemap.key_name(KEY_G), "Manette V2 : les préréglages gardent le clavier personnalisé")
	panel._preset.pressed.emit()
	t.check(InputRemap.current_preset() == &"classique", "Manette V2 : retour à Classique en fin de liste")
	# Commandes personnelles : retrouvées après l'essai d'un préréglage, même après relecture du fichier.
	InputRemap.rebind(&"dodge", JOY_BUTTON_LEFT_STICK, true)
	t.check(InputRemap.current_preset() == &"perso", "Manette V2 : boutons modifiés = Personnalisée")
	panel._preset.pressed.emit()
	GameSettings.load_settings()
	t.check(InputRemap.current_preset() == &"classique" and InputRemap.saved_pad.size() == InputRemap._pad_ids().size(), "Manette V2 : boutons personnels mémorisés")
	for i: int in 5:
		panel._preset.pressed.emit()
	t.check(InputRemap.current_preset() == &"perso" and _only(&"dodge", JOY_BUTTON_LEFT_STICK), "Manette V2 : boutons personnels retrouvés")
	var broken := ConfigFile.new()
	broken.set_value("manette_perso", "jump", [999])
	broken.save(GameSettings.path())
	GameSettings.load_settings()
	t.check(InputRemap.saved_pad.is_empty() and InputRemap.current_preset() == &"classique", "Manette V2 : boutons mémorisés invalides ignorés")
	panel.queue_free()

	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path()))
	GameSettings.path_override = path0
	GameSettings.pad_style_mode = style0
	InputRemap.custom = custom0
	InputRemap.saved_pad = saved0
	InputRemap.move_right_stick = stick0
	InputRemap.apply()


func _no_double(pad: bool) -> bool:
	var seen: Array[int] = []
	for a: Dictionary in InputRemap.ACTIONS:
		if pad and not a["pad"]:
			continue
		var codes: Array[int] = InputRemap.pad_of(a["id"]) if pad else InputRemap.keys_of(a["id"])
		if codes.is_empty() or codes.any(func(c: int) -> bool: return c in seen):
			return false
		seen.append_array(codes)
	return true


func _pad(button: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = true
	return e


func _only(action: StringName, code: int) -> bool:
	var codes: Array[int] = InputRemap.pad_of(action)
	return codes.size() == 1 and codes[0] == code
