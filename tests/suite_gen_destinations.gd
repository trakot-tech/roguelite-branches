extends RefCounted

const ARENA := preload("res://scenes/arena/test_arena.tscn")

const FINAL := WorldGraph.FINAL_ID

var t: Node


func run(runner: Node) -> void:
	t = runner
	var sounds := Sfx.played.duplicate()
	var corpses := Servant.corpses.duplicate()
	var save_error := SaveStore.last_error
	var save_warning := SaveStore.last_warning
	var builds := ReachSim.builds
	var tree := runner.get_tree()
	var auto_quit := tree.auto_accept_quit
	var paused := tree.paused
	_check_graph()
	var published := _arena("", false)
	published.pause_menu.open(false)
	t.check(not published.can_view_world_map() and published.pause_menu._btn_world_map == null,
		"Destinations : la pause publiée ne propose pas la carte mondiale")
	await t._cleanup(published)
	await _check_travel()
	Sfx.played = sounds
	Servant.corpses.assign(corpses)
	SaveStore.last_error = save_error
	SaveStore.last_warning = save_warning
	ReachSim.builds = builds
	tree.auto_accept_quit = auto_quit
	tree.paused = paused


func _check_graph() -> void:
	var context := {"biome_id": BiomeLayout.PUITS}
	# Les Puits Cloisons sont désormais sans boss. Le graphe peut proposer
	# les suites, mais l'arène exige toujours le passage au vrai seuil.
	t.check(WorldGraph.visible_routes(BiomeLayout.PUITS, context).size() == 2
		and not WorldGraph.has_boss(BiomeLayout.PUITS)
		and WorldGraph.can_travel(BiomeLayout.PUITS, BiomeLayout.CRETES, context, true)
		and WorldGraph.can_travel(BiomeLayout.PUITS, BiomeLayout.FORET, context, true)
		and not WorldGraph.can_travel(BiomeLayout.PUITS, FINAL, context, true),
		"Destinations : Puits sans boss, suites normales, aucune liaison directe au final")
	context["defeated_boss_id"] = &"boss_geolier"
	t.check(WorldGraph.can_travel(BiomeLayout.PUITS, BiomeLayout.CRETES, context, true)
		and WorldGraph.can_travel(BiomeLayout.PUITS, BiomeLayout.FORET, context, true)
		and WorldGraph.can_travel(BiomeLayout.PUITS, BiomeLayout.CRETES, context)
		and WorldGraph.can_travel(BiomeLayout.PUITS, BiomeLayout.FORET, context)
		and not WorldGraph.can_travel(BiomeLayout.PUITS, BiomeLayout.FORET, context, false, true, false),
		"Destinations : deux suites normales après le Geôlier, selon la version de l’expédition")
	context["biome_id"] = BiomeLayout.CRETES
	t.check(not WorldGraph.can_travel(BiomeLayout.CRETES, BiomeLayout.FORET, context, true),
		"Destinations : une victoire des Puits ne valide pas les Crêtes")
	context["defeated_boss_id"] = 1
	t.check(WorldGraph.exits_after(BiomeLayout.CRETES, context).is_empty(),
		"Destinations : une victoire mal typée est refusée")
	for start: StringName in WorldGraph.starts():
		t.check(_all_normal_paths_end(start, []),
			"Destinations : tous les choix normaux depuis %s convergent vers le final" % start)


func _all_normal_paths_end(current: StringName, completed: Array) -> bool:
	if current == FINAL:
		return true
	if String(current) in completed or not WorldGraph.starts().has(current):
		return false
	var context := {"biome_id": current, "defeated_boss_id": WorldGraph.biome(current)["boss_id"],
		"completed_biomes": completed}
	var exits := WorldGraph.exits_after(current, context)
	if exits.is_empty():
		return false
	for edge: Dictionary in exits:
		if edge["type"] != WorldGraph.NORMAL or not _all_normal_paths_end(edge["to"], completed + [String(current)]):
			return false
	return true


func _arena(dir: String, rooms: bool) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = rooms
	arena.experimental_biomes = rooms
	arena.net_config = {"save_dir": dir, "hero": &"sabreur", "recovery": "resume", "net_test": true}
	var h := arena.get_node_or_null("Hero") as Hero
	if h != null:
		h.use_device_input = false
	t.add_child(arena)
	return arena


func _check_travel() -> void:
	var dir := "user://test_gen_destinations_%d_salles" % Time.get_ticks_usec()
	var arena := _arena(dir, true)
	var expedition: int = arena.world.expeditions_started
	var menu := arena.pause_menu
	menu.open(false)
	if menu._btn_world_map != null:
		menu._btn_world_map.pressed.emit()
	t.check(menu._world_map_is_open() and menu._world_map._choices.get_child_count() == 0,
		"Destinations : la pause au Refuge ouvre la carte avant le premier seuil")
	menu._on_a()
	t.check(menu.visible and menu.on_main_page() and menu._btn_world_map != null and menu._btn_world_map.has_focus(),
		"Destinations : Retour rétablit la pause et le focus du bouton de carte")
	menu.close()
	if _cross(arena, &"exit_b", BiomeLayout.CRETES_ENTRY) and _cross(arena, BiomeLayout.CRETES_RAMPARTS, BiomeLayout.CRETES_RAMPARTS) \
			and _cross(arena, BiomeLayout.CRETES_PASSAGE, BiomeLayout.CRETES_PASSAGE) and _cross(arena, BiomeLayout.CRETES_BOSS, BiomeLayout.CRETES_BOSS):
		var before := arena.sector_version
		t.check(not arena.travel_world_map(BiomeLayout.FORET) and arena.sector_version == before,
			"Destinations : aucun départ avant la victoire régionale")
		var sovereign := arena.tier_boss
		t.check(sovereign != null, "Destinations : le Souverain est présent")
		if sovereign != null:
			sovereign._die()
		if _cross(arena, BiomeLayout.CRETES_EXIT, BiomeLayout.CRETES_EXIT):
			t.check(not arena.travel_world_map(FINAL) and arena.encounter == BiomeLayout.CRETES_EXIT,
				"Destinations : le final reste verrouillé après une seule victoire")
			var h := arena.local_hero()
			t.check(h != null, "Destinations : le héros est présent à la sortie")
			if h != null:
				h.health.hp = 37
			arena.run["biome_gold"] = 15
			menu.open(false)
			if menu._btn_world_map != null:
				menu._btn_world_map.pressed.emit()
			var choice: Button
			if menu._world_map_is_open() and menu._world_map._choices.get_child_count() == 1:
				choice = menu._world_map._choices.get_child(0) as Button
			t.check(choice != null and choice.text.contains("Forêt"),
				"Destinations : seule la Forêt est proposée depuis la sortie des Crêtes")
			if choice != null:
				choice.pressed.emit()
				var arrival := arena.local_hero()
				t.check(arena.encounter == BiomeLayout.FORET_ENTRY and not menu.visible and arrival != null
					and arrival.health.hp == 37 and arena.run.get("biome_gold") is int and arena.run["biome_gold"] == 15
					and arena.world.expeditions_started == expedition and arena.world.expedition_log.is_empty(),
					"Destinations : la carte mène en Forêt dans la même expédition avec les PV et l’or")
				var snapshot := SaveStore.read(SaveStore.recovery_path(dir), "reprise")
				t.check(arena.recovery_problem(snapshot).is_empty(), "Destinations : le nouveau point d’entrée est valide")
				if snapshot.get("run") is Dictionary:
					snapshot["run"]["completed_biomes"] = [5]
					t.check(not arena.recovery_problem(snapshot).is_empty(),
						"Destinations : l’historique de reprise mal typé est refusé")
				await t._cleanup(arena)
				arena = _arena(dir, true)
				_check_resumed_forest(arena)
	await t._cleanup(arena)
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)


func _check_resumed_forest(arena: TestArena) -> void:
	var completed: Variant = arena.run.get("completed_biomes")
	t.check(arena.encounter == BiomeLayout.FORET_ENTRY and completed is Array and completed == [String(BiomeLayout.CRETES)]
		and not arena.run.has("biome_boss_defeated") and not arena.travel_world_map(BiomeLayout.CRETES),
		"Destinations : la reprise conserve le trajet et repart avant le boss de la Forêt")
	if not _cross(arena, BiomeLayout.FORET_ROOTS, BiomeLayout.FORET_ROOTS) or not _cross(arena, BiomeLayout.FORET_PASSAGE, BiomeLayout.FORET_PASSAGE) \
			or not _cross(arena, BiomeLayout.FORET_BOSS, BiomeLayout.FORET_BOSS):
		return
	var spirit := arena.tier_boss
	t.check(spirit != null, "Destinations : l’Esprit est présent après reprise")
	if spirit != null:
		spirit._die()
	if not _cross(arena, BiomeLayout.FORET_EXIT, BiomeLayout.FORET_EXIT):
		return
	var exits := WorldGraph.exits_after(BiomeLayout.FORET, arena.world_map_context())
	t.check(exits.size() == 1 and exits[0]["to"] == FINAL and not arena.travel_world_map(BiomeLayout.CRETES),
		"Destinations : après les deux boss, seule la Retenue reste au graphe, pas de retour aux Crêtes")
	var final_context := arena.world_map_context()
	final_context[WorldGraph.FINAL_ACCESS] = true
	t.check(WorldGraph.can_travel(BiomeLayout.FORET, FINAL, final_context, true),
		"Destinations : Retenue autorisée après les deux boss lorsque le final est actif")
	if _cross(arena, &"retour_refuge", SectorDefs.START):
		var log_entries := arena.world.expedition_log
		t.check(log_entries.size() == 1 and log_entries[0]["outcome"] == "fin_contenu"
			and arena.world.expeditions_completed == 0 and not arena.run.has("completed_biomes"),
			"Destinations : le Refuge clôt une seule expédition et remet son trajet à zéro")


func _cross(arena: TestArena, id: StringName, destination: StringName) -> bool:
	var gate := arena.gate_by_id(id)
	var h := arena.local_hero()
	if gate == null or h == null or not gate.is_open:
		t.check(false, "Destinations : seuil ouvert vers %s" % destination)
		return false
	var before := arena.sector_version
	h.global_position = RunGraph.gate_foot(gate.data)
	arena._process_gates(SectorGate.HOLD_TIME)
	var arrived := arena.encounter == destination and arena.sector_version == before + 1
	t.check(arrived, "Destinations : passage réel vers %s" % destination)
	return arrived
