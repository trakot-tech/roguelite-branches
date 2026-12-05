extends RefCounted

const ARENA := preload("res://scenes/arena/test_arena.tscn")


var t: Node


func run(runner: Node) -> void:
	t = runner
	var sounds := Sfx.played.duplicate()
	var corpses := Servant.corpses.duplicate()
	var save_error := SaveStore.last_error
	var save_warning := SaveStore.last_warning
	var builds := ReachSim.builds
	var tree := runner.get_tree()
	var paused := tree.paused
	var dir := "user://test_gen_route_secrete_%d_salles" % Time.get_ticks_usec()
	_check_graph()
	await _check_encounter(dir)
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
	Sfx.played = sounds
	Servant.corpses.assign(corpses)
	SaveStore.last_error = save_error
	SaveStore.last_warning = save_warning
	ReachSim.builds = builds
	tree.paused = paused


func _check_graph() -> void:
	var context := {"biome_id": BiomeLayout.CRETES, "defeated_boss_id": &"boss_souverain"}
	for invalid: Variant in [[], [&"mini_boss_puits", 17], 17]:
		context[WorldGraph.SECRET_VICTORIES] = invalid
		t.check(not _revealed(context) and not WorldGraph.can_travel(BiomeLayout.CRETES, BiomeLayout.PUITS, context, true)
			and WorldGraph.can_travel(BiomeLayout.CRETES, BiomeLayout.FORET, context, true),
			"Route secrète : une victoire absente, étrangère ou mal typée laisse la Forêt seule praticable")
	context[WorldGraph.SECRET_VICTORIES] = [WorldGraph.CRETES_SECRET_BOSS]
	t.check(_revealed(context) and WorldGraph.can_travel(BiomeLayout.CRETES, BiomeLayout.PUITS, context, true)
		and WorldGraph.can_travel(BiomeLayout.CRETES, BiomeLayout.FORET, context, true)
		and not WorldGraph.can_travel(BiomeLayout.CRETES, BiomeLayout.PUITS, context),
		"Route secrète : le bon boss ajoute les Puits dans le mode expérimental")
	context["completed_biomes"] = [String(BiomeLayout.PUITS)]
	t.check(not WorldGraph.can_travel(BiomeLayout.CRETES, BiomeLayout.PUITS, context, true)
		and WorldGraph.can_travel(BiomeLayout.CRETES, BiomeLayout.FORET, context, true),
		"Route secrète : le trajet interdit de revisiter les Puits")


func _arena(dir: String) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = true
	arena.experimental_biomes = true
	arena.net_config = {"save_dir": dir, "hero": &"sabreur", "recovery": "resume", "net_test": true}
	var h := arena.get_node_or_null("Hero") as Hero
	if h != null:
		h.use_device_input = false
	t.add_child(arena)
	return arena


func _check_encounter(dir: String) -> void:
	var arena := _arena(dir)
	var profile := arena.profile
	if profile == null or not profile.record_soul(BiomeLayout.PUITS, &"mini_boss_puits") or not arena._save_profile():
		t.check(false, "Route secrète : création d’un profil avec l’âme permanente du Ferrailleur")
		await t._cleanup(arena)
		return
	if not _cross(arena, &"exit_b", BiomeLayout.CRETES_ENTRY) or not _cross(arena, BiomeLayout.CRETES_RAMPARTS, BiomeLayout.CRETES_RAMPARTS) \
			or not _cross(arena, BiomeLayout.CRETES_CAVE, BiomeLayout.CRETES_CAVE):
		await t._cleanup(arena)
		return
	var guardian := _guardian(arena)
	t.check(guardian != null and not _revealed(arena.world_map_context()) and profile.souls_count() == 1,
		"Route secrète : le gardien vivant et l’âme permanente laissent la liaison masquée")
	if guardian == null:
		await t._cleanup(arena)
		return
	guardian._die()
	t.check(_revealed(arena.world_map_context()) and not arena.travel_world_map(BiomeLayout.PUITS)
		and WorldGraph.exits_after(BiomeLayout.CRETES, arena.world_map_context()).is_empty() and profile.souls_count() == 1,
		"Route secrète : la victoire révèle la liaison avant le Souverain, sans donner d’âme")
	if not _cross(arena, BiomeLayout.CRETES_RAMPARTS, BiomeLayout.CRETES_RAMPARTS):
		await t._cleanup(arena)
		return
	var snapshot := SaveStore.read(SaveStore.recovery_path(dir), "reprise")
	var saved_run: Variant = snapshot.get("run")
	var has_victory := saved_run is Dictionary and WorldGraph.has_secret_victory(saved_run, WorldGraph.CRETES_SECRET_BOSS)
	t.check(has_victory, "Route secrète : la victoire figure au point d’entrée suivant")
	if has_victory:
		saved_run.erase(WorldGraph.SECRET_VICTORIES)
		t.check(arena.recovery_problem(snapshot).is_empty(),
			"Route secrète : ce point d’entrée reste lisible au format des anciennes reprises")
	await t._cleanup(arena)
	arena = _arena(dir)
	t.check(arena.encounter == BiomeLayout.CRETES_RAMPARTS and _revealed(arena.world_map_context()),
		"Route secrète : le passage du seuil enregistre la victoire pour la reprise")
	if _cross(arena, BiomeLayout.CRETES_CAVE, BiomeLayout.CRETES_CAVE):
		t.check(_guardian(arena) == null, "Route secrète : le gardien vaincu ne revient pas après reprise")
		if _cross(arena, BiomeLayout.CRETES_RAMPARTS, BiomeLayout.CRETES_RAMPARTS):
			_check_departure(arena)
	await t._cleanup(arena)


func _check_departure(arena: TestArena) -> void:
	if not _cross(arena, BiomeLayout.CRETES_PASSAGE, BiomeLayout.CRETES_PASSAGE) or not _cross(arena, BiomeLayout.CRETES_BOSS, BiomeLayout.CRETES_BOSS):
		return
	var sovereign := arena.tier_boss
	t.check(sovereign != null, "Route secrète : le Souverain garde toujours la sortie")
	if sovereign == null:
		return
	sovereign._die()
	if not _cross(arena, BiomeLayout.CRETES_EXIT, BiomeLayout.CRETES_EXIT):
		return
	var victories: Variant = arena.run.get(WorldGraph.SECRET_VICTORIES)
	arena.run.erase(WorldGraph.SECRET_VICTORIES)
	t.check(not arena.travel_world_map(BiomeLayout.PUITS) and arena.encounter == BiomeLayout.CRETES_EXIT
		and arena.can_travel_world_map(BiomeLayout.FORET),
		"Route secrète : à la sortie, le Souverain seul ouvre la route normale")
	if victories is Array:
		arena.run[WorldGraph.SECRET_VICTORIES] = victories
	var menu := arena.pause_menu
	if menu == null:
		t.check(false, "Route secrète : pause disponible")
		return
	menu.open(false)
	if menu._btn_world_map != null:
		menu._btn_world_map.pressed.emit()
	var secret_choice: Button
	var normal_choice: Button
	if menu._world_map_is_open():
		for button: Button in menu._world_map._choices.get_children():
			if button.text.contains("Puits") and button.text.contains("route secrète"):
				secret_choice = button
			elif button.text.contains("Forêt"):
				normal_choice = button
	t.check(secret_choice != null and normal_choice != null,
		"Route secrète : la carte de sortie propose les Puits et la suite normale vers la Forêt")
	if secret_choice != null:
		var expedition := arena.world.expeditions_started
		secret_choice.pressed.emit()
		t.check(arena.encounter == BiomeLayout.ENTRY and arena.world.expeditions_started == expedition,
			"Route secrète : le bouton mène aux Puits dans la même expédition")
	if menu.visible:
		menu.close()


func _revealed(context: Dictionary) -> bool:
	for edge: Dictionary in WorldGraph.visible_routes(BiomeLayout.CRETES, context):
		if edge["type"] == WorldGraph.SECRET and edge["to"] == BiomeLayout.PUITS:
			return true
	return false


func _guardian(arena: TestArena) -> Beast:
	for actor: Node in arena.actors.get_children():
		var beast := actor as Beast
		if beast != null and beast.species == &"mini_boss_puits":
			return beast
	return null


func _cross(arena: TestArena, id: StringName, destination: StringName) -> bool:
	var gate := arena.gate_by_id(id)
	var h := arena.local_hero()
	var before := arena.sector_version
	if gate != null and gate.is_open and h != null:
		h.global_position = RunGraph.gate_foot(gate.data)
		arena._process_gates(SectorGate.HOLD_TIME)
	var arrived := arena.encounter == destination and arena.sector_version == before + 1
	t.check(arrived, "Route secrète : passage vers %s" % destination)
	return arrived
