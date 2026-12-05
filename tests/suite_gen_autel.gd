extends RefCounted

const ARENA := preload("res://scenes/arena/test_arena.tscn")
const NEXT := &"puits_passage"
const BACK := &"puits_retour"
const ALTAR := BiomeLayout.ALTAR
const CACHOT := BiomeLayout.CACHOT

var t: Node


func run(runner: Node) -> void:
	t = runner
	var sounds := Sfx.played.duplicate()
	var corpses := Servant.corpses.duplicate()
	var save_error := SaveStore.last_error
	var save_warning := SaveStore.last_warning
	var dir := "user://test_gen_autel_%d_salles" % Time.get_ticks_usec()
	await _check_published()
	await _check_altar(dir)
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
	Sfx.played = sounds
	Servant.corpses.assign(corpses)
	SaveStore.last_error = save_error
	SaveStore.last_warning = save_warning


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
	t.check(arrived, "Halte : passage par %s vers %s" % [id, destination])
	return arrived


func _weapons(arena: TestArena) -> Array[RewardPedestal]:
	var offers: Array[RewardPedestal] = []
	for node: Node in arena.actors.get_children():
		var p := node as RewardPedestal
		if p != null and p.offer_kind == &"arme" and p.active and not p.is_taken:
			offers.append(p)
	return offers


func _signature(arena: TestArena) -> Array:
	var offers: Array = []
	for p: RewardPedestal in _weapons(arena):
		offers.append([p.offer_id, p.position])
	return offers


func _check_published() -> void:
	var arena := _arena("", false)
	if _cross(arena, &"exit_a", &"a1"):
		var before := arena.sector_version
		arena.load_sector(ALTAR)
		t.check(arena.encounter == &"a1" and arena.sector_version == before,
			"Halte : chargement expérimental refusé dans l’essai publié")
	await t._cleanup(arena)


func _check_previous_plan(arena: TestArena, dir: String) -> void:
	var snap := SaveStore.read(SaveStore.recovery_path(dir), "reprise")
	if not snap.get("run") is Dictionary:
		t.check(false, "Halte : checkpoint du cachot disponible")
		return
	var descent: Dictionary = snap["run"]["puits_descent"]
	var secret := BiomeLayout.has_secret(arena.world.world_seed)
	var old_def := BiomeLayout.room_def(CACHOT, descent, true, secret)
	snap["run"]["puits_layout_version"] = BiomeLayout.SECRET_VERSION
	snap["biome_layout"] = BiomeLayout.checkpoint(arena.world.world_seed, CACHOT, "arrival",
		old_def, descent, true, secret, BiomeLayout.SECRET_VERSION)
	var old_plan := BiomeLayout.build_puits(descent, true, secret, BiomeLayout.SECRET_VERSION)
	var new_plan := BiomeLayout.build_puits(descent, true, secret, BiomeLayout.ALTAR_VERSION)
	t.check(arena.recovery_problem(snap) == "" and not old_plan["rooms"].has(ALTAR)
		and BiomeLayout.validate(new_plan).is_empty() and [CACHOT, ALTAR] in new_plan["connections"],
		"Halte : reprise V4 valide et nouveau détour raccordé au Cachot")


func _check_altar(dir: String) -> void:
	var arena := _arena(dir)
	arena.run["puits_descent"] = SectorBuilder.puits_descent_fallback()["gen"]
	if not _cross(arena, &"exit_a", BiomeLayout.ENTRY) or not _cross(arena, NEXT, CACHOT):
		await t._cleanup(arena)
		return
	_check_previous_plan(arena, dir)
	t.check(ALTAR not in arena.biome_map_chart()["rooms"], "Halte : la carte attend la première visite")
	if not _cross(arena, BiomeLayout.ALTAR_GATE, ALTAR):
		await t._cleanup(arena)
		return
	var first := _signature(arena)
	var hero := arena.local_hero()
	var grid := arena.sector_def().get("terrain") as TerrainGrid
	t.check(arena._remaining == 0 and arena.branch_altar != null and first.size() >= 2
		and first.size() <= 3 and [CACHOT, ALTAR] in arena.biome_map_chart()["connections"],
		"Halte : salle calme, offres présentes et liaison révélée")
	if hero != null and grid != null:
		var seed: int = hash([arena.world.world_seed, int(arena.run["expedition"]), String(ALTAR),
			String(BiomeLayout.PUITS), "autel"])
		var expected := WeaponUpgrades.offer(hero.data.hero_id, BiomeLayout.PUITS, [], seed) if hero.data != null else []
		var actual := _weapons(arena).map(func(p: RewardPedestal) -> StringName: return p.offer_id)
		t.check(not expected.is_empty() and actual == expected,
			"Halte : le catalogue d’armes fournit le tirage attendu pour cette expédition")
		for p: RewardPedestal in _weapons(arena):
			t.check(grid.body_clear(p.position)
				and grid.box_hits_solid(Rect2(p.position - Vector2(5, 0), Vector2(10, 1))),
				"Halte : socle %s sur sol plein et libre" % p.offer_id)
	else:
		t.check(false, "Halte : terrain et héros présents")
	if not _cross(arena, BACK, CACHOT):
		await t._cleanup(arena)
		return
	t.check(hero != null and hero.loadout.weapon_upgrades.is_empty(),
		"Halte : sortie et retour au Cachot sans obligation de choisir")
	await t._cleanup(arena)
	var resumed := _arena(dir)
	t.check(resumed.recovered_from.get("entry") == "from_altar" and resumed.encounter == CACHOT,
		"Halte : retour sans achat repris au dernier seuil")
	if _cross(resumed, BiomeLayout.ALTAR_GATE, ALTAR):
		t.check(not first.is_empty() and _signature(resumed) == first,
			"Halte : mêmes identifiants, ordre et positions après détour et reprise")
		resumed = await _choose_and_resume(resumed, dir)
	await t._cleanup(resumed)


func _choose_and_resume(arena: TestArena, dir: String) -> TestArena:
	var hero := arena.local_hero()
	var offers := _weapons(arena)
	if hero == null or offers.size() < 2:
		t.check(false, "Halte : héros et deux offres disponibles pour prouver le choix unique")
		return arena
	var chosen := offers[0].offer_id
	var effect: StringName = WeaponUpgrades.ALL[chosen]["legacy_id"]
	var gold: int = arena.run.get("biome_gold", 0)
	hero.intent.interact_held = true
	for p: RewardPedestal in offers:
		hero.global_position = p.global_position
		p._physics_process(RewardPedestal.TAKE_TIME)
	hero.intent.interact_held = false
	t.check(hero.loadout.weapon_upgrades == [chosen] and hero.loadout.has(effect)
		and hero.loadout.relics.is_empty() and arena.run.get("biome_gold", 0) == gold and _weapons(arena).is_empty(),
		"Halte : un seul effet accordé, sans coût en or ni emplacement de relique")
	if not _cross(arena, BACK, CACHOT):
		return arena
	var snap := SaveStore.read(SaveStore.recovery_path(dir), "reprise")
	var saved_run: Dictionary = snap.get("run", {})
	var state := BiomeRoomState.read(saved_run, ALTAR)
	t.check(state.get(BiomeRoomState.ALTAR_TAKEN, false) and arena.recovery_problem(snap) == "",
		"Halte : choix enregistré au point d’entrée suivant")
	if state.has(BiomeRoomState.ALTAR_TAKEN):
		state[BiomeRoomState.ALTAR_TAKEN] = "true"
		t.check(arena.recovery_problem(snap) == "état de visite des Puits invalide",
			"Halte : reprise refusée lorsque le choix est un texte")
	else:
		t.check(false, "Halte : champ de choix disponible pour le test de type")
	await t._cleanup(arena)
	var resumed := _arena(dir)
	if _cross(resumed, BiomeLayout.ALTAR_GATE, ALTAR):
		var player := resumed.local_hero()
		t.check(resumed.recovered_from.get("sector") == CACHOT and resumed.branch_altar != null
			and player != null and player.loadout.weapon_upgrades == [chosen]
			and player.loadout.has(effect) and _weapons(resumed).is_empty(),
			"Halte : reprise et revisite conservent le gain et ferment tous les socles")
	return resumed
