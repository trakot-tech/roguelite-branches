extends RefCounted

const ARENA := preload("res://scenes/arena/test_arena.tscn")

var t: Node


func run(runner: Node) -> void:
	t = runner
	var sounds := Sfx.played.duplicate()
	var corpses := Servant.corpses.duplicate()
	var error := SaveStore.last_error
	var warning := SaveStore.last_warning
	var builds := ReachSim.builds
	var tree := t.get_tree()
	var auto_quit := tree.auto_accept_quit
	var paused := tree.paused
	var dir := "user://test_gen_visible_lot3_%d" % Time.get_ticks_usec()
	await _check_cretes(dir)
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
	Sfx.played = sounds
	Servant.corpses.assign(corpses)
	SaveStore.last_error = error
	SaveStore.last_warning = warning
	ReachSim.builds = builds
	tree.auto_accept_quit = auto_quit
	tree.paused = paused


func _open(dir: String) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = true
	arena.net_config = {"save_dir": dir, "hero": &"sabreur", "recovery": "resume", "net_test": true}
	var hero := arena.get_node_or_null("Hero") as Hero
	if is_instance_valid(hero):
		hero.use_device_input = false
	t.add_child(arena)
	return arena


func _check_cretes(dir: String) -> void:
	t.check(SaveStore.write(SaveStore.world_path(dir), "monde", {"world": {"world_seed": 2}}),
		"Lot 3 : graine des Crêtes enregistrée")
	var arena := _open(dir)
	var expedition := arena.world.expeditions_started
	if _cross(arena, &"exit_b", BiomeLayout.CRETES_ENTRY) and _go(arena, BiomeLayout.CRETES_RAMPARTS) 			and _go(arena, BiomeLayout.CRETES_CAVE):
		t.check(not _revealed(arena), "Lot 3 : liaison masquée avant de vaincre le gardien")
		var guardian := _guardian(arena)
		t.check(is_instance_valid(guardian), "Lot 3 : le gardien est présent")
		if is_instance_valid(guardian):
			guardian._die()
			t.check(_revealed(arena) and not arena.can_travel_world_map(BiomeLayout.PUITS),
				"Lot 3 : liaison révélée dans la cave et départ encore fermé")
		if _go(arena, BiomeLayout.CRETES_RAMPARTS):
			await t._cleanup(arena)
			arena = _open(dir)
			t.check(arena.encounter == BiomeLayout.CRETES_RAMPARTS and not arena.recovered_from.is_empty()
				and _revealed(arena) and arena.public_cretes_enabled(),
				"Lot 3 : reprise au seuil après la cave, liaison conservée")
			if _go(arena, BiomeLayout.CRETES_CAVE):
				t.check(not is_instance_valid(_guardian(arena)), "Lot 3 : le gardien vaincu ne revient pas")
				if _go(arena, BiomeLayout.CRETES_RAMPARTS):
					arena = await _check_corniche_and_exit(arena, dir, expedition)
	await t._cleanup(arena)


func _check_corniche_and_exit(arena: TestArena, dir: String, expedition: int) -> TestArena:
	if not (_go(arena, BiomeLayout.CRETES_PASSAGE) and _go(arena, BiomeLayout.CRETES_BOSS)
			and _go(arena, BiomeLayout.CRETES_PASSAGE) and _go(arena, BiomeLayout.CRETES_RAMPARTS)
			and _go(arena, BiomeLayout.CRETES_PASSAGE) and _go(arena, BiomeLayout.CRETES_BOSS)):
		return arena
	var gate := arena.gate_by_id(BiomeLayout.CRETES_EXIT)
	t.check(is_instance_valid(gate) and not gate.is_open, "Lot 3 : le Souverain verrouille la sortie")
	if not _defeat_boss(arena) or not _go(arena, BiomeLayout.CRETES_EXIT):
		return arena
	await t._cleanup(arena)
	arena = _open(dir)
	t.check(arena.encounter == BiomeLayout.CRETES_EXIT and not arena.recovered_from.is_empty()
		and arena.can_travel_world_map(BiomeLayout.PUITS) and arena.can_travel_world_map(BiomeLayout.FORET),
		"Lot 3 : reprise après le Souverain, les Puits et la Forêt sont ouverts")
	var menu := arena.pause_menu
	menu.open(false)
	menu._show_world_map()
	var choices := menu._world_map._choices.get_children()
	var secret_button: Button
	for choice: Button in choices:
		if choice.text.contains("route secrète"):
			secret_button = choice
			break
	t.check(choices.size() == 2 and is_instance_valid(secret_button),
		"Lot 3 : carte publique, liaison secrète des Puits et départ pour la Forêt")
	if not is_instance_valid(secret_button):
		menu.close()
		return arena
	secret_button.pressed.emit()
	t.check(arena.encounter == BiomeLayout.ENTRY and arena.world.expeditions_started == expedition,
		"Lot 3 : le bouton mène aux Puits dans la même expédition")
	if arena.encounter == BiomeLayout.ENTRY and _cross(arena, &"puits_passage", BiomeLayout.CACHOT) 			and _cross(arena, &"puits_passage", BiomeLayout.DESCENTE):
		arena.load_sector(BiomeLayout.BOSS, "arrival")
		if _defeat_boss(arena) and _cross(arena, &"puits_passage", BiomeLayout.EXIT):
			t.check(arena.run.get("completed_biomes", []) == [String(BiomeLayout.CRETES)]
				and not arena.travel_world_map(BiomeLayout.CRETES),
				"Lot 3 : la sortie des Puits refuse des Crêtes déjà franchies")
	return arena


func _defeat_boss(arena: TestArena) -> bool:
	var enemy := arena.tier_boss
	t.check(is_instance_valid(enemy), "Lot 3 : boss présent dans %s" % arena.encounter)
	if not is_instance_valid(enemy):
		return false
	enemy._die()
	return true


func _revealed(arena: TestArena) -> bool:
	for edge: Dictionary in WorldGraph.visible_routes(BiomeLayout.CRETES, arena.world_map_context()):
		if edge.get("type", &"") == WorldGraph.SECRET:
			return true
	return false


func _guardian(arena: TestArena) -> Beast:
	for actor: Node in arena.actors.get_children():
		if is_instance_valid(actor) and actor is Beast and actor.species == &"mini_boss_puits" and actor.is_alive():
			return actor as Beast
	return null


func _go(arena: TestArena, destination: StringName) -> bool:
	return _cross(arena, destination, destination)


func _cross(arena: TestArena, id: StringName, destination: StringName) -> bool:
	var gate := arena.gate_by_id(id)
	var before := arena.sector_version
	if is_instance_valid(gate) and gate.is_open:
		arena.hero.global_position = RunGraph.gate_foot(gate.data)
		arena._process_gates(SectorGate.HOLD_TIME)
	var arrived: bool = arena.encounter == destination and arena.sector_version == before + 1
	t.check(arrived, "Lot 3 : seuil vers %s" % destination)
	return arrived
