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
	var dir := "user://test_gen_visible_lot4_%d" % Time.get_ticks_usec()
	_check_arrivals()
	await _check_forest(dir)
	await _check_old_recovery(dir + "_ancienne")
	for folder: String in [dir, dir + "_ancienne"]:
		for file: String in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(folder.path_join(file))
		DirAccess.remove_absolute(folder)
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


func _check_arrivals() -> void:
	var hero := Hero.new()
	var gate := SectorGate.new()
	for plan: Dictionary in [BiomeLayout.build_foret(20), BiomeLayout.build_foret(21),
			BiomeLayout.build_foret(20, [])]:
		for room_id: StringName in plan["rooms"]:
			var room := BiomeLayout.regional_room_def(room_id, plan)
			var entries: Dictionary = room.get("entries", {})
			var gates: Array = room.get("gates", [])
			t.check(not entries.is_empty() and not gates.is_empty(),
				"Forêt : arrivées et seuils présents dans %s (variante %d)" % [room_id, plan["passage"]])
			for entry: String in entries:
				hero.position = entries[entry]
				for gate_data: Dictionary in gates:
					gate.setup(gate_data)
					t.check(hero.position.is_finite() and not gate.contains(hero),
						"Forêt : arrivée %s hors du seuil %s dans %s (variante %d)"
						% [entry, gate.id(), room_id, plan["passage"]])
	gate.free()
	hero.free()


func _check_forest(dir: String) -> void:
	t.check(SaveStore.write(SaveStore.world_path(dir), "monde", {"world": {"world_seed": 2}}),
		"Lot 4 : graine de la Forêt enregistrée")
	var arena := _open(dir)
	t.check(arena.public_foret_enabled() and not arena.experimental_biomes,
		"Lot 4 : Forêt ouverte en solo normal")
	if _check_robot_gate(arena) and _check_root_travel(arena):
		var path := SaveStore.recovery_path(dir)
		var pin: Dictionary = SaveStore.read(path, "reprise").get("biome_layout", {})
		await t._cleanup(arena)
		arena = _open(dir)
		t.check(not arena.recovered_from.is_empty() and arena.public_foret_enabled()
			and _at_roots(arena, BiomeLayout.FORET_ENTRY)
			and arena.hero.global_position == pin.get("arrival", Vector2.INF)
			and arena.biome_teleport_destination() == BiomeLayout.FORET_GLADE,
			"Lot 4 : reprise aux racines de la lisière avec la clairière mémorisée")
		arena = await _check_gallery_and_exit(arena, dir)
	await t._cleanup(arena)


func _check_robot_gate(arena: TestArena) -> bool:
	var smoke := FumeeExport.new()
	smoke.arena = arena
	smoke.puits = {"foret": true, "detour": true}
	smoke._begin_route(arena.local_hero())
	var gate := arena.gate_by_id(&"exit_b")
	t.check(is_instance_valid(gate) and gate.is_open, "Lot 4 : les Crêtes restent un départ possible")
	if is_instance_valid(gate) and gate.is_open:
		arena.hero.global_position = RunGraph.gate_foot(gate.data)
		arena._process_gates(SectorGate.HOLD_TIME)
		t.check(arena.encounter == SectorDefs.START and is_instance_valid(gate) and gate.hold == 0.0,
			"Lot 4 : le robot visant la Forêt ne peut pas déclencher le seuil des Crêtes")
	var reached := _cross(arena, smoke._bot.nav_gate, BiomeLayout.FORET_ENTRY)
	arena.smoke_gate_filter = Callable()
	smoke._bot.free()
	smoke.free()
	return reached


func _check_root_travel(arena: TestArena) -> bool:
	t.check(arena.biome_teleport_stations() == [BiomeLayout.FORET_ENTRY]
		and not arena.teleport_in_biome(BiomeLayout.FORET_GLADE),
		"Lot 4 : les racines exigent la découverte des deux salles")
	if not (_go(arena, BiomeLayout.FORET_ROOTS) and _go(arena, BiomeLayout.FORET_GLADE)):
		return false
	var guardian := arena.biome_miniboss
	t.check(is_instance_valid(guardian), "Lot 4 : le gardien est présent à la première visite de la clairière")
	if not is_instance_valid(guardian):
		return false
	guardian._die()
	arena.hero.health.hp -= 1
	var hp := arena.hero.health.hp
	var menu := arena.pause_menu
	menu.open(false)
	menu._show_biome_map()
	var button := menu._btn_teleport
	t.check(is_instance_valid(button) and button.visible and button.text.contains("racines"),
		"Lot 4 : commande de voyage par les racines dans la carte locale")
	if is_instance_valid(button) and button.visible:
		button.pressed.emit()
	var reached_entry := _at_roots(arena, BiomeLayout.FORET_ENTRY)
	t.check(reached_entry and arena.hero.health.hp == hp,
		"Lot 4 : le bouton mène aux racines jumelles de la lisière et conserve les PV")
	if not reached_entry:
		menu.close()
		return false
	var reached_glade := arena.teleport_in_biome(BiomeLayout.FORET_GLADE) and _at_roots(arena, BiomeLayout.FORET_GLADE)
	t.check(reached_glade and not is_instance_valid(arena.biome_miniboss),
		"Lot 4 : arrivée à la racine en arche et gardien vaincu toujours absent")
	return reached_glade and arena.teleport_in_biome(BiomeLayout.FORET_ENTRY)


func _at_roots(arena: TestArena, room: StringName) -> bool:
	var entries: Dictionary = arena.sector_def().get("entries", {})
	return arena.encounter == room and arena._room_entry == "root_station" \
		and arena.hero.global_position == entries.get("root_station", Vector2.INF)


func _check_gallery_and_exit(arena: TestArena, dir: String) -> TestArena:
	if not (_go(arena, BiomeLayout.FORET_ROOTS) and _go(arena, BiomeLayout.FORET_PASSAGE)
			and _go(arena, BiomeLayout.FORET_BOSS) and _go(arena, BiomeLayout.FORET_PASSAGE)
			and _go(arena, BiomeLayout.FORET_ROOTS) and _go(arena, BiomeLayout.FORET_PASSAGE)
			and _go(arena, BiomeLayout.FORET_BOSS)):
		return arena
	var gate := arena.gate_by_id(BiomeLayout.FORET_EXIT)
	t.check(is_instance_valid(gate) and not gate.is_open
		and not arena.can_travel_world_map(BiomeLayout.CRETES), "Lot 4 : l’Esprit verrouille la sortie")
	var spirit := arena.tier_boss
	t.check(is_instance_valid(spirit), "Lot 4 : l’Esprit attend au grand arbre")
	if not is_instance_valid(spirit):
		return arena
	spirit._die()
	if not _go(arena, BiomeLayout.FORET_EXIT):
		return arena
	await t._cleanup(arena)
	arena = _open(dir)
	t.check(arena.encounter == BiomeLayout.FORET_EXIT and not arena.recovered_from.is_empty()
		and arena._room_entry == String(BiomeLayout.FORET_BOSS)
		and arena.run.get("biome_boss_defeated", "") == "boss_esprit"
		and arena.can_travel_world_map(BiomeLayout.CRETES)
		and not arena.can_travel_world_map(WorldGraph.FINAL_ID),
		"Lot 4 : reprise à la sortie après l’Esprit, final toujours fermé")
	if _cross(arena, &"retour_refuge", SectorDefs.START):
		var log_entries := arena.world.expedition_log
		t.check(not log_entries.is_empty() and log_entries[-1].get("outcome", "") == "fin_contenu"
			and arena.hud.banner.contains("expédition partielle"),
			"Lot 4 : le Refuge annonce un retour après une expédition partielle")
	return arena


func _check_old_recovery(dir: String) -> void:
	var arena := _open(dir)
	if not _cross(arena, &"exit_a", BiomeLayout.ENTRY):
		await t._cleanup(arena)
		return
	arena.load_sector(BiomeLayout.BOSS, "arrival")
	var boss := arena.tier_boss
	t.check(is_instance_valid(boss), "Lot 4 : le Geôlier est présent pour construire la reprise ancienne")
	if not is_instance_valid(boss):
		await t._cleanup(arena)
		return
	boss._die()
	if not _cross(arena, &"puits_passage", BiomeLayout.EXIT):
		await t._cleanup(arena)
		return
	var path := SaveStore.recovery_path(dir)
	var snapshot := SaveStore.read(path, "reprise")
	var saved_run: Dictionary = snapshot.get("run", {})
	var no_final := saved_run.erase(WorldGraph.FINAL_ACCESS)
	t.check(no_final and saved_run.erase("public_foret") and SaveStore.write(path, "reprise", snapshot),
		"Reprise ancienne des Puits enregistrée sans les champs Forêt et Retenue")
	await t._cleanup(arena)
	arena = _open(dir)
	t.check(arena.encounter == BiomeLayout.EXIT and not arena.recovered_from.is_empty()
		and not arena.run.has("public_foret") and not arena.public_foret_enabled()
		and not arena.run.has(WorldGraph.FINAL_ACCESS) and not WorldGraph.final_enabled(arena.run)
		and arena.can_travel_world_map(BiomeLayout.CRETES) and not arena.travel_world_map(BiomeLayout.FORET),
		"Lot 4 : une ancienne expédition garde les Crêtes et la Forêt attend le prochain départ")
	if _cross(arena, &"puits_passage", SectorDefs.START):
		t.check(arena.hud.banner.contains("Le boss final est à venir.") and WorldGraph.final_enabled(arena.run),
			"Final 7 : le bilan garde l’ancien texte et le Refuge prépare une nouvelle expédition ouverte")
		t.check(arena.public_foret_enabled() and _cross(arena, &"exit_c", BiomeLayout.FORET_ENTRY),
			"Lot 4 : la Forêt s’ouvre après le retour de l’ancienne expédition")
	await t._cleanup(arena)


func _go(arena: TestArena, destination: StringName) -> bool:
	return _cross(arena, destination, destination)


func _cross(arena: TestArena, id: StringName, destination: StringName) -> bool:
	var before := arena.sector_version
	var gate := arena.gate_by_id(id)
	if is_instance_valid(gate) and gate.is_open:
		arena.hero.global_position = RunGraph.gate_foot(gate.data)
		arena._process_gates(SectorGate.HOLD_TIME)
	var arrived := arena.encounter == destination and arena.sector_version == before + 1
	t.check(arrived, "Lot 4 : seuil vers %s" % destination)
	return arrived
