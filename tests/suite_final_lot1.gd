extends RefCounted

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const PUITS: StringName = BiomeLayout.PUITS
const CRETES: StringName = BiomeLayout.CRETES
const FORET: StringName = BiomeLayout.FORET
const FINAL: StringName = WorldGraph.FINAL_ID
const BOSS_ROOMS: Dictionary = {
	PUITS: BiomeLayout.BOSS, CRETES: BiomeLayout.CRETES_BOSS, FORET: BiomeLayout.FORET_BOSS,
}
const EXIT_ROOMS: Dictionary = {
	PUITS: BiomeLayout.EXIT, CRETES: BiomeLayout.CRETES_EXIT, FORET: BiomeLayout.FORET_EXIT,
}


func run(t: Node) -> void:
	var sounds := Sfx.played.duplicate()
	var corpses := Servant.corpses.duplicate()
	var builds := ReachSim.builds
	var auto_quit: bool = t.get_tree().auto_accept_quit
	var paused: bool = t.get_tree().paused
	t.check(WorldGraph.validate().is_empty(), "Retenue : tous les états accessibles ont une issue")
	_check_invalid_states(t)
	_check_geometry(t)
	# Plan HISTORIQUE des Puits (boss Geôlier jouable) : les ordres où les Puits viendraient en dernier sont retirés,
	# car il n'y a plus de passage Puits → Retenue (17/12) ; la suite suite_parcours_cloisons.gd couvre le parcours réel.
	for order: Array in [[PUITS, CRETES, FORET], [PUITS, FORET, CRETES], [CRETES, PUITS, FORET]]:
		await _check_route(t, order)
	await _check_coop(t)
	t.get_tree().auto_accept_quit = auto_quit
	t.get_tree().paused = paused
	ReachSim.builds = builds
	Sfx.played = sounds
	Servant.corpses.assign(corpses)


func _state(current: StringName, completed: Array) -> Dictionary:
	return {"biome_id": current, "completed_biomes": completed,
		"defeated_boss_id": WorldGraph.biome(current)["boss_id"], WorldGraph.FINAL_ACCESS: true}


func _check_invalid_states(t: Node) -> void:
	var state := _state(CRETES, [String(PUITS)])
	t.check(WorldGraph.missing_after_boss(CRETES, state) == FORET
		and not WorldGraph.can_travel(CRETES, FINAL, state), "Retenue : la carte indique le troisième boss")
	for history: Variant in [null, [String(PUITS), String(PUITS)], [String(PUITS), String(CRETES)],
			[String(FORET), "inconnu"], [String(FORET), String(PUITS)], [1, 2]]:
		state["completed_biomes"] = history
		t.check(WorldGraph.exits_after(CRETES, state).is_empty(), "Retenue : historique falsifié refusé %s" % str(history))
	state = _state(FORET, [String(PUITS), String(CRETES)])
	state["defeated_boss_id"] = WorldGraph.CRETES_SECRET_BOSS
	t.check(WorldGraph.exits_after(FORET, state).is_empty(), "Retenue : une victoire secrète ne valide pas le boss courant")
	state = _state(CRETES, [String(FORET)])
	state[WorldGraph.SECRET_VICTORIES] = [WorldGraph.CRETES_SECRET_BOSS]
	var routes := WorldGraph.exits_after(CRETES, state)
	t.check(routes.size() == 1 and routes[0]["to"] == FINAL and routes[0]["type"] == WorldGraph.NORMAL,
		"Retenue : après la Forêt, seule la Retenue reste (la liaison secrète vers les Puits ne mène plus nulle part)")
	state = _state(CRETES, [])
	state[WorldGraph.SECRET_VICTORIES] = [WorldGraph.CRETES_SECRET_BOSS]
	state.erase(WorldGraph.FINAL_ACCESS)
	t.check(not WorldGraph.can_travel(CRETES, FINAL, state, true)
		and WorldGraph.can_travel(CRETES, PUITS, state, true), "Retenue : la reprise ancienne garde la route secrète")
	state.erase(WorldGraph.SECRET_VICTORIES)
	t.check(not WorldGraph.can_travel(CRETES, PUITS, state, true),
		"Retenue : aucun nouvel accès aux Puits dans une ancienne reprise")


func _check_geometry(t: Node) -> void:
	var plan := BiomeLayout.regional_plan(FINAL, 12345)
	var room := BiomeLayout.regional_room_def(BiomeLayout.FINAL_ROOM, plan)
	var grid: TerrainGrid = room["terrain"]
	t.check(grid.size_px() == Vector2(640, 320) and room["platforms"].is_empty()
		and room["hazards"].is_empty() and BiomeLayout.coop_travel_foot_valid(room, room["entries"]["arrival"]),
		"Retenue : salle fixe, arrivée au sol et terrain compatible coop")
	var floor_continuous := true
	for col: int in grid.width:
		floor_continuous = floor_continuous and grid.is_solid(col, 35)
	t.check(floor_continuous and grid.is_solid(20, 33) and grid.is_solid(54, 33)
		and not grid.is_solid(40, 34), "Retenue : les deux épaules rejoignent le sol et le centre est libre")


func _arena(t: Node) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = true
	arena.net_config = {"net_test": true}
	t.add_child(arena)
	return arena


func _check_route(t: Node, order: Array) -> void:
	var arena := _arena(t)
	var start_gate := arena.gate_by_id([&"exit_a", &"exit_b", &"exit_c"][WorldGraph.starts().find(order[0])])
	arena._take_gate(start_gate)
	t.check(WorldGraph.final_enabled(arena.run), "Retenue : la règle est fixée au départ")
	for index: int in order.size():
		var biome: StringName = order[index]
		if order == [CRETES, PUITS, FORET] and index == 0:
			arena.load_sector(BiomeLayout.CRETES_CAVE)
			for actor: Node in arena.actors.get_children():
				if is_instance_valid(actor) and actor is Enemy:
					(actor as Enemy)._die()
		arena.load_sector(BOSS_ROOMS[biome])
		t.check(not arena.can_travel_world_map(FINAL), "Retenue : refus pendant le combat %s" % biome)
		if not is_instance_valid(arena.tier_boss):
			t.check(false, "Retenue : boss de biome absent %s" % biome)
			break
		arena.tier_boss._die()
		arena.load_sector(EXIT_ROOMS[biome])
		var next: StringName = order[index + 1] if index < 2 else FINAL
		if index == 1:
			t.check(not arena.can_travel_world_map(order[0])
				and WorldGraph.missing_after_boss(biome, arena.world_map_context()) == next,
				"Retenue : la carte refuse la revisite et indique le biome manquant")
		if index < 2:
			t.check(not arena.can_travel_world_map(FINAL), "Retenue : seuil fermé avec moins de trois victoires")
		else:
			var fresh := arena.run.duplicate(true)
			arena.run.erase(WorldGraph.FINAL_ACCESS)
			if biome == FORET:
				var plan := BiomeLayout.regional_plan(FORET, arena.world.world_seed)
				var pin := BiomeLayout.room_checkpoint(arena.world.world_seed, BiomeLayout.FORET_EXIT,
					arena._room_entry, arena.sector_def(), plan)
				t.check(arena._regional_recovery_problem(FORET, arena.world.world_seed, BiomeLayout.FORET_EXIT,
					arena._room_entry, pin, arena.run).is_empty()
					and arena.gate_by_id(&"retour_refuge").is_open, "Retenue : reprise ancienne lisible et retour conservé")
			t.check(not arena.can_travel_world_map(FINAL), "Retenue : trois victoires d’une ancienne reprise gardent l’ancienne fin")
			arena.run = fresh
		var travelled := arena.travel_world_map(next)
		t.check(travelled, "Retenue : %s mène à %s" % [biome, next])
		if not travelled:
			break
	if arena.encounter == BiomeLayout.FINAL_ROOM:
		await _check_final_room(t, arena)
	await t._cleanup(arena)


func _check_final_room(t: Node, arena: TestArena) -> void:
	var gate := arena.gate_by_id(BiomeLayout.FINAL_EXIT)
	var enemy := arena.tier_boss
	t.check(is_instance_valid(gate) and not gate.is_open and is_instance_valid(enemy)
		and enemy.boss_title() == "Le Veilleur", "Retenue : le Veilleur garde la sortie au sol")
	t.check(arena.biome_teleport_destination() == &"" and not arena.teleport_in_biome(BiomeLayout.ENTRY),
		"Retenue : aucun voyage rapide pendant le combat")
	if not is_instance_valid(enemy) or not is_instance_valid(gate):
		return
	var plan := BiomeLayout.regional_plan(FINAL, arena.world.world_seed)
	var pin := BiomeLayout.room_checkpoint(arena.world.world_seed, BiomeLayout.FINAL_ROOM, "arrival",
		arena.sector_def(), plan)
	t.check(arena._regional_recovery_problem(FINAL, arena.world.world_seed, BiomeLayout.FINAL_ROOM,
		"arrival", pin, arena.run).is_empty(), "Retenue : reprise au seuil du combat")
	var forged := arena.run.duplicate(true)
	forged["completed_biomes"] = [String(CRETES)]
	t.check(not arena._regional_recovery_problem(FINAL, arena.world.world_seed, BiomeLayout.FINAL_ROOM,
		"arrival", pin, forged).is_empty(), "Retenue : reprise en salle rejetée sans les victoires des biomes à boss")
	var before := arena.sector_version
	arena._take_gate(gate)
	t.check(arena.sector_version == before, "Retenue : impossible de franchir la porte pendant le combat")
	enemy._die()
	await t._frames(2)
	t.check(gate.is_open and WorldGraph.exits_after(FINAL, arena.world_map_context()).is_empty(),
		"Retenue : la victoire ouvre le Refuge et la carte reste sans destination")
	arena.load_sector(BiomeLayout.FINAL_ROOM, "arrival")
	t.check(not is_instance_valid(arena.tier_boss) and arena.gate_by_id(BiomeLayout.FINAL_EXIT).is_open,
		"Retenue : une revisite garde la salle sûre")


func _check_coop(t: Node) -> void:
	var arena := _arena(t)
	arena.net.mode = NetSync.Mode.HOST
	arena.coop_biomes_active = true
	arena.net._guest_peer = 2
	var guest := arena.spawn_guest(&"mage")
	var host := arena.local_hero()
	arena.run["biome"] = String(FORET)
	arena.run["boss_id"] = String(WorldGraph.biome(FORET)["boss_id"])
	arena.run["biome_boss_defeated"] = arena.run["boss_id"]
	arena.run["completed_biomes"] = [String(PUITS), String(CRETES)]
	BiomeRoomState.edit(arena.run, BiomeLayout.FORET_BOSS)["cleared"] = true
	arena.load_sector(BiomeLayout.FORET_EXIT)
	var visit := arena.sector_version
	arena.net._guest_ready_visit = visit
	var foot := arena._coop_travel_marker(arena.sector_def(), true)
	host.position = foot
	guest.position = foot
	t.check(not arena.travel_world_map(FINAL), "Retenue coop : la capacité de l’invité est nécessaire")
	arena.net._guest_final_capable = true
	guest.position = foot + Vector2(200, 0)
	t.check(not arena.travel_world_map(FINAL), "Retenue coop : les deux héros doivent partager le seuil")
	guest.position = foot
	guest.state = Hero.State.DEAD
	t.check(not arena.travel_world_map(FINAL), "Retenue coop : le seuil attend que les deux héros soient debout")
	guest.revive_in_place()
	var previous := arena.run.duplicate(true)
	arena.travel_world_map(FINAL)
	var pending := arena._coop_travel_pending.duplicate(true)
	var identity: Dictionary = pending.get("identity", {})
	t.check(not identity.is_empty() and not arena._coop_room_from_identity(BiomeLayout.FINAL_ROOM, identity).is_empty()
		and arena.sector_version == visit and previous == arena.run, "Retenue coop : le plan se vérifie avant le départ")
	arena.confirm_coop_travel(pending.get("id", -1), visit, false)
	t.check(arena.sector_version == visit and previous == arena.run, "Retenue coop : un refus préserve la visite")
	arena.travel_world_map(FINAL)
	arena.confirm_coop_travel(arena._coop_travel_pending.get("id", -1), visit, true)
	t.check(arena.encounter == BiomeLayout.FINAL_ROOM and arena.net._guest_gated() and host.position == guest.position,
		"Retenue coop : placement commun puis attente de la confirmation d’arrivée")
	if arena.encounter == BiomeLayout.FINAL_ROOM and is_instance_valid(arena.tier_boss):
		arena.tier_boss._die()
		arena._step_final_victory(0.02)
		arena._step_final_victory(2.0)
		var gate := arena.gate_by_id(BiomeLayout.FINAL_EXIT)
		t.check(is_instance_valid(gate) and gate.is_open and arena._final_confirmed(arena.run),
			"Retenue coop : reçu confirmé et sortie ouverte après la victoire")
		if is_instance_valid(arena.hud.final_carton):
			arena.hud.final_carton.close()
		host.position = RunGraph.gate_foot(gate.data)
		guest.position = host.position
		arena._step_final_victory(SectorGate.HOLD_TIME)
		t.check(arena.encounter == BiomeLayout.FINAL_ROOM, "Retenue coop : sortie bloquée avant confirmation d’arrivée")
		arena.net._guest_ready_visit = arena.sector_version
		guest.position = host.position - Vector2(200, 0)
		arena._step_final_victory(SectorGate.HOLD_TIME)
		t.check(arena.encounter == BiomeLayout.FINAL_ROOM, "Retenue coop : le Refuge attend les deux héros")
		guest.position = host.position
		arena._step_final_victory(SectorGate.HOLD_TIME)
		t.check(arena.encounter == SectorDefs.START, "Retenue coop : retour commun après la victoire")
	arena.net._guest_peer = 0
	arena.net.mode = NetSync.Mode.SOLO
	await t._cleanup(arena)
