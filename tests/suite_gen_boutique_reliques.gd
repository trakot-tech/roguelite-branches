extends RefCounted

const ARENA := preload("res://scenes/arena/test_arena.tscn")
const ROOM := BiomeLayout.MERCHANT
const CACHOT := BiomeLayout.CACHOT
const SHOP := BiomeLayout.MERCHANT_GATE
const BACK := &"puits_retour"
const PRICE := BiomeMerchant.RELIC_PRICE
const HOLD := RewardPedestal.TAKE_TIME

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
	var dir := "user://test_gen_boutique_%d_salles" % Time.get_ticks_usec()
	var arena := _arena("", false)
	if _cross(arena, &"exit_a", &"a1"):
		arena.load_sector(ROOM)
		t.check(arena.encounter == &"a1" and arena.biome_merchant == null,
			"Boutique : les Puits publiés ne chargent pas Cabre")
	await t._cleanup(arena)
	await _expedition(dir)
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
	Sfx.played = sounds
	Servant.corpses.assign(corpses)
	SaveStore.last_error = save_error
	SaveStore.last_warning = save_warning
	ReachSim.builds = builds
	tree.auto_accept_quit = auto_quit
	tree.paused = paused


func _arena(dir: String, enabled: bool = true) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = enabled
	arena.net_config = {"save_dir": dir, "hero": &"sabreur", "recovery": "resume", "net_test": true}
	var hero := arena.get_node_or_null("Hero") as Hero
	if hero != null:
		hero.use_device_input = false
	t.add_child(arena)
	return arena


func _cross(arena: TestArena, id: StringName, destination: StringName) -> bool:
	var gate := arena.gate_by_id(id)
	var hero := arena.local_hero()
	var before := arena.sector_version
	if hero != null and gate != null and gate.is_open and gate.data["to"] == destination:
		hero.global_position = RunGraph.gate_foot(gate.data)
		arena._process_gates(SectorGate.HOLD_TIME)
	var arrived := arena.encounter == destination and arena.sector_version == before + 1
	t.check(arrived, "Boutique : passage par %s vers %s" % [id, destination])
	return arrived


func _expedition(dir: String) -> void:
	var arena := _arena(dir)
	arena.run["puits_descent"] = SectorBuilder.puits_descent_fallback()["gen"]
	if _cross(arena, &"exit_a", BiomeLayout.ENTRY) and _cross(arena, &"puits_passage", CACHOT) \
			and _cross(arena, &"puits_passage", BiomeLayout.DESCENTE):
		t.check(not BiomeRoomState.read(arena.run, ROOM).has(BiomeRoomState.RELIC_OFFER),
			"Boutique : la descente est accessible sans visiter la halte")
		if _cross(arena, BACK, CACHOT) and _cross(arena, &"puits_detour", BiomeLayout.RESERVE) \
				and _take_chest(arena) and _cross(arena, BACK, CACHOT) and _cross(arena, SHOP, ROOM):
			arena = await _shop(arena, dir)
	await t._cleanup(arena)


func _take_chest(arena: TestArena) -> bool:
	var hero := arena.local_hero()
	if hero != null:
		for child: Node in arena.actors.get_children():
			var chest := child as RewardPedestal
			if chest == null or chest.offer_kind != &"coffre":
				continue
			hero.global_position = chest.global_position
			hero.intent.interact_held = true
			chest._physics_process(HOLD)
			hero.intent.interact_held = false
			var funded: bool = chest.is_taken and arena.run.get("biome_gold", 0) == PRICE
			t.check(funded, "Boutique : le coffre finance un achat")
			return funded
	t.check(false, "Boutique : héros et coffre disponibles dans la Réserve")
	return false


func _shop(arena: TestArena, dir: String) -> TestArena:
	var hero := arena.local_hero()
	var merchant := arena.biome_merchant
	var state := BiomeRoomState.read(arena.run, ROOM)
	var id := StringName(state.get(BiomeRoomState.RELIC_OFFER, ""))
	var def := RelicStats.definition(id)
	if hero == null or merchant == null or def.is_empty():
		t.check(false, "Boutique : Cabre, héros et offre du catalogue disponibles")
		return arena
	t.check(def["hero"] == &"" and not def.has("boss_id"), "Boutique : offre commune hors reliques de boss")
	var point := merchant.global_position + BiomeMerchant.RELIC_OFFSET
	var grid := arena.sector_def().get("terrain") as TerrainGrid
	t.check(grid != null and grid.body_clear(point)
		and grid.box_hits_solid(Rect2(point - Vector2(5, 0), Vector2(10, 1))),
		"Boutique : le point d’achat est sur sol plein")
	var seed := SectorBuilder.sector_seed(arena.world.world_seed, int(arena.run["expedition"]), ROOM)
	var fresh_run: Dictionary = {}
	var fresh_merchant := BiomeMerchant.new()
	fresh_merchant.stock_relic(fresh_run, seed)
	fresh_merchant.free()
	t.check(BiomeRoomState.read(fresh_run, ROOM).get(BiomeRoomState.RELIC_OFFER) == String(id),
		"Boutique : le même tirage depuis un stock vide reproduit l’offre")
	_check_recovery_fields(arena, dir)
	_check_refusals(arena, hero, point, id)
	var before := hero.stats.duplicate()
	var profile_gold: int = arena.profile.progress["gold"]
	var hp := hero.health.hp
	_hold_at(arena, hero, point, HOLD)
	var expected := before.duplicate()
	var bonuses: Dictionary = def["bonuses"]
	for stat: StringName in bonuses:
		expected[stat] += bonuses[stat]
	t.check(hero.stat_relics == [id] and hero.stats == expected, "Boutique : la relique applique les bonus du catalogue")
	t.check(arena.run.get("biome_gold") == 0 and state.get(BiomeRoomState.RELIC_SOLD, false)
		and arena.profile.progress["gold"] == profile_gold and hero.health.hp == hp
		and not state.get(BiomeRoomState.HEAL_SOLD, false), "Boutique : débit et stock appliqués ensemble, soin intact")
	await t._cleanup(arena)
	return await _resume(dir, id, expected)


func _hold_at(arena: TestArena, hero: Hero, point: Vector2, duration: float) -> void:
	hero.global_position = point
	hero.intent.interact_held = true
	arena._physics_process(duration)
	hero.intent.interact_held = false
	arena._physics_process(0.0)


func _check_refusals(arena: TestArena, hero: Hero, point: Vector2, id: StringName) -> void:
	var state := BiomeRoomState.read(arena.run, ROOM)
	arena.run["biome_gold"] = PRICE - 1
	_hold_at(arena, hero, point, HOLD)
	t.check(arena.run.get("biome_gold") == PRICE - 1 and hero.stat_relics.is_empty()
		and not state.get(BiomeRoomState.RELIC_SOLD, false), "Boutique : solde insuffisant, achat refusé")
	arena.run["biome_gold"] = PRICE
	hero.add_stat_relic(id)
	_hold_at(arena, hero, point, HOLD)
	t.check(arena.run.get("biome_gold") == PRICE and hero.stat_relics == [id]
		and not state.get(BiomeRoomState.RELIC_SOLD, false), "Boutique : une relique déjà équipée reste en rayon")
	hero.stat_relics.clear()
	for def: Dictionary in RelicStats.ALL:
		if def["id"] != id and def["hero"] == &"" and not def.has("boss_id"):
			hero.add_stat_relic(def["id"])
	var equipped := hero.stat_relics.duplicate()
	_hold_at(arena, hero, point, HOLD)
	t.check(equipped.size() == RelicDefs.SLOTS and hero.stat_relics == equipped
		and arena.run.get("biome_gold") == PRICE and not state.get(BiomeRoomState.RELIC_SOLD, false),
		"Boutique : inventaire plein, aucune perte ni dépense")
	hero.stat_relics.clear()
	hero.refresh_stats()
	for _attempt: int in 2:
		_hold_at(arena, hero, point, HOLD * 0.75)
	t.check(arena.run.get("biome_gold") == PRICE and hero.stat_relics.is_empty()
		and not state.get(BiomeRoomState.RELIC_SOLD, false), "Boutique : relâcher annule le maintien partiel")


func _check_recovery_fields(arena: TestArena, dir: String) -> void:
	var snap := SaveStore.read(SaveStore.recovery_path(dir), "reprise")
	var saved_run: Variant = snap.get("run")
	if not saved_run is Dictionary or arena.recovery_problem(snap) != "":
		t.check(false, "Boutique : point d’entrée valide enregistré")
		return
	var state := BiomeRoomState.read(saved_run, ROOM)
	var offer: Variant = state.get(BiomeRoomState.RELIC_OFFER)
	state[BiomeRoomState.RELIC_OFFER] = 123
	t.check(arena.recovery_problem(snap) == "état de visite des Puits invalide",
		"Boutique : identifiant numérique refusé à la reprise")
	state[BiomeRoomState.RELIC_OFFER] = "clef_du_geolier"
	t.check(arena.recovery_problem(snap) == "état de visite des Puits invalide",
		"Boutique : une relique de boss ne peut pas faire partie du stock")
	state[BiomeRoomState.RELIC_OFFER] = offer
	state[BiomeRoomState.RELIC_SOLD] = "true"
	t.check(arena.recovery_problem(snap) == "état de visite des Puits invalide",
		"Boutique : état de vente en texte refusé à la reprise")
	state.erase(BiomeRoomState.RELIC_OFFER)
	state[BiomeRoomState.RELIC_SOLD] = true
	t.check(arena.recovery_problem(snap) == "état de visite des Puits invalide",
		"Boutique : vente sans offre refusée à la reprise")
	state.erase(BiomeRoomState.RELIC_SOLD)
	state[BiomeRoomState.HEAL_SOLD] = true
	t.check(arena.recovery_problem(snap) == "", "Boutique : reprise V6 avec seul le stock du soin acceptée")


func _resume(dir: String, id: StringName, expected: Dictionary) -> TestArena:
	var arena := _arena(dir)
	var hero := arena.local_hero()
	var merchant := arena.biome_merchant
	var state := BiomeRoomState.read(arena.run, ROOM)
	if arena.encounter != ROOM or hero == null or merchant == null:
		t.check(false, "Boutique : reprise au seuil de la halte")
		return arena
	t.check(hero.stat_relics.is_empty() and not state.get(BiomeRoomState.RELIC_SOLD, false)
		and arena.run.get("biome_gold") == PRICE and state.get(BiomeRoomState.RELIC_OFFER) == String(id),
		"Boutique : une reprise avant le seuil suivant annule l’achat et retrouve la même offre")
	_hold_at(arena, hero, merchant.global_position + BiomeMerchant.RELIC_OFFSET, HOLD)
	if not _cross(arena, BACK, CACHOT):
		return arena
	await t._cleanup(arena)
	arena = _arena(dir)
	if _cross(arena, SHOP, ROOM):
		_check_sold(arena, id, expected)
	return arena


func _check_sold(arena: TestArena, id: StringName, expected: Dictionary) -> void:
	var hero := arena.local_hero()
	var merchant := arena.biome_merchant
	if hero == null or merchant == null:
		t.check(false, "Boutique : marchand et héros disponibles après revisite")
		return
	var state := BiomeRoomState.read(arena.run, ROOM)
	t.check(hero.stat_relics == [id] and hero.stats == expected and arena.run.get("biome_gold") == 0
		and state.get(BiomeRoomState.RELIC_SOLD, false) and state.get(BiomeRoomState.RELIC_OFFER) == String(id),
		"Boutique : quitter la halte valide le bonus, l’or et le stock pour la prochaine reprise")
	# Libérer aussi le slot pour isoler la garde de stock de celle du doublon.
	var purchased := hero.stat_relics.duplicate()
	hero.stat_relics.clear()
	hero.refresh_stats()
	arena.run["biome_gold"] = PRICE
	_hold_at(arena, hero, merchant.global_position + BiomeMerchant.RELIC_OFFSET, HOLD)
	t.check(arena.run.get("biome_gold") == PRICE and hero.stat_relics.is_empty(),
		"Boutique : une offre épuisée ne se rachète pas quand l’or et la place sont disponibles")
	hero.stat_relics.assign(purchased)
	hero.refresh_stats()
	arena.load_sector(SectorDefs.START)
	t.check(arena.encounter == SectorDefs.START and hero.stat_relics.is_empty()
		and arena.run.get("biome_gold", 0) == 0 and BiomeRoomState.read(arena.run, ROOM).is_empty(),
		"Boutique : le retour au Refuge clôt l’achat, le solde et le stock de l’expédition")
