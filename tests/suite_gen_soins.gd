extends RefCounted

const ARENA := preload("res://scenes/arena/test_arena.tscn")
const CACHOT := BiomeLayout.CACHOT
const ROOM := BiomeLayout.MERCHANT
const SHOP := BiomeLayout.MERCHANT_GATE
const BACK := &"puits_retour"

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
	var dir := "user://test_gen_soins_%d_salles" % Time.get_ticks_usec()
	await _check_published()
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
		var foot := RunGraph.gate_foot(gate.data)
		if id == SHOP or arena.encounter == ROOM:
			var grid := arena.sector_def().get("terrain") as TerrainGrid
			t.check(_supported(grid, foot), "Soins : le seuil %s repose sur du sol plein" % id)
		hero.global_position = foot
		arena._process_gates(SectorGate.HOLD_TIME)
	var arrived := arena.encounter == destination and arena.sector_version == before + 1
	t.check(arrived, "Soins : passage par %s vers %s" % [id, destination])
	return arrived


func _supported(grid: TerrainGrid, point: Vector2) -> bool:
	return grid != null and grid.body_clear(point) 		and grid.box_hits_solid(Rect2(point - Vector2(5, 0), Vector2(10, 1)))


func _check_published() -> void:
	var arena := _arena("", false)
	if _cross(arena, &"exit_a", &"a1"):
		var before := arena.sector_version
		arena.load_sector(ROOM)
		t.check(arena.encounter == &"a1" and arena.sector_version == before and arena.biome_merchant == null,
			"Soins : le marchand expérimental est inaccessible dans l’essai publié")
	await t._cleanup(arena)


func _check_v5(arena: TestArena, dir: String) -> void:
	var snap := SaveStore.read(SaveStore.recovery_path(dir), "reprise")
	var saved_run: Variant = snap.get("run")
	if not saved_run is Dictionary or not saved_run.get("puits_descent") is Dictionary:
		t.check(false, "Soins : checkpoint du Cachot disponible pour la compatibilité V5")
		return
	var descent: Dictionary = saved_run["puits_descent"]
	var seed := arena.world.world_seed
	var secret := BiomeLayout.has_secret(seed)
	var old_def := BiomeLayout.room_def(CACHOT, descent, true, secret, true)
	var plan := BiomeLayout.build_puits(descent, true, secret, BiomeLayout.ALTAR_VERSION)
	var current_plan := BiomeLayout.build_puits(descent, true, secret, BiomeLayout.MERCHANT_VERSION)
	t.check(BiomeLayout.validate(current_plan).is_empty() and [CACHOT, ROOM] in current_plan["connections"],
		"Soins : la halte V6 est raccordée au Cachot")
	saved_run["puits_layout_version"] = BiomeLayout.ALTAR_VERSION
	snap["biome_layout"] = BiomeLayout.checkpoint(seed, CACHOT, "arrival", old_def, descent,
		true, secret, BiomeLayout.ALTAR_VERSION)
	t.check(arena.recovery_problem(snap) == "" and plan["rooms"].has(BiomeLayout.ALTAR)
		and not plan["rooms"].has(ROOM) and old_def["gates"].all(func(gate: Dictionary) -> bool:
			return gate["id"] != SHOP), "Soins : reprise V5 valide avec son plan d’origine")


func _expedition(dir: String) -> void:
	var arena := _arena(dir)
	arena.run["puits_descent"] = SectorBuilder.puits_descent_fallback()["gen"]
	if not _cross(arena, &"exit_a", BiomeLayout.ENTRY) or not _cross(arena, &"puits_passage", CACHOT):
		await t._cleanup(arena)
		return
	_check_v5(arena, dir)
	t.check(ROOM not in arena.biome_map_chart()["rooms"], "Soins : le détour est révélé à la première visite")
	var hero := arena.local_hero()
	if hero == null:
		t.check(false, "Soins : le héros est disponible")
		await t._cleanup(arena)
		return
	hero.health.hp = 1
	if _cross(arena, SHOP, ROOM):
		_check_no_gold(arena, hero)
		if _cross(arena, BACK, CACHOT) and _cross(arena, &"puits_detour", BiomeLayout.RESERVE):
			if _take_chest(arena, hero) and _cross(arena, BACK, CACHOT) and _cross(arena, SHOP, ROOM):
				arena = await _buy_and_resume(arena, dir)
	await t._cleanup(arena)


func _check_no_gold(arena: TestArena, hero: Hero) -> void:
	var merchant := arena.biome_merchant
	if merchant == null:
		t.check(false, "Soins : Cabre est présent dans la halte")
		return
	var grid := arena.sector_def().get("terrain") as TerrainGrid
	t.check(arena._remaining == 0 and _supported(grid, merchant.position)
		and [CACHOT, ROOM] in arena.biome_map_chart()["connections"],
		"Soins : halte calme sur sol plein et liaison découverte")
	hero.global_position = merchant.global_position
	hero.intent.interact_held = true
	arena._physics_process(HealSource.USE_TIME)
	hero.intent.interact_held = false
	t.check(hero.health.hp == 1 and arena.run.get("biome_gold", 0) == 0
		and not BiomeRoomState.read(arena.run, ROOM).get(BiomeRoomState.HEAL_SOLD, false),
		"Soins : solde insuffisant, PV et stock conservés")


func _take_chest(arena: TestArena, hero: Hero) -> bool:
	for child: Node in arena.actors.get_children():
		var chest := child as RewardPedestal
		if chest == null or chest.offer_kind != &"coffre":
			continue
		hero.global_position = chest.global_position
		hero.intent.interact_held = true
		chest._physics_process(RewardPedestal.TAKE_TIME)
		hero.intent.interact_held = false
		var funded: bool = chest.is_taken and arena.run.get("biome_gold", 0) == BiomeMerchant.PRICE
		t.check(funded, "Soins : le coffre paie le prix exact avec l’or existant")
		return funded
	t.check(false, "Soins : coffre de la Réserve disponible")
	return false


func _buy(arena: TestArena, check_guards: bool) -> int:
	var merchant := arena.biome_merchant
	var hero := arena.local_hero()
	if merchant == null or hero == null:
		t.check(false, "Soins : marchand et héros disponibles pour l’achat")
		return 0
	var before := hero.health.hp
	var max_hp := hero.health.max_hp
	var permanent_gold: int = arena.profile.progress["gold"]
	hero.global_position = merchant.global_position
	hero.intent.interact_held = true
	if check_guards:
		hero.health.hp = max_hp
		arena._physics_process(HealSource.USE_TIME)
		t.check(hero.health.hp == max_hp and arena.run.get("biome_gold") == BiomeMerchant.PRICE
			and not BiomeRoomState.read(arena.run, ROOM).get(BiomeRoomState.HEAL_SOLD, false),
			"Soins : un héros à PV pleins conserve son or et l’offre")
		hero.health.hp = before
		arena._physics_process(HealSource.USE_TIME * 0.5)
		t.check(hero.health.hp == before and arena.run.get("biome_gold") == BiomeMerchant.PRICE,
			"Soins : un maintien incomplet ne déclenche aucun achat")
	arena._physics_process(HealSource.USE_TIME * 0.5 if check_guards else HealSource.USE_TIME)
	hero.intent.interact_held = false
	var expected := mini(max_hp, before + HealSource.heal_amount(max_hp))
	t.check(hero.health.hp == expected and arena.run.get("biome_gold") == 0
		and arena.profile.progress["gold"] == permanent_gold
		and BiomeRoomState.read(arena.run, ROOM).get(BiomeRoomState.HEAL_SOLD, false),
		"Soins : coût temporaire, PV et stock sont appliqués au même achat")
	return expected


func _buy_and_resume(arena: TestArena, dir: String) -> TestArena:
	if _buy(arena, true) == 0:
		return arena
	await t._cleanup(arena)
	var resumed := _arena(dir)
	var hero := resumed.local_hero()
	t.check(resumed.encounter == ROOM and hero != null and hero.health.hp == 1
		and resumed.run.get("biome_gold") == BiomeMerchant.PRICE
		and not BiomeRoomState.read(resumed.run, ROOM).get(BiomeRoomState.HEAL_SOLD, false),
		"Soins : une panne avant la sortie restaure ensemble le stock, l’or et les PV d’entrée")
	if hero != null:
		hero.health.hp = hero.health.max_hp - 1
	var healed_hp := _buy(resumed, false)
	if healed_hp == 0 or not _cross(resumed, BACK, CACHOT):
		return resumed
	_check_saved_stock(resumed, dir)
	await t._cleanup(resumed)
	var after := _arena(dir)
	if _cross(after, SHOP, ROOM):
		_check_sold(after, healed_hp)
	return after


func _check_saved_stock(arena: TestArena, dir: String) -> void:
	var snap := SaveStore.read(SaveStore.recovery_path(dir), "reprise")
	t.check(arena.recovery_problem(snap) == "", "Soins : checkpoint valide après paiement")
	if not snap.get("run") is Dictionary:
		return
	var state := BiomeRoomState.read(snap["run"], ROOM)
	if not state.has(BiomeRoomState.HEAL_SOLD):
		t.check(false, "Soins : stock écrit au dernier seuil")
		return
	state[BiomeRoomState.HEAL_SOLD] = "true"
	t.check(arena.recovery_problem(snap) == "état de visite des Puits invalide",
		"Soins : stock en texte refusé avant toute comparaison")
	state[BiomeRoomState.HEAL_SOLD] = true
	snap["run"]["biome_gold"] = "0"
	t.check(arena.recovery_problem(snap) == "or temporaire invalide",
		"Soins : solde en texte refusé avant toute comparaison")


func _check_sold(arena: TestArena, healed_hp: int) -> void:
	var hero := arena.local_hero()
	var merchant := arena.biome_merchant
	if hero == null or merchant == null:
		t.check(false, "Soins : marchand et héros disponibles après reprise")
		return
	t.check(arena.recovered_from.get("entry") == "from_merchant" and hero.health.hp == healed_hp
		and arena.run.get("biome_gold") == 0
		and BiomeRoomState.read(arena.run, ROOM).get(BiomeRoomState.HEAL_SOLD, false),
		"Soins : reprise et revisite conservent le soin, le solde et le stock épuisé")
	arena.run["biome_gold"] = BiomeMerchant.PRICE * 2
	hero.health.hp = 1
	hero.global_position = merchant.global_position
	for _attempt: int in 2:
		hero.intent.interact_held = true
		arena._physics_process(HealSource.USE_TIME)
		hero.intent.interact_held = false
		arena._physics_process(0.0)
	t.check(hero.health.hp == 1 and arena.run.get("biome_gold") == BiomeMerchant.PRICE * 2,
		"Soins : deux nouvelles tentatives avec assez d’or ne débitent ni ne soignent")
