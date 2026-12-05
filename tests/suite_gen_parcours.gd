extends RefCounted

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const PASSAGE: StringName = &"puits_passage"
const BOSS_RELIC: StringName = &"clef_du_geolier"

var t: Node


func run(runner: Node) -> void:
	t = runner
	var bestiary_was: bool = Bestiary.enabled
	var last_error := SaveStore.last_error
	var last_warning := SaveStore.last_warning
	Bestiary.enabled = true
	await _parcours(&"sabreur", false)
	await _parcours(&"mage", false)
	await _parcours(&"mage", true)
	Bestiary.enabled = bestiary_was
	SaveStore.last_error = last_error
	SaveStore.last_warning = last_warning


func _arena(dir: String, hero_id: StringName) -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = true
	arena.net_config = {"save_dir": dir, "hero": hero_id, "recovery": "resume", "net_test": true}
	(arena.get_node("Hero") as Hero).use_device_input = false
	t.add_child(arena)
	return arena


func _parcours(hero_id: StringName, defeat: bool) -> void:
	var dir := "user://test_gen_parcours_%d_%s" % [Time.get_ticks_usec(), hero_id]
	var arena := _arena(dir, hero_id)
	if _reach_descent(arena):
		if defeat:
			_check_defeat(arena)
		else:
			arena = await _victory(arena, dir, hero_id)
	await t._cleanup(arena)
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)


func _reach_descent(arena: TestArena) -> bool:
	return _cross(arena, &"exit_a", BiomeLayout.ENTRY) \
		and _cross(arena, PASSAGE, BiomeLayout.CACHOT) \
		and _cross(arena, PASSAGE, BiomeLayout.DESCENTE)


func _cross(arena: TestArena, id: StringName, target: StringName) -> bool:
	var gate := arena.gate_by_id(id)
	t.check(gate != null and gate.is_open and gate.data["to"] == target,
		"Parcours Puits : porte ouverte de %s vers %s" % [arena.encounter, target])
	if gate == null or not gate.is_open or gate.data["to"] != target:
		return false
	var foot := RunGraph.gate_foot(gate.data)
	var surfaces := RunGraph.surfaces(arena.sector_def())
	var support := RunGraph.surface_at(surfaces, foot, 0.1)
	t.check(support >= 0 and not surfaces[support]["hazard"],
		"Parcours Puits : porte vers %s posée sur un appui sûr" % target)
	var version := arena.sector_version
	var entry: String = gate.data["entry"]
	arena.hero.global_position = foot
	arena._process_gates(SectorGate.HOLD_TIME / 2.0)
	t.check(arena.sector_version == version and is_equal_approx(gate.hold, 0.5),
		"Parcours Puits : la porte impose le maintien avant de passer")
	arena._process_gates(SectorGate.HOLD_TIME / 2.0)
	var arrived := arena.encounter == target and arena.sector_version == version + 1
	t.check(arrived and arena.hero.global_position == arena.sector_def()["entries"].get(entry)
		and arena.conflict == null, "Parcours Puits : arrivée effective en %s sans épisode de conflit" % target)
	return arrived


func _closed(arena: TestArena, label: String) -> void:
	var gate := arena.gate_by_id(PASSAGE)
	if gate == null:
		t.check(false, "Parcours Puits : porte présente dans " + label)
		return
	var version := arena.sector_version
	arena.hero.global_position = RunGraph.gate_foot(gate.data)
	arena._process_gates(SectorGate.HOLD_TIME)
	t.check(not gate.is_open and gate.hold == 0.0 and arena.sector_version == version,
		"Parcours Puits : la porte reste fermée dans " + label)


func _clear_descent(arena: TestArena) -> void:
	for node: Node in arena.actors.get_children():
		var enemy := node as Enemy
		if enemy != null and enemy != arena.biome_miniboss:
			enemy._die()


func _offers(arena: TestArena, kind: StringName) -> Array[RewardPedestal]:
	var offers: Array[RewardPedestal] = []
	for node: Node in arena.actors.get_children():
		var pedestal := node as RewardPedestal
		if pedestal != null and pedestal.offer_kind == kind and pedestal.active and not pedestal.is_taken:
			offers.append(pedestal)
	return offers


func _claim(arena: TestArena, pedestal: RewardPedestal) -> StringName:
	arena.hero.global_position = pedestal.global_position
	arena.hero.intent.interact_held = true
	pedestal._physics_process(RewardPedestal.TAKE_TIME)
	arena.hero.intent.interact_held = false
	return pedestal.offer_id


func _victory(arena: TestArena, dir: String, hero_id: StringName) -> TestArena:
	_closed(arena, "la descente avant nettoyage")
	var optional := arena.biome_miniboss
	t.check(optional != null and optional.is_alive() and arena._remaining > 0
		and arena._remaining == arena.actors.get_children().filter(
			func(node: Node) -> bool: return node is Enemy and node != optional).size(),
		"Parcours Puits : le Ferrailleur est vivant et exclu du décompte")
	var catalogue: Dictionary = BiomeFauna.BIOMES[BiomeLayout.PUITS]["species"]
	var spawned: Array[StringName] = []
	for node: Node in arena.actors.get_children():
		var beast := node as Beast
		if beast != null and beast != optional:
			spawned.append(beast.species)
	var fauna: Array = arena.last_fauna.get("beasts", [])
	var expected: Array = fauna.map(func(spawn: Dictionary) -> StringName: return spawn["kind"])
	t.check(arena.last_fauna.has("grunts") and spawned == expected
		and spawned.all(func(species: StringName) -> bool: return catalogue.has(species)),
		"Parcours Puits : composition régionale instanciée dans la descente")
	_clear_descent(arena)
	t.check(optional != null and optional.is_alive() and arena.run["corruption"] == TestArena.RUN_CORRUPTION_STEP,
		"Parcours Puits : la descente est nettoyée avec le Ferrailleur encore en vie")
	var bonuses := _offers(arena, &"bonus")
	var weapons := _offers(arena, &"arme")
	t.check(bonuses.size() == 1 and arena.branch_altar != null and not weapons.is_empty(),
		"Parcours Puits : une relique simple et des offres d'arme après nettoyage")
	if bonuses.is_empty() or weapons.is_empty():
		return arena
	var bonus := _claim(arena, bonuses[0])
	var weapon := _claim(arena, weapons[0])
	for other: RewardPedestal in weapons:
		_claim(arena, other)
	t.check(arena.hero.stat_relics == [bonus] and arena.hero.loadout.weapon_upgrades == [weapon],
		"Parcours Puits : prise de la relique et choix unique à l'autel")
	arena.hero.health.hp = 37
	arena.hero.zone_cd.remaining = 1.25
	if not _cross(arena, PASSAGE, BiomeLayout.BOSS):
		return arena
	_closed(arena, "l'antre après nettoyage de la descente")
	await t._cleanup(arena)
	var back := _arena(dir, &"sabreur")
	t.check(back.encounter == BiomeLayout.BOSS and back.recovered_from.get("sector") == BiomeLayout.BOSS
		and back.hero.data.hero_id == hero_id and back.hero.health.hp == 37
		and is_equal_approx(back.hero.zone_cd.remaining, 1.25)
		and back.hero.stat_relics == [bonus] and back.hero.loadout.weapon_upgrades == [weapon]
		and back.run.get("rooms_visited", {}).size() == 4,
		"Parcours Puits : la porte a sauvegardé l'antre, les visites, le héros et ses gains")
	_check_boss(back)
	return back


func _check_boss(arena: TestArena) -> void:
	_closed(arena, "l'antre après reprise")
	var boss := arena.tier_boss
	t.check(boss is BossPuits and boss.is_alive() and _offers(arena, &"bonus").is_empty(),
		"Parcours Puits : Geôlier vivant et aucune récompense avant victoire")
	if boss == null:
		return
	boss._die()
	boss._die()
	var offers := _offers(arena, &"bonus")
	t.check(offers.size() == 1 and offers[0].offer_id == BOSS_RELIC
		and arena.run.get("biome_boss_defeated") == "boss_geolier"
		and not arena.world.prototype_content_end and arena.world.tier_boss_defeats == 0,
		"Parcours Puits : la victoire donne une seule Clef du Geôlier et ne conclut pas encore l'expédition")
	if offers.is_empty():
		return
	_claim(arena, offers[0])
	_claim(arena, offers[0])
	t.check(arena.hero.stat_relics.count(BOSS_RELIC) == 1 and arena.profile.souls_count() == 0,
		"Parcours Puits : la clef est prise une seule fois sans gagner l'âme du Ferrailleur")
	if _cross(arena, PASSAGE, BiomeLayout.EXIT) and _cross(arena, PASSAGE, SectorDefs.START):
		var log_entries := arena.world.expedition_log
		t.check(log_entries.size() == 1 and log_entries[0]["outcome"] == "fin_contenu"
			and arena.world.prototype_content_end and arena.profile.expeditions_played == 1
			and arena.hero.stat_relics.is_empty() and arena.hero.loadout.weapon_upgrades.is_empty()
			and not FileAccess.file_exists(SaveStore.recovery_path(arena.save_dir)),
			"Parcours Puits : le Refuge conclut le contenu disponible et clôt la reprise")


func _check_defeat(arena: TestArena) -> void:
	_clear_descent(arena)
	var optional := arena.biome_miniboss
	t.check(optional != null and optional.is_alive(), "Parcours Puits : le Ferrailleur reste dangereux après nettoyage")
	if optional == null:
		return
	arena.hero.receive_hit(DamageInfo.make(arena.hero.health.max_hp * 10, &"ferrailleur"), optional)
	var snapshot := SaveStore.read(SaveStore.recovery_path(arena.save_dir), "reprise")
	t.check(arena.hero.is_dead() and snapshot.get("failed") == true,
		"Parcours Puits : la mort après nettoyage marque la reprise de défaite")
	arena._physics_process(TestArena.RESPAWN_DELAY + 0.1)
	var log_entries := arena.world.expedition_log
	t.check(arena.encounter == SectorDefs.START and log_entries.size() == 1
		and log_entries[0]["outcome"] == "echec" and not arena.world.prototype_content_end
		and arena.profile.expeditions_played == 1,
		"Parcours Puits : une mort ramène au Refuge avec un échec distinct de la fin de contenu")
