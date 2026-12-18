extends RefCounted

const MENU := preload("res://scenes/ui/main_menu.tscn")
const ARENA := preload("res://scenes/arena/test_arena.tscn")


func run(t: Node) -> void:
	GameSettings.ensure_loaded()
	var saved_intro := GameSettings.intro_seen
	var saved_pad := InputHints.using_pad
	var saved_large := GameSettings.large_text
	GameSettings.intro_seen = true
	for large: bool in [false, true]:
		GameSettings.large_text = large
		var menu := MENU.instantiate() as MainMenu
		menu.dry_run = true
		t.add_child(menu)
		await _frames(t)
		menu.show_screen(&"howto")
		await _frames(t)
		var pane := menu.find_child("HowToReadingPane", true, false) as ScrollContainer
		await _verify_reading(t, pane, "menu (agrandi : %s)" % large)
		var back := t.get_viewport().gui_get_focus_owner() as Button
		t.check(back != null and back.text == "Retour" and not pane.get_global_rect().intersects(back.get_global_rect()),
			"CB24 aide : Retour reste hors du texte déroulant")
		menu.show_screen(&"main")
		menu.show_screen(&"howto")
		await _frames(t)
		t.check(pane.scroll_vertical == 0, "CB24 aide : rouvrir le menu repart du haut")
		await _key(t, KEY_ESCAPE)
		t.check(menu.current_screen() == &"main", "CB24 aide : Échap revient bien au menu")
		menu.queue_free()
		await _frames(t)
	var arena := ARENA.instantiate() as TestArena
	arena.net_config = {"mode": "solo", "no_journal": true, "save_dir": ""}
	t.add_child(arena)
	await _frames(t)
	var pause := arena.pause_menu
	arena.toggle_pause()
	await _frames(t)
	pause._btn_help.pressed.emit()
	await _frames(t)
	await _verify_reading(t, pause._help_scroll, "pause (agrandie)")
	var pause_back := pause.get_viewport().gui_get_focus_owner()
	await _pad(t, JOY_BUTTON_DPAD_LEFT)
	t.check(pause_back == pause._help_back and pause.get_viewport().gui_get_focus_owner() == pause._btn_hud_help,
		"CB24 aide : la croix horizontale donne accès à l’aide à l’écran sans faire défiler")
	await _pad(t, JOY_BUTTON_B)
	t.check(pause.visible and not pause.helping, "CB24 aide : B revient à la pause, pas au jeu")
	pause._btn_help.pressed.emit()
	await _frames(t)
	t.check(pause._help_scroll.scroll_vertical == 0, "CB24 aide : rouvrir depuis la pause repart du haut")
	arena.queue_free()
	await _frames(t)
	InputHints.using_pad = true
	t.check("MANETTE" in HowToPlay.text(null, true) and "relever" not in HowToPlay.text(null, true)
		and "relever" in HowToPlay.text(null, false),
		"CB24 aide : la manette Web ne mentionne pas le relevage, l’aide PC le conserve")
	InputHints.using_pad = false
	t.check("relever" not in HowToPlay.text(null, true) and "relever" in HowToPlay.text(null, false),
		"CB24 aide : même différence entre navigateur solo et PC au clavier")
	InputHints.using_pad = saved_pad
	GameSettings.intro_seen = saved_intro
	GameSettings.large_text = saved_large


func _verify_reading(t: Node, pane: ScrollContainer, label: String) -> void:
	if pane == null:
		t.check(false, "CB24 aide : panneau de lecture présent %s" % label)
		return
	var before := pane.scroll_vertical
	var max_scroll := pane.get_v_scroll_bar().max_value - pane.get_v_scroll_bar().page
	var focused: Control = t.get_viewport().gui_get_focus_owner()
	await _key(t, KEY_DOWN)
	var down := pane.scroll_vertical
	await _pad(t, JOY_BUTTON_DPAD_DOWN)
	var pad_down := pane.scroll_vertical
	await _pad(t, JOY_BUTTON_DPAD_UP)
	var pad_up := pane.scroll_vertical
	await _key(t, KEY_UP)
	var up := pane.scroll_vertical
	t.check(before == 0 and max_scroll > 64.0 and down == 32 and pad_down == 64 and pad_up == 32 and up == 0
		and t.get_viewport().gui_get_focus_owner() == focused,
		"CB24 aide : %s démarre en haut, clavier/croix par pas sans avaler le focus (%s)" % [label, [before, down, pad_down, pad_up, up]])
	await _key(t, KEY_DOWN)
	await _key(t, KEY_DOWN)


func _key(t: Node, code: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = true
	Input.parse_input_event(event)
	await t.get_tree().process_frame
	event.pressed = false
	Input.parse_input_event(event)
	await t.get_tree().process_frame


func _pad(t: Node, button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	Input.parse_input_event(event)
	await t.get_tree().process_frame
	event.pressed = false
	Input.parse_input_event(event)
	await t.get_tree().process_frame


func _frames(t: Node) -> void:
	for i: int in 3:
		await t.get_tree().process_frame
