extends RefCounted

const MENU := preload("res://scenes/ui/main_menu.tscn")


func run(t: Node) -> void:
	GameSettings.ensure_loaded()
	var saved_effects := GameSettings.effects_mode
	var saved_guide := GameSettings.guide_done
	var saved_message := MainMenu.last_message
	for scenario: int in 3:
		var mode := 2 if scenario == 1 else 0
		var menu: MainMenu = MENU.instantiate()
		menu.dry_run = true
		menu.save_dir = "user://test_refuge_titre"
		t.add_child(menu)
		GameSettings.effects_mode = mode
		menu.set_process(false)
		menu._begin_title(&"main")
		var launches: Array[Dictionary] = []
		menu.launch_requested.connect(func(cfg: Dictionary) -> void: launches.append(cfg))
		var key := InputEventKey.new()
		key.keycode = KEY_ENTER
		key.pressed = true
		if mode == 0:
			menu._input(key)
			t.check(menu.current_screen() == &"" and launches.is_empty(), "Titre · entrée bloquée pendant l’apparition")
			menu._process(0.5)
		var cards := scenario == 2
		# Isolation (relecture de GPT de Bobby, 18/12) : hors scénario « cartons », le guide est considéré vu ; sinon les
		# cartons passent désormais avant le zoom et masquent les contrôles du zoom.
		GameSettings.guide_done = not cards
		if cards:
			GameSettings.guide_done = false
			menu.dry_run = false
			menu.dry_run_after_cards = true
		var open: InputEvent = key
		if scenario == 1:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = true
			open = click
		elif cards:
			var touch := InputEventScreenTouch.new()
			touch.pressed = true
			open = touch
		menu._input(open)
		var first: Control = menu._first_focus[&"main"]
		t.check(menu.current_screen() == &"main" and first.has_focus(), "Titre · premier bouton actif")
		menu._solo_button.pressed.emit()
		if cards and mode == 0:
			# Continuité (18/12) : les cartons passent AVANT le zoom ; le zoom mène ensuite droit au jeu.
			t.check(menu.guide_cards != null and launches.is_empty() and menu._phase != MainMenu.Phase.ZOOM,
				"Titre · cartons avant le zoom")
			if menu.guide_cards != null:
				menu.guide_cards.skip_all()
			await t._frames(2)
			t.check(menu._phase == MainMenu.Phase.ZOOM and launches.is_empty(), "Titre · zoom après les cartons")
		if mode == 0:
			menu._process(1.5)
			t.check(launches.is_empty() and menu.guide_cards == null, "Titre · départ différé")
			t.check(menu._refuge.modulate == Color.WHITE, "Titre · aucun fondu au noir pendant le zoom")
			menu._process(0.11)
			t.check(menu._refuge.title_zoom == 1.0 and menu._refuge.title_left == 400.0, "Titre · arrivée à échelle native")
			t.check(menu._logo.position.y + float(menu._logo.texture.get_height()) <= 0.0 or menu._logo.modulate.a <= 0.0,
				"Titre · « Branches » est sorti du cadre à l'arrivée")
		elif cards:
			t.check(menu.guide_cards != null and launches.is_empty(), "Titre · cartons sans effets, avant le jeu")
			if menu.guide_cards != null:
				menu.guide_cards.skip_all()
		t.check(launches.size() == 1 and launches[0]["mode"] == "solo", "Titre · départ unique, immédiat sans effets")
		menu.free()
	GameSettings.effects_mode = saved_effects
	GameSettings.guide_done = saved_guide
	MainMenu.last_message = saved_message
