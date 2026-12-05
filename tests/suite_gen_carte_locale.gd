extends RefCounted

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const ENTRY: StringName = BiomeLayout.ENTRY
const CACHOT: StringName = BiomeLayout.CACHOT
const RESERVE: StringName = BiomeLayout.RESERVE
const BOSS: StringName = BiomeLayout.BOSS

var t: Node


func run(runner: Node) -> void:
	t = runner
	var bestiary_was := Bestiary.enabled
	var error_was := SaveStore.last_error
	var warning_was := SaveStore.last_warning
	var hints_were := [InputHints.using_pad, InputHints.last_pad, InputHints.sony_pad, InputHints._sony_known]
	var sounds_were := Sfx.played.duplicate()
	var rumble_was := [Rumble._device, Rumble._strength, Rumble._until_ms]
	var rumble_log_was: Variant = Rumble.test_log
	Rumble.test_log = []
	Bestiary.enabled = true
	_reveal_rules()
	await _experiment()
	Bestiary.enabled = bestiary_was
	SaveStore.last_error = error_was
	SaveStore.last_warning = warning_was
	InputHints.using_pad = hints_were[0]
	InputHints.last_pad = hints_were[1]
	InputHints.sony_pad = hints_were[2]
	InputHints._sony_known = hints_were[3]
	Sfx.played = sounds_were
	Rumble._device = rumble_was[0]
	Rumble._strength = rumble_was[1]
	Rumble._until_ms = rumble_was[2]
	Rumble.test_log = rumble_log_was


func _reveal_rules() -> void:
	var plan := BiomeLayout.build_puits({}, true)
	var secret := &"puits_secret_test"
	plan["rooms"][secret] = &"secret"
	plan["connections"].append([CACHOT, secret])
	var run_state := {"rooms_visited": {String(CACHOT): true, String(RESERVE): true, String(BOSS): true}}
	var closed := BiomeMap.revealed(plan, run_state, BOSS)
	t.check(closed["rooms"] == [CACHOT, BOSS, RESERVE] and closed["connections"] == [[CACHOT, RESERVE]],
		"Carte locale : ni salle secrète non visitée, ni liaison secrète, ni raccourci verrouillé")
	run_state[BiomeRoomState.SHORTCUT_FIELD] = true
	var opened := BiomeMap.revealed(plan, run_state, RESERVE)
	t.check(opened["current"] == RESERVE and opened["connections"] == [[CACHOT, RESERVE], [BOSS, RESERVE]],
		"Carte locale : ouverture du raccourci entre les deux salles déjà connues")
	var legacy := BiomeMap.revealed(BiomeLayout.build_puits(), {}, CACHOT)
	t.check(legacy == {"current": CACHOT, "rooms": [CACHOT], "connections": []},
		"Carte locale : une reprise ancienne sans visites affiche sa salle courante seule")


func _arena(dir: String, enabled: bool) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = enabled
	arena.net_config = {"save_dir": dir, "hero": &"sabreur", "recovery": "resume", "net_test": true}
	(arena.get_node("Hero") as Hero).use_device_input = false
	t.add_child(arena)
	return arena


func _experiment() -> void:
	var dir := "user://test_gen_carte_locale_%d" % Time.get_ticks_usec()
	var original := _arena("", false)
	original.toggle_pause()
	t.check(original.pause_menu._btn_map == null and original.biome_map_chart().is_empty()
		and original.gate_by_id(&"exit_a") != null and original.gate_by_id(&"exit_a").data["to"] == &"a1",
		"Carte locale : aucune entrée de carte dans la pause de l’essai publié")
	original.pause_menu.close()
	await t._cleanup(original)

	var arena := _arena(dir, true)
	arena.run["puits_descent"] = SectorBuilder.puits_descent_fallback()["gen"]
	t.check(arena.biome_map_chart().is_empty(), "Carte locale : aucune carte au Refuge")
	if _cross(arena, &"exit_a", ENTRY):
		t.check(arena.biome_map_chart() == {"current": ENTRY, "rooms": [ENTRY], "connections": []},
			"Carte locale : entrée seule, malgré la porte ouverte vers le Cachot")
		if _cross(arena, &"puits_passage", CACHOT):
			t.check(arena.biome_map_chart() == {"current": CACHOT, "rooms": [ENTRY, CACHOT],
				"connections": [[ENTRY, CACHOT]]}, "Carte locale : la traversée révèle le Cachot et sa liaison")
			if _cross(arena, &"puits_detour", RESERVE):
				var chart := arena.biome_map_chart()
				t.check(chart == {"current": RESERVE, "rooms": [ENTRY, CACHOT, RESERVE],
					"connections": [[ENTRY, CACHOT], [CACHOT, RESERVE]]},
					"Carte locale : la Réserve apparaît à l’arrivée et conserve l’axe exploré")
				await _controls(arena, false)
				await t._cleanup(arena)
				arena = _arena(dir, true)
				t.check(arena.recovered_from.get("sector") == RESERVE and arena.biome_map_chart() == chart,
					"Carte locale : le vrai fichier de reprise restitue la salle, les visites et les liaisons")
				await _controls(arena, true)
	await t._cleanup(arena)
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)


func _cross(arena: TestArena, id: StringName, target: StringName) -> bool:
	var gate := arena.gate_by_id(id)
	if gate != null and gate.is_open and gate.data["to"] == target:
		arena.hero.global_position = RunGraph.gate_foot(gate.data)
		arena._process_gates(SectorGate.HOLD_TIME)
	var arrived := arena.encounter == target
	t.check(arrived, "Carte locale : traversée effective vers %s" % target)
	return arrived


func _controls(arena: TestArena, pad: bool) -> void:
	var menu := arena.pause_menu
	var device := "manette" if pad else "clavier"
	var viewport := arena.get_viewport()
	_press(viewport, pad, JOY_BUTTON_START if pad else KEY_ESCAPE)
	await arena.get_tree().process_frame
	await arena.get_tree().process_frame
	t.check(menu.visible and menu.on_main_page() and menu._btn_a.has_focus()
		and menu._btn_map != null and menu._btn_map.is_visible_in_tree(),
		"Carte locale (%s) : Pause donne accès au bouton Carte locale" % device)
	_press(viewport, pad, JOY_BUTTON_DPAD_DOWN if pad else KEY_DOWN)
	t.check(menu._btn_map != null and menu._btn_map.has_focus(),
		"Carte locale (%s) : la navigation descend de Reprendre vers Carte locale" % device)
	_press(viewport, pad, JOY_BUTTON_A if pad else KEY_ENTER)
	t.check(menu._map_is_open() and menu._biome_map.is_visible_in_tree()
		and menu._biome_map.chart == arena.biome_map_chart() and not arena.hero.can_process(),
		"Carte locale (%s) : valider affiche la carte et garde les combats en pause" % device)
	_press(viewport, pad, JOY_BUTTON_B if pad else KEY_ESCAPE)
	t.check(menu.visible and menu.on_main_page() and menu._btn_map != null and menu._btn_map.has_focus()
		and arena.get_tree().paused, "Carte locale (%s) : retour à la pause et au bouton de la carte" % device)
	_press(viewport, pad, JOY_BUTTON_START if pad else KEY_ESCAPE)
	t.check(not menu.visible and arena.hero.can_process(),
		"Carte locale (%s) : quitter la pause restaure la simulation" % device)
	if menu.visible:
		menu.close()


func _press(viewport: Viewport, pad: bool, code: int) -> void:
	var event: InputEvent
	if pad:
		var button := InputEventJoypadButton.new()
		button.button_index = code as JoyButton
		event = button
	else:
		var key := InputEventKey.new()
		key.keycode = code as Key
		key.physical_keycode = code as Key
		event = key
	event.set("pressed", true)
	if event is InputEventJoypadButton:
		event.pressure = 1.0
	viewport.push_input(event)
	var release := event.duplicate() as InputEvent
	release.set("pressed", false)
	if release is InputEventJoypadButton:
		release.pressure = 0.0
	viewport.push_input(release)
