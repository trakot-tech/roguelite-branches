extends RefCounted

var _runner: Node


func run(runner: Node) -> void:
	_runner = runner
	GameSettings.ensure_loaded()
	var guide_done := GameSettings.guide_done
	var sticks := InputRemap.move_right_stick
	var saved: Dictionary = InputRemap.custom.duplicate(true)
	var style := GameSettings.pad_style_mode
	var using_pad := InputHints.using_pad
	var input_before := [InputHints.last_pad, InputHints.sony_pad, InputHints._sony_known]
	await _keyboard_and_focus()
	await _pad_reconnect()
	await _remapped_axis()
	InputRemap.custom = saved
	InputRemap.move_right_stick = sticks
	InputRemap.apply()
	GameSettings.pad_style_mode = style
	InputHints.using_pad = using_pad
	InputHints.last_pad = input_before[0]
	InputHints.sony_pad = input_before[1]
	InputHints._sony_known = input_before[2]
	GameSettings.guide_done = guide_done


func _new_cards() -> GuideCards:
	var cards := GuideCards.new()
	_runner.add_child(cards)
	return cards


func _key(code: Key, down: bool, echo: bool = false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	event.echo = echo
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _pad(device: int, code: JoyButton, down: bool) -> void:
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _axis(axis: JoyAxis, value: float, device: int = 0) -> void:
	var event := InputEventJoypadMotion.new()
	event.device = device
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _keyboard_and_focus() -> void:
	_key(KEY_SPACE, true)
	var cards := _new_cards()
	_key(KEY_SPACE, true, true)
	_key(KEY_SPACE, true)
	_runner.check(cards.index == 0, "CB24 : la touche ayant ouvert les cartons et son écho ne font pas avancer")
	_key(KEY_ENTER, false)
	_key(KEY_SPACE, true)
	_runner.check(cards.index == 0, "CB24 : relâcher une autre touche de Valider ne réarme pas Espace")
	cards.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	# Le jeu ne doit pas recevoir le relâchement du système pendant ce test.
	cards.read_events = false
	_key(KEY_SPACE, false)
	cards.read_events = true
	_key(KEY_ENTER, true)
	_key(KEY_ENTER, false)
	_runner.check(cards.index == 0, "CB24 : le focus perdu ne laisse pas avancer les cartons")
	cards.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_key(KEY_SPACE, true, true)
	_runner.check(cards.index == 0, "CB24 : regain de focus + écho sans front frais ne font rien")
	_key(KEY_SPACE, true)
	_runner.check(cards.index == 1, "CB24 : le premier appui neuf après un relâchement perdu avance")
	cards.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	cards.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	_key(KEY_SPACE, true)
	_runner.check(cards.index == 1, "CB24 : si Espace est encore tenue au regain, elle ne compte pas comme un nouvel appui")
	_key(KEY_SPACE, false)
	_key(KEY_SPACE, true)
	_runner.check(cards.index == 2, "CB24 : relâcher puis presser de nouveau avance exactement une fois")
	_key(KEY_SPACE, false)
	cards.queue_free()
	await _runner.get_tree().process_frame


func _pad_reconnect() -> void:
	var cards := _new_cards()
	_pad(0, JOY_BUTTON_A, true)
	_pad(1, JOY_BUTTON_A, false)
	_pad(0, JOY_BUTTON_A, true)
	_runner.check(cards.index == 1, "CB24 : la relâche d'une autre manette ne donne pas un nouvel appui sur la première")
	Input.joy_connection_changed.emit(1, false)
	_pad(0, JOY_BUTTON_A, true)
	_runner.check(cards.index == 1, "CB24 : débrancher une autre manette ne réarme pas le premier bouton")
	Input.joy_connection_changed.emit(0, false)
	_runner.check(cards.index == 1, "CB24 : la déconnexion elle-même n'avance pas")
	Input.joy_connection_changed.emit(0, true)
	_pad(0, JOY_BUTTON_A, true)
	_runner.check(cards.index == 2, "CB24 : premier appui de la manette reconnectée sans ancien relâchement")
	_pad(0, JOY_BUTTON_A, false)
	_pad(0, JOY_BUTTON_START, true)
	_runner.check(cards.is_done() and cards.closing_action == &"pause", "CB24 : Start reste une sortie volontaire sur front frais")
	_pad(0, JOY_BUTTON_START, false)
	await _runner.get_tree().process_frame


func _remapped_axis() -> void:
	InputRemap.reset_all()
	var binding: Dictionary = InputRemap.rebind(&"attack", InputRemap.PAD_RT, true)
	_runner.check(binding.get("ok", false), "CB24 : vraie réaffectation d'Attaque sur gâchette R2")
	GameSettings.pad_style_mode = 2
	var menu: MainMenu = load("res://scenes/ui/main_menu.tscn").instantiate()
	menu.dry_run_after_cards = true
	menu.save_dir = "user://test_cb24_guide_input"
	var launch: Array[Dictionary] = []
	menu.launch_requested.connect(func(cfg: Dictionary) -> void: launch.append(cfg))
	_runner.add_child(menu)
	GameSettings.guide_done = false
	menu._launch({"mode": "solo", "guide": true})
	var cards: GuideCards = menu.guide_cards
	_axis(JOY_AXIS_LEFT_X, 1.0)
	_axis(JOY_AXIS_TRIGGER_LEFT, 0.9)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.45)
	_runner.check(cards.index == 0, "CB24 : stick, autre gâchette et déflexion faible ne valident pas")
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.75)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.95)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.45)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.8)
	_runner.check(cards.index == 1, "CB24 : une gâchette tenue et oscillant autour du seuil ne progresse qu'une fois")
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0, 1)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.8)
	_runner.check(cards.index == 1, "CB24 : le neutre de la deuxième manette ne réarme pas le premier axe")
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.15)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.8)
	_runner.check(cards.index == 2, "CB24 : un retour sous la zone basse suivi d'un nouvel appui avance")
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.85)
	await _runner.get_tree().process_frame
	_runner.check(launch.is_empty() and menu._cards_release_action == &"attack", "CB24 : l'attaque analogique qui termine les cartons ne fuit pas à l'arrivée")
	_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await _runner.get_tree().process_frame
	await _runner.get_tree().process_frame
	_runner.check(launch.size() == 1 and menu._cards_release_action == &"", "CB24 : le relâchement de la gâchette ouvre le jeu une seule fois")
	menu.queue_free()
	await _runner.get_tree().process_frame
