extends RefCounted

## Écran titre (décision du joueur, 20/12) : un appui lance la partie solo, sans menu ni cartons ;
## le bouton « Menu » et Échap ouvrent le menu principal (coop, options, reprise).
const MENU := preload("res://scenes/ui/main_menu.tscn")


func _menu(t: Node, mode: int) -> MainMenu:
	var menu: MainMenu = MENU.instantiate()
	menu.dry_run = true
	menu.save_dir = "user://test_refuge_titre"
	t.add_child(menu)
	GameSettings.effects_mode = mode
	menu.set_process(false)
	menu._begin_title()
	return menu


func run(t: Node) -> void:
	GameSettings.ensure_loaded()
	var saved_effects := GameSettings.effects_mode
	var saved_guide := GameSettings.guide_done
	var saved_message := MainMenu.last_message
	var key := InputEventKey.new()
	key.keycode = KEY_ENTER
	key.pressed = true
	# Appui au titre, avec et sans effets, joueur neuf ou non : départ solo direct.
	for scenario: int in 3:
		var mode := 2 if scenario == 1 else 0
		GameSettings.guide_done = scenario != 2
		var menu := _menu(t, mode)
		var launches: Array[Dictionary] = []
		menu.launch_requested.connect(func(cfg: Dictionary) -> void: launches.append(cfg))
		if mode == 0:
			menu._input(key)
			t.check(menu.current_screen() == &"" and launches.is_empty(), "Titre · entrée bloquée pendant l’apparition")
			menu._process(0.5)
		var open: InputEvent = key
		if scenario == 1:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = true
			click.position = Vector2(320, 180)
			open = click
		elif scenario == 2:
			var touch := InputEventScreenTouch.new()
			touch.pressed = true
			touch.position = Vector2(320, 180)
			open = touch
		menu._input(open)
		t.check(menu.current_screen() == &"" and menu.guide_cards == null, "Titre · un appui, ni menu ni cartons")
		if mode == 0:
			t.check(menu._phase == MainMenu.Phase.ZOOM and launches.is_empty(), "Titre · zoom engagé")
			menu._process(1.5)
			t.check(launches.is_empty(), "Titre · départ différé")
			t.check(menu._refuge.modulate == Color.WHITE, "Titre · aucun fondu au noir pendant le zoom")
			menu._process(0.11)
			t.check(menu._refuge.title_zoom == 1.0 and menu._refuge.title_left == 400.0, "Titre · arrivée à échelle native")
			t.check(menu._logo.position.y + float(menu._logo.texture.get_height()) <= 0.0 or menu._logo.modulate.a <= 0.0,
				"Titre · « Branches » est sorti du cadre à l'arrivée")
		t.check(launches.size() == 1 and launches[0]["mode"] == "solo" and launches[0].get("cards_shown", false) == true,
			"Titre · départ solo unique")
		menu.free()
	# Échap et bouton « Menu » : menu principal, aucun départ.
	for via_button: bool in [false, true]:
		var menu := _menu(t, 2)
		var launches: Array[Dictionary] = []
		menu.launch_requested.connect(func(cfg: Dictionary) -> void: launches.append(cfg))
		if via_button:
			menu._title_menu_button.pressed.emit()
		else:
			var cancel := InputEventAction.new()
			cancel.action = &"ui_cancel"
			cancel.pressed = true
			menu._input(cancel)
		var first: Control = menu._first_focus[&"main"]
		t.check(menu.current_screen() == &"main" and first.has_focus() and launches.is_empty(),
			"Titre · %s ouvre le menu" % ("bouton Menu" if via_button else "Échap"))
		t.check(not menu._title_menu_button.visible, "Titre · bouton Menu masqué une fois le menu ouvert")
		menu.free()
	GameSettings.effects_mode = saved_effects
	GameSettings.guide_done = saved_guide
	MainMenu.last_message = saved_message
