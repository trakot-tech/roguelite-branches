extends RefCounted
## G04 : franchissement en arène native par les vraies intentions de mouvement et seuils.
## Les salles précédentes servent de préparation : placement sur leurs seuils, aucune porte appelée à la main.

const MENU := preload("res://scenes/ui/main_menu.tscn")
const HEROES: Array[String] = ["sabreur", "mage", "faucheuse"]
const RELIC := &"echo_frappe"


func run(t: Node) -> void:
	var tree := t.get_tree()
	var runner := tree.current_scene
	var auto_quit := tree.auto_accept_quit
	var old_intro := GameSettings.intro_seen
	var old_dir := P04Troncon.test_save_dir
	GameSettings.intro_seen = true
	var base := "user://test_p04_g04_%d" % Time.get_ticks_usec()
	var dirs: Array[String] = []
	var normal := base + "_off"
	dirs.append(normal)
	seed_fixture(normal)
	var arena := await launch(tree, normal, "sabreur", false)
	if is_instance_valid(arena) and await enter_descente(tree, arena):
		var def := arena.sector_def()
		var native := BiomeLayout.room_def(BiomeLayout.DESCENTE, arena.run["puits_descent"],
			true, arena._layout_has_secret(), arena._layout_has_altar(), arena._layout_has_merchant())
		var snap := SaveStore.read(SaveStore.recovery_path(normal), "reprise")
		t.check(not snap.get("run", {}).has(P04Troncon.RUN_FIELD) and not arena._is_p04_g04_trial()
			and def["terrain"].checksum() == native["terrain"].checksum() and def["room_terrain"] == native["room_terrain"]
			and def["gates"] == native["gates"] and def["grunts"] == native["grunts"]
			and def["lanceurs"] == native["lanceurs"] and snap["biome_layout"]["terrain"] == native["room_terrain"]
			and arena.recovery_problem(snap) == "",
			"G04 OFF : terrain, portes, monstres et identité de la sauvegarde restent natifs")
		await close(tree, runner, arena)
	else:
		t.check(false, "G04 OFF : traverser les seuils natifs jusqu’à la Descente")
		await close(tree, runner, arena)
	var normal_before := hashes(normal)

	for name: String in HEROES:
		var dir := base + "_" + name
		dirs.append(dir)
		seed_fixture(dir)
		arena = await launch(tree, dir, name, true)
		var ready := is_instance_valid(arena) and await enter_descente(tree, arena)
		t.check(ready and arena.local_hero().data.hero_id == StringName(name) and arena._is_p04_g04_trial()
			and arena.save_dir == dir and arena.sector_def()["room_terrain"]["p"] == P04Troncon.PILOT_ID
			and arena.local_hero().loadout.has(RELIC), "G04 %s : vrai seuil du Cachot vers le pilote solo" % name)
		if not ready:
			await close(tree, runner, arena)
			continue
		var path := SaveStore.recovery_path(dir)
		var checkpoint := SaveStore.read(path, "reprise")
		t.check(checkpoint.get("sector") == BiomeLayout.DESCENTE
			and checkpoint["entry"] == "arrival" and checkpoint["sector_version"] == arena.sector_version
			and checkpoint["run"][P04Troncon.RUN_FIELD] == P04Troncon.PILOT_ID
			and arena.recovery_problem(checkpoint) == "", "G04 %s : reprise épinglée à l’entrée réelle" % name)
		if name == "sabreur":
			var bad := checkpoint.duplicate(true)
			bad["biome_layout"]["terrain"]["c"] = "autre-terrain"
			t.check(arena.recovery_problem(bad) != "", "G04 : empreinte modifiée refusée avant chargement")
			arena.net_config.erase(P04Troncon.FLAG)
			t.check(arena.recovery_problem(checkpoint) != "", "G04 OFF : une reprise du pilote n’est pas acceptée en partie normale")
			arena.net_config[P04Troncon.FLAG] = true
		var out := await walk(tree, arena, 1)
		t.check(out.get("crossed", false) and out.get("max_x", 0.0) > 660 and out.get("min_y", 999.0) <= 296
			and SaveStore.read(path, "reprise").get("sector") == BiomeLayout.BOSS,
			"G04 %s : vrai saut, marche et sortie physique jusqu’à l’Antre" % name, out)
		if not out.get("crossed", false):
			await close(tree, runner, arena)
			continue
		var back := await hold_gate(tree, arena, &"puits_retour", BiomeLayout.DESCENTE)
		t.check(back and arena._room_entry == "from_antre" and arena.local_hero().position.x > 620,
			"G04 %s : retour par la même porte, arrivée depuis l’Antre" % name)
		if not back:
			await close(tree, runner, arena)
			continue
		var reverse := await walk(tree, arena, -1)
		t.check(reverse.get("crossed", false) and reverse.get("min_x", 999.0) < 60 and reverse.get("min_y", 999.0) <= 296
			and SaveStore.read(path, "reprise").get("entry") == "from_descente",
			"G04 %s : traversée physique inverse et retour au Cachot" % name, reverse)
		await close(tree, runner, arena)
	t.check(normal_before == hashes(normal), "G04 : les essais n’ont pas modifié les fichiers de la partie OFF")
	var normal_again := await launch(tree, normal, "sabreur", false)
	t.check(is_instance_valid(normal_again) and normal_again.encounter == BiomeLayout.DESCENTE
		and not normal_again.run.has(P04Troncon.RUN_FIELD)
		and normal_again.sector_def()["room_terrain"].get("p", "") != P04Troncon.PILOT_ID
		and normal_before == hashes(normal),
		"G04 OFF : la vraie reprise normale reste native après les essais")
	await close(tree, runner, normal_again)
	for dir: String in dirs:
		for f: String in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(f))
		DirAccess.remove_absolute(dir)
	P04Troncon.test_save_dir = old_dir
	GameSettings.intro_seen = old_intro
	tree.auto_accept_quit = auto_quit


func seed_fixture(dir: String) -> void:
	SaveStore.write(SaveStore.world_path(dir), "monde", {"world": {"world_seed": 12345}})
	var profile := PlayerProfile.new()
	var quest := ReaperQuest.new()
	for biome: StringName in ReaperQuest.MINIBOSS_BY_BIOME:
		quest.record_miniboss(biome, ReaperQuest.MINIBOSS_BY_BIOME[biome])
	quest.record_secret_boss()
	profile.reaper_quest = quest.to_dict()
	profile.save(PlayerProfile.path_for(dir))


func hashes(dir: String) -> Array:
	return [FileAccess.get_sha256(SaveStore.world_path(dir)), FileAccess.get_sha256(PlayerProfile.path_for(dir)),
		FileAccess.get_sha256(SaveStore.recovery_path(dir))]


func launch(tree: SceneTree, dir: String, name: String, pilot: bool) -> TestArena:
	await tree.process_frame  # le lanceur ciblé peut appeler la suite depuis son _ready
	P04Troncon.test_save_dir = dir
	var menu := MENU.instantiate() as MainMenu
	tree.root.add_child(menu)
	tree.current_scene = menu
	menu._launch({"mode": "solo", "hero": StringName(name), "guide": false, "save_dir": dir,
		"biomes": true, "biome_rooms": true, "resolved_room_dir": true, "no_journal": true,
		"recovery": "resume", P04Troncon.FLAG: pilot})
	await tree.process_frame
	return tree.current_scene as TestArena


func close(tree: SceneTree, runner: Node, arena: TestArena) -> void:
	var leaving := tree.current_scene
	if is_instance_valid(arena):
		arena.queue_free()
	elif is_instance_valid(leaving) and leaving != runner:
		leaving.queue_free()
	tree.current_scene = runner
	await tree.process_frame


func enter_descente(tree: SceneTree, arena: TestArena) -> bool:
	if not await hold_gate(tree, arena, &"exit_a", BiomeLayout.ENTRY):
		return false
	if not await hold_gate(tree, arena, &"puits_passage", BiomeLayout.CACHOT):
		return false
	arena.local_hero().loadout.add(RELIC)
	return await hold_gate(tree, arena, &"puits_passage", BiomeLayout.DESCENTE)


## Préparation dans les salles voisines : placer le héros sur l'appui natif et laisser la vraie porte passer.
func hold_gate(tree: SceneTree, arena: TestArena, id: StringName, destination: StringName) -> bool:
	var gate := arena.gate_by_id(id)
	if not is_instance_valid(gate) or not gate.is_open:
		return false
	var hero := arena.local_hero()
	hero.use_device_input = false
	hero.intent = HeroIntent.new()
	hero.velocity = Vector2.ZERO
	hero.global_position = RunGraph.gate_foot(gate.data)
	hero.health.invulnerable_time = 1.2
	for i: int in range(120):
		await tree.physics_frame
		if arena.encounter == destination:
			return true
	return false


## Aucune téléportation dans le pilote. Mouvement naturel, saut, puis maintien dans la porte.
func walk(tree: SceneTree, arena: TestArena, side: int, stop_interior: bool = false) -> Dictionary:
	if arena.encounter != BiomeLayout.DESCENTE:
		return {"crossed": false}
	var hero := arena.local_hero()
	hero.use_device_input = false
	hero.intent = HeroIntent.new()
	var gate := arena.gate_by_id(&"puits_passage" if side > 0 else &"puits_retour")
	if not is_instance_valid(gate):
		return {"crossed": false}
	var jump := false
	var soft_hold := 0
	var min_x := hero.position.x
	var max_x := min_x
	var min_y := hero.position.y
	for i: int in range(480):
		if arena.encounter != BiomeLayout.DESCENTE:
			return {"crossed": arena.encounter == (BiomeLayout.BOSS if side > 0 else BiomeLayout.CACHOT),
				"min_x": min_x, "max_x": max_x, "min_y": min_y}
		min_x = minf(min_x, hero.position.x)
		max_x = maxf(max_x, hero.position.x)
		min_y = minf(min_y, hero.position.y)
		if stop_interior and hero.position.x > 320 and hero.position.x < 420:
			hero.intent.move = 0.0
			return {"interior": true, "x": hero.position.x, "y": hero.position.y}
		var approaching := hero.position.x >= 190 if side > 0 else hero.position.x <= 452
		var pulse := not jump and approaching and hero.is_on_floor()
		if pulse:
			jump = true
			soft_hold = 12
		hero.intent.jump_pressed = pulse
		hero.intent.jump_held = soft_hold > 0
		soft_hold -= 1
		var dx := gate.rect().get_center().x - hero.position.x
		hero.intent.move = 0.0 if gate.contains(hero) else signf(dx)
		await tree.physics_frame
	return {"crossed": false, "min_x": min_x, "max_x": max_x, "min_y": min_y}
