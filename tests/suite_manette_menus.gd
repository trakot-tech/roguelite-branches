extends RefCounted
## V2.1 étape 3 : menus à la manette seule (événements simulés : ne remplace pas un essai avec une vraie manette).

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")
var t: Node


func _press(button: JoyButton) -> void:
	for down: bool in [true, false]:
		var e := InputEventJoypadButton.new()
		e.button_index = button
		e.pressed = down
		e.pressure = 1.0 if down else 0.0
		t.get_viewport().push_input(e)
	await t.get_tree().process_frame


func _focus() -> Control:
	return t.get_viewport().gui_get_focus_owner()


func run(runner: Node) -> void:
	t = runner
	var pad0: bool = InputHints.using_pad
	var path0: String = GameSettings.path_override
	GameSettings.path_override = "user://test_manette_menus.cfg"
	InputHints.using_pad = true
	await _main_menu()
	await _pause()
	await _report()
	_vibration_settings()
	# Laisse finir les sons d'interface : un son en cours à la fermeture est compté comme objet resté en mémoire.
	await t.get_tree().create_timer(2.0).timeout
	InputHints.using_pad = pad0
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.path()))
	GameSettings.path_override = path0


func _main_menu() -> void:
	var menu: MainMenu = (load("res://scenes/ui/main_menu.tscn") as PackedScene).instantiate()
	t.add_child(menu)
	await t.get_tree().process_frame
	await t.get_tree().process_frame
	for id: StringName in menu._screens.keys():
		menu.show_screen(id)
		await t.get_tree().process_frame
		var screen: Control = menu._screens[id]
		var f := _focus()
		t.check(f != null and screen.is_ancestor_of(f), "Menus manette : %s, un élément est sélectionné à l'ouverture" % id)
		# Chaque bouton visible doit être atteignable à la croix (recherche de proche en proche).
		var seen: Dictionary = {}
		var todo: Array[Control] = []
		if f != null:
			seen[f] = true
			todo.append(f)
		while not todo.is_empty():
			var at: Control = todo.pop_back()
			for d: JoyButton in [JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT, JOY_BUTTON_DPAD_RIGHT]:
				if at is Slider and (d == JOY_BUTTON_DPAD_LEFT or d == JOY_BUTTON_DPAD_RIGHT):
					continue
				at.grab_focus()
				await _press(d)
				var to := _focus()
				if to != null and not seen.has(to):
					seen[to] = true
					todo.append(to)
		var missed: Array[String] = []
		for b: Node in screen.find_children("*", "BaseButton", true, false):
			var btn := b as BaseButton
			if btn.is_visible_in_tree() and not btn.disabled and btn.focus_mode != Control.FOCUS_NONE and not seen.has(btn):
				missed.append(str(btn.get("text")))
		t.check(missed.is_empty(), "Menus manette : %s, tous les boutons atteignables à la croix (manquants : %s)" % [id, missed])
		if id != &"main":
			if f != null:
				f.grab_focus()
			await _press(JOY_BUTTON_B)
			t.check(menu.current_screen() == &"main", "Menus manette : %s, B revient au menu principal" % id)
	# Adresse et port au pavé de chiffres.
	menu.show_screen(&"join")
	menu._address.text = ""
	for ch: String in "192.168.1.20":
		(menu._pad_keys[ch] as Button).grab_focus()
		await _press(JOY_BUTTON_A)
	t.check(menu._address.text == "192.168.1.20", "Menus manette : adresse saisie avec A (%s)" % menu._address.text)
	(menu._pad_keys["<"] as Button).grab_focus()
	await _press(JOY_BUTTON_A)
	t.check(menu._address.text == "192.168.1.2", "Menus manette : Effacer retire un chiffre")
	(menu._pad_keys["champ"] as Button).pressed.emit()
	menu._port.text = ""
	for ch: String in "1234567.":
		(menu._pad_keys[ch] as Button).pressed.emit()
	t.check(menu._port.text == "12345" and menu._address.text == "192.168.1.2", "Menus manette : port limité à cinq chiffres")
	menu.queue_free()
	await t.get_tree().process_frame


func _pause() -> void:
	var arena: TestArena = ARENA.instantiate()
	t.add_child(arena)
	await t.get_tree().process_frame
	arena.load_sector(&"training")
	await t.get_tree().process_frame
	t.check(arena.can_swap_here(), "Menus manette : changement de héros permis ici")
	var before: HeroData = arena.hero.data
	arena.pause_menu.open(false)
	await t.get_tree().process_frame
	t.check(arena.pause_menu._btn_swap.visible and _focus() == arena.pause_menu._btn_a, "Menus manette : pause, « Changer de héros » affiché, « Reprendre » sélectionné")
	arena.pause_menu._btn_swap.pressed.emit()
	t.check(not arena.pause_menu.visible and arena.hero.data != before, "Menus manette : héros changé depuis la pause, partie reprise")
	arena.load_sector(&"a1")
	await t.get_tree().process_frame
	arena.pause_menu.open(false)
	t.check(not arena.pause_menu._btn_swap.visible, "Menus manette : pas de changement de héros en expédition")
	arena.pause_menu.close()
	# Options puis Commandes depuis la pause, et retour avec B.
	arena.pause_menu.open(false)
	arena.pause_menu._btn_opt.grab_focus()
	await _press(JOY_BUTTON_A)
	var f := _focus()
	t.check(arena.pause_menu._options.visible and f != null and arena.pause_menu._options.is_ancestor_of(f), "Menus manette : pause, options ouvertes avec une sélection")
	await _press(JOY_BUTTON_B)
	t.check(arena.pause_menu.visible and _focus() == arena.pause_menu._btn_a, "Menus manette : options, B revient à la pause")
	arena.pause_menu.close()
	t.get_tree().paused = false
	await _vibrations(arena)
	await _disconnect(arena)
	# Écran « chargement échoué » : A réessaie.
	arena._client_loading = true
	arena.client_load_failed = true
	arena._client_gen = {"p": "site:test"}
	var a := InputEventJoypadButton.new()
	a.button_index = JOY_BUTTON_A
	a.pressed = true
	arena._unhandled_input(a)
	t.check(not arena.client_load_failed, "Menus manette : A réessaie après un chargement échoué")
	arena.client_load_failed = true
	var txt: String = arena._failed_keys(true)
	t.check(txt.contains("[%s] Réessayer" % InputRemap.pad_name(JOY_BUTTON_A)) and txt.contains("[%s] Quitter" % InputRemap.pad_name(JOY_BUTTON_B)), "Menus manette : l'écran affiche les boutons de la manette")
	InputHints.using_pad = false
	t.check(arena._failed_keys(true) == "[R] Réessayer    [Échap] Quitter", "Menus manette : texte clavier inchangé")
	InputHints.using_pad = true
	var b := InputEventJoypadButton.new()
	b.button_index = JOY_BUTTON_B
	b.pressed = true
	arena._unhandled_input(b)
	t.check(arena.pause_menu.visible and arena.pause_menu.confirming, "Menus manette : B demande confirmation avant de quitter")
	arena.client_load_failed = false
	arena._client_loading = false
	t.get_tree().paused = false
	arena.queue_free()
	await t.get_tree().process_frame
	t.get_tree().paused = false


func _report() -> void:
	var rep := ExpeditionReport.new()
	rep.setup({"win": true, "title": "Titre", "sub": "Sous-titre", "kept": "Rien", "lost": "Rien", "world": "Rien"})
	t.add_child(rep)
	await t.get_tree().process_frame
	await t.get_tree().process_frame
	t.check(_focus() == rep.button, "Menus manette : bilan, « Continuer » sélectionné")
	var closed: Array[bool] = [false]
	rep.closed.connect(func() -> void: closed[0] = true)
	await _press(JOY_BUTTON_A)
	t.check(closed[0], "Menus manette : bilan fermé avec A")
	await t.get_tree().process_frame


func _vibrations(arena: TestArena) -> void:
	var vib0: int = GameSettings.vibration
	var last0: int = InputHints.last_pad
	var sent: Array = []
	Rumble.stop()
	Rumble.test_log = sent
	InputHints.using_pad = true
	InputHints.last_pad = 3
	GameSettings.vibration = 100
	await t.get_tree().process_frame
	arena.hero.gesture.emit(&"attack")
	t.check(sent.size() == 1 and sent[0][0] == 3 and is_equal_approx(sent[0][1], 0.10) and is_equal_approx(sent[0][2], 0.035), "Vibrations : attaque 10 %%, 35 ms, sur la manette utilisée (%s)" % [sent])
	arena.hero.hurt.emit(DamageInfo.make(1, &"test"))
	arena.hero.gesture.emit(&"attack")
	t.check(sent.size() == 2 and is_equal_approx(sent[1][1], 0.65), "Vibrations : un coup reçu n'est pas coupé par une attaque")
	arena._open_pause(false)
	t.check(sent.size() == 3 and is_zero_approx(sent[2][1]), "Vibrations : arrêtées par la pause")
	arena.hero.gesture.emit(&"dash")
	t.check(sent.size() == 3, "Vibrations : aucune pendant la pause")
	arena.pause_menu.close()
	t.get_tree().paused = false
	GameSettings.vibration = 50
	arena.hero.gesture.emit(&"heavy")
	t.check(sent.size() == 4 and is_equal_approx(sent[3][1], 0.175), "Vibrations : réglage 50 % appliqué")
	Rumble.stop()
	sent.clear()
	GameSettings.vibration = 0
	arena.hero.gesture.emit(&"heavy")
	GameSettings.vibration = 100
	InputHints.using_pad = false
	arena.hero.gesture.emit(&"heavy")
	InputHints.using_pad = true
	InputHints.last_pad = -1
	arena.hero.gesture.emit(&"heavy")
	t.check(sent.is_empty(), "Vibrations : aucune à 0 %, au clavier ou sans manette")
	var other := Hero.new()
	InputHints.last_pad = 3
	other.gesture.emit(&"heavy")
	other.free()
	t.check(sent.is_empty(), "Vibrations : le héros d'un autre joueur ne fait pas vibrer")
	Rumble.stop()
	Rumble.test_log = null
	GameSettings.vibration = vib0
	InputHints.last_pad = last0


func _disconnect(arena: TestArena) -> void:
	var last0: int = InputHints.last_pad
	var pm: PauseMenu = arena.pause_menu
	t.check(Input.joy_connection_changed.is_connected(arena._on_joy_connection), "Débranchement : signal de Godot écouté")
	InputHints.using_pad = true
	InputHints.last_pad = 2
	arena._on_joy_connection(5, false)
	t.check(not pm.visible, "Débranchement : une autre manette ne met pas en pause")
	arena._on_joy_connection(2, false)
	t.check(pm.visible and t.get_tree().paused and pm._text.text.begins_with("Manette débranchée"), "Débranchement : pause avec explication")
	arena._on_joy_connection(4, true)
	t.check(not pm.visible and not t.get_tree().paused and InputHints.last_pad == 4, "Débranchement : reprise au rebranchement, même sous un autre numéro")
	arena._on_joy_connection(4, false)
	pm._show_options()
	arena._on_joy_connection(4, true)
	t.check(pm.visible and t.get_tree().paused, "Débranchement : pas de reprise si les options sont ouvertes")
	pm.close()
	arena._on_joy_connection(4, false)
	pm.close()
	arena._open_pause(false)
	arena._on_joy_connection(4, true)
	t.check(pm.visible, "Débranchement : une pause voulue ensuite ne se ferme pas seule")
	t.check(not pm._text.text.contains("débranchée"), "Débranchement : message absent d'une pause ordinaire")
	pm.close()
	InputHints.last_pad = 4
	InputHints.using_pad = false
	arena._on_joy_connection(4, false)
	t.check(not pm.visible, "Débranchement : rien au clavier")
	InputHints.using_pad = true
	InputHints.last_pad = last0
	t.get_tree().paused = false
	await t.get_tree().process_frame


func _vibration_settings() -> void:
	var vib0: int = GameSettings.vibration
	GameSettings.vibration = 30
	GameSettings.save_settings()
	GameSettings.vibration = 100
	GameSettings.load_settings()
	t.check(GameSettings.vibration == 30, "Vibrations : réglage relu après enregistrement")
	var cfg := ConfigFile.new()
	cfg.set_value("manette", "noms_boutons", "auto")
	cfg.save(GameSettings.path())
	GameSettings.load_settings()
	t.check(GameSettings.vibration == 100, "Vibrations : 100 % avec un ancien fichier de réglages")
	cfg.set_value("manette", "vibrations", "beaucoup")
	cfg.save(GameSettings.path())
	GameSettings.load_settings()
	t.check(GameSettings.vibration == 100, "Vibrations : valeur invalide ignorée")
	GameSettings.vibration = vib0
