extends RefCounted

const ARENA := preload("res://scenes/arena/test_arena.tscn")
const NEXT: StringName = &"puits_passage"
const BACK: StringName = &"puits_retour"
const CACHOT: StringName = BiomeLayout.CACHOT
const SECRET: StringName = BiomeLayout.SECRET
const SECRET_GATE: StringName = BiomeLayout.SECRET_GATE
const CHAINS: StringName = &"puits_chains"

var t: Node


func run(runner: Node) -> void:
	t = runner
	var sounds := Sfx.played.duplicate()
	var save_error := SaveStore.last_error
	var save_warning := SaveStore.last_warning
	var dir := "user://test_gen_secret_%d_salles" % Time.get_ticks_usec()
	var original := _arena("", false)
	var old_gate := original.gate_by_id(&"exit_a")
	t.check(old_gate != null and old_gate.data["to"] == &"a1", "Secret : porte publiée inchangée")
	if _cross(original, &"exit_a", &"a1"):
		t.check(original.biome_miniboss != null and original.biome_map_chart().is_empty(),
			"Secret : l’essai publié garde son Ferrailleur sur la route")
	await t._cleanup(original)
	var absent := _arena("", true)
	if _start(absent, 41):
		t.check(_wall(absent) == null and absent.gate_by_id(SECRET_GATE) == null,
			"Secret : la graine impaire n’a ni indice ni porte")
		absent._update_secret_hint()
		t.check(Sfx.played.get(CHAINS, 0) == sounds.get(CHAINS, 0),
			"Secret : aucune chaîne dans le cachot ordinaire")
		if _cross(absent, NEXT, BiomeLayout.DESCENTE):
			t.check(absent.biome_miniboss == null and absent._remaining > 0,
				"Secret : la descente garde ses ennemis ordinaires sans Ferrailleur")
			for node: Node in absent.actors.get_children():
				var enemy := node as Enemy
				if enemy != null:
					enemy._die()
			t.check(_cross(absent, NEXT, BiomeLayout.BOSS),
				"Secret : le Geôlier reste accessible sans détour")
	await t._cleanup(absent)
	await _with_secret(dir)
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
	Sfx.played = sounds
	SaveStore.last_error = save_error
	SaveStore.last_warning = save_warning


func _arena(dir: String, enabled: bool) -> TestArena:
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


func _start(arena: TestArena, seed: int) -> bool:
	if arena.world.world_seed != seed:
		arena.world.world_seed = seed
		if not arena._save_world():
			t.check(false, "Secret : écriture du monde avec la graine de test")
			return false
	arena.run["puits_descent"] = SectorBuilder.puits_descent_fallback()["gen"]
	return _cross(arena, &"exit_a", BiomeLayout.ENTRY) and _cross(arena, NEXT, CACHOT)


func _cross(arena: TestArena, id: StringName, destination: StringName) -> bool:
	var gate := arena.gate_by_id(id)
	var before := arena.sector_version
	if gate != null and gate.is_open and gate.data["to"] == destination:
		var hero := arena.local_hero()
		if hero != null:
			hero.global_position = RunGraph.gate_foot(gate.data)
			arena._process_gates(SectorGate.HOLD_TIME)
	var arrived := arena.encounter == destination and arena.sector_version == before + 1
	t.check(arrived, "Secret : franchissement de %s vers %s" % [id, destination])
	return arrived


func _wall(arena: TestArena) -> Breakable:
	for node: Node in arena.actors.get_children():
		var block := node as Breakable
		if block != null and block.rect == BiomeLayout.SECRET_WALL:
			return block
	return null


func _open(arena: TestArena) -> bool:
	var gate := arena.gate_by_id(SECRET_GATE)
	var wall := _wall(arena)
	var hero := arena.local_hero()
	if gate == null or wall == null or hero == null:
		t.check(false, "Secret : seuil, mur fissuré et héros présents")
		return false
	var before := arena.sector_version
	arena._take_gate(gate)
	arena.load_sector(SECRET)
	t.check(arena.sector_version == before and not gate.visible and not gate.is_open
		and SECRET not in arena.biome_map_chart().get("rooms", [])
		and wall.collision_layer == Combat.WORLD_MASK and not wall.receive_impact(0),
		"Secret : accès et carte masqués, mur solide sans impact")
	var played: int = Sfx.played.get(CHAINS, 0)
	hero.global_position = Vector2(300, 320)
	arena._update_secret_hint()
	t.check(Sfx.played.get(CHAINS, 0) == played, "Secret : aucun bruit au loin")
	hero.global_position = Vector2(60, 218)
	arena._update_secret_hint()
	arena._update_secret_hint()
	t.check(Sfx.played.get(CHAINS, 0) == played + 1, "Secret : chaînes jouées une fois à proximité")
	var broken := wall.receive_impact(1)
	t.check(broken and wall.collision_layer == 0 and gate.visible and gate.is_open
		and BiomeRoomState.secret_open(arena.run) and SECRET not in arena.biome_map_chart().get("rooms", []),
		"Secret : un impact ouvre le mur et la carte attend la visite")
	return broken and gate.is_open


func _defeat_ferrailleur(arena: TestArena) -> bool:
	var enemy := arena.biome_miniboss
	if enemy == null:
		t.check(false, "Secret : Ferrailleur présent")
		return false
	t.check(enemy.species == &"mini_boss_puits" and enemy.position == BiomeLayout.SECRET_POST
		and arena._remaining == 0 and SECRET in arena.biome_map_chart().get("rooms", []),
		"Secret : Ferrailleur dans le cachot révélé, hors nettoyage obligatoire")
	enemy._die()
	enemy._die()
	t.check(arena.profile != null and arena.profile.souls_count() == 1 and arena._remaining == 0,
		"Secret : une seule âme et aucun effet sur le nettoyage")
	return true


func _safe_return(arena: TestArena) -> bool:
	if not _cross(arena, BACK, CACHOT):
		return false
	var hero := arena.local_hero()
	var grid: TerrainGrid = arena.sector_def().get("terrain")
	if hero == null or grid == null:
		t.check(false, "Secret : héros et terrain présents après retour")
		return false
	var feet := hero.global_position
	t.check(grid.body_clear(feet) and grid.box_hits_solid(Rect2(feet - Vector2(5, 0), Vector2(10, 1)))
		and _wall(arena) == null, "Secret : retour au sol, hors collision, mur toujours ouvert")
	return true


func _with_secret(dir: String) -> void:
	var arena := _arena(dir, true)
	if not _start(arena, 42):
		await t._cleanup(arena)
		return
	_check_v3_recovery(arena, dir)
	if not _open(arena) or not _cross(arena, SECRET_GATE, SECRET):
		await t._cleanup(arena)
		return
	# On peut ressortir avant le combat et revenir trouver le Ferrailleur vivant.
	if not _safe_return(arena) or not _cross(arena, SECRET_GATE, SECRET) or not _defeat_ferrailleur(arena) \
			or not _safe_return(arena) or not _cross(arena, SECRET_GATE, SECRET):
		await t._cleanup(arena)
		return
	t.check(arena.biome_miniboss == null and arena.profile != null and arena.profile.souls_count() == 1,
		"Secret : revisite sans réapparition ni nouvelle âme")
	var snap := SaveStore.read(SaveStore.recovery_path(dir), "reprise")
	t.check(snap.get("sector") == SECRET and arena.recovery_problem(snap) == "",
		"Secret : le point d’entrée du secret contient un état reprenable")
	if snap.get("run") is Dictionary and snap["run"].get(BiomeRoomState.FIELD) is Dictionary:
		var invalid := snap.duplicate(true)
		invalid["run"][BiomeRoomState.FIELD].erase(String(CACHOT))
		t.check(arena.recovery_problem(invalid) != "", "Secret : reprise derrière un mur intact refusée")
	await t._cleanup(arena)
	var resumed := _arena(dir, true)
	t.check(resumed.recovered_from.get("sector") == SECRET and resumed.encounter == SECRET
		and resumed.biome_miniboss == null and resumed.profile != null and resumed.profile.souls_count() == 1,
		"Secret : la panne conserve la défaite du Ferrailleur et l’âme unique")
	if resumed.encounter == SECRET and resumed.recovery_problem(snap) == "":
		resumed.abandon_recovery(snap)
		if _start(resumed, 42):
			t.check(_wall(resumed) != null, "Secret : une nouvelle expédition referme le mur")
			if _open(resumed) and _cross(resumed, SECRET_GATE, SECRET):
				_defeat_ferrailleur(resumed)
				t.check("âme déjà gagnée" in resumed.hud.banner,
					"Secret : la nouvelle expédition reconnaît l’âme déjà enregistrée")
	await t._cleanup(resumed)


func _check_v3_recovery(arena: TestArena, dir: String) -> void:
	var snap := SaveStore.read(SaveStore.recovery_path(dir), "reprise")
	if not snap.get("run") is Dictionary:
		t.check(false, "Secret : le point d’entrée du cachot est disponible")
		return
	var descent: Dictionary = snap["run"]["puits_descent"]
	var old_room := BiomeLayout.room_def(CACHOT, descent, true)
	snap["run"]["puits_layout_version"] = BiomeLayout.RETURN_VERSION
	snap["biome_layout"] = BiomeLayout.checkpoint(arena.world.world_seed, CACHOT, "arrival", old_room, descent, true)
	var plan := BiomeLayout.build_puits(descent, true, true, BiomeLayout.SECRET_VERSION)
	t.check(arena.recovery_problem(snap) == "" and BiomeLayout.validate(plan).is_empty()
		and [CACHOT, SECRET] in plan["connections"] and not old_room["entries"].has("from_secret"),
		"Secret : reprise V3 encore valide et détour V4 relié uniquement au cachot")
