extends RefCounted

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const SECOND: StringName = &"rayon_bref_oriente"
const DEFAULT: StringName = &"pluie_d_etoiles"


func run(t: Node) -> void:
	var dir := "user://test_combat_choix_%d" % Time.get_ticks_usec()
	var arena := _open(t, dir)
	var h := arena.local_hero()
	var visit := arena.sector_version
	arena.pause_menu.open(false)
	await t.get_tree().process_frame
	var buttons: Array[Button] = arena.pause_menu._ultimate_buttons
	t.check(buttons[0].visible and buttons[1].visible and buttons[1].focus_mode == Control.FOCUS_ALL
		and buttons[1].text.contains("Rayon bref"), "Choix : deux boutons navigables dans la pause du Refuge")
	var pad_before := InputHints.using_pad
	var device_before := InputHints.last_pad
	var sony_before := InputHints.sony_pad
	var sony_known_before := InputHints._sony_known
	buttons[1].grab_focus()
	for down: bool in [true, false]:
		var pad := InputEventJoypadButton.new()
		pad.button_index = JOY_BUTTON_A
		pad.pressed = down
		pad.pressure = 1.0 if down else 0.0
		t.get_viewport().push_input(pad)
	t.check(h.ultimate_id == SECOND and buttons[1].text.begins_with("Équipé"),
		"Choix : valider le second bouton l’équipe")
	buttons[0].grab_focus()
	_press_enter(t)
	t.check(h.ultimate_id == DEFAULT, "Choix : Entrée valide le choix historique au clavier")
	buttons[1].grab_focus()
	_press_enter(t)
	InputHints.using_pad = pad_before
	InputHints.last_pad = device_before
	InputHints.sony_pad = sony_before
	InputHints._sony_known = sony_known_before
	arena.pause_menu.close()
	t.check(not arena.equip_ultimate_for_slot(h.player_slot, DEFAULT, &"mage", visit - 1)
		and not arena.equip_ultimate_for_slot(h.player_slot, &"coupe_de_precision", &"mage", visit),
		"Choix : refus d’une ancienne visite et d’un ultime incompatible")

	h.ultimate_charge = 37.5
	h.ultimate_cd.start(6.0)
	arena._take_gate(arena.gate_by_id(&"exit_a"))
	t.check(arena.encounter == &"a1" and h.ultimate_id == SECOND and h.ultimate_charge == 37.5
		and h.ultimate_cd.remaining == 6.0, "Choix : la porte conserve l’état d’ultime")
	arena.ask_equip_ultimate(DEFAULT)
	t.check(h.ultimate_id == SECOND, "Choix : modification refusée en expédition")
	await t._cleanup(arena)

	arena = _open(t, dir)
	h = arena.local_hero()
	t.check(arena.encounter == &"a1" and h.ultimate_id == SECOND and h.ultimate_charge == 37.5
		and h.ultimate_cd.remaining == 6.0, "Choix : reprise disque de l’identifiant, de la jauge et de la recharge")
	var legacy := arena.hero_snapshot(h)
	legacy.erase("ultimate")
	arena.apply_hero_snapshot(h, legacy)
	t.check(h.ultimate_id == DEFAULT and h.ultimate_charge == 0.0 and h.ultimate_cd.remaining == 6.0,
		"Choix : ancienne reprise avec recharge historique et ultime par défaut")
	legacy["ultimate"] = {"id": "inconnu", "charge": 18.0, "remaining": 3.0}
	arena.apply_hero_snapshot(h, legacy)
	t.check(h.ultimate_id == DEFAULT and h.ultimate_charge == 18.0 and h.ultimate_cd.remaining == 3.0,
		"Choix : identifiant inconnu avec les valeurs de combat sauvegardées")
	await t._cleanup(arena)
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
	await t.get_tree().create_timer(0.2).timeout


func _press_enter(t: Node) -> void:
	for down: bool in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = KEY_ENTER
		key.pressed = down
		t.get_viewport().push_input(key)


func _open(t: Node, dir: String) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.net_config = {"save_dir": dir, "hero": &"mage", "recovery": "resume", "net_test": true}
	(arena.get_node("Hero") as Hero).use_device_input = false
	t.add_child(arena)
	return arena
