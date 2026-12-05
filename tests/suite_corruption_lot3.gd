extends RefCounted

const ARENA := preload("res://scenes/arena/test_arena.tscn")
const GEOLIER_MEASURE := preload("res://tests/mesure_geolier.gd")
const HEROES: Array[StringName] = [&"sabreur", &"mage", &"faucheuse"]
const CARDS: Array[StringName] = [&"a1", BiomeLayout.DESCENTE]
const NEXT: StringName = &"puits_passage"
const BACK: StringName = &"puits_retour"
const SEED: int = 42
const LIMIT_SECONDS: int = 30

var t: Node


func run(runner: Node) -> void:
	t = runner
	var bestiary_before := Bestiary.enabled
	var error_before := SaveStore.last_error
	var warning_before := SaveStore.last_warning
	var builds_before := ReachSim.builds
	var corpses_before := Servant.corpses.duplicate()
	var sfx_before := Sfx._instance
	var played_before := Sfx.played.duplicate(true)
	var tree: SceneTree = t.get_tree()
	var quit_before := tree.auto_accept_quit
	var paused_before := tree.paused
	Bestiary.enabled = true

	var fallback := SectorBuilder.puits_descent_fallback()
	var descent := _paired_fauna(fallback["grunts"])
	var classic_spots: Array = SectorDefs.SECTORS[&"a1"]["grunts"].duplicate()
	classic_spots.pop_back()  # Poste du mini-boss facultatif hors plan des salles.
	var classic := _paired_fauna(classic_spots)
	t.check(not descent.is_empty() and not classic.is_empty(), "Corruption or : deux cartes avec cible et autres ennemis")
	if not descent.is_empty() and not classic.is_empty():
		var dir := "user://test_corruption_lot3_%d" % Time.get_ticks_usec()
		var arena := _open(dir)
		arena = await _check_payment(arena, dir, fallback["gen"], descent[1])
		await t._cleanup(arena)
		for file: String in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(file))
		DirAccess.remove_absolute(dir)
		await _compare_solo(fallback["gen"], {&"a1": classic, BiomeLayout.DESCENTE: descent})

	Bestiary.enabled = bestiary_before
	SaveStore.last_error = error_before
	SaveStore.last_warning = warning_before
	ReachSim.builds = builds_before
	Servant.corpses.assign(corpses_before)
	Sfx._instance = sfx_before
	Sfx.played = played_before
	tree.auto_accept_quit = quit_before
	tree.paused = paused_before


func _open(dir: String, hero_id: StringName = &"mage") -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = true
	arena.generated_routes = false
	arena.auto_respawn = false
	arena.net_config = {"save_dir": dir, "hero": hero_id, "recovery": "resume", "net_test": true}
	(arena.get_node("Hero") as Hero).use_device_input = false
	t.add_child(arena)
	return arena


func _paired_fauna(spots: Array) -> Array[Dictionary]:
	for seed_value: int in range(SEED, SEED + 128):
		var base := BiomeFauna.compose(BiomeLayout.PUITS, spots, 1, seed_value)
		var changed := base.duplicate(true)
		var beasts: Array = changed.get("beasts", [])
		var grunts: Array = changed.get("grunts", [])
		if beasts.size() + grunts.size() >= 2 				and BiomeFauna.convert_one(BiomeLayout.PUITS, beasts, seed_value) != Beast.Variant.NORMAL:
			return [base, changed]
	return []


func _pin(arena: TestArena, room: StringName, fauna: Dictionary) -> void:
	arena.run[TestArena.ROUTE_ENCOUNTERS] = {arena._biome_route_key(room): fauna.duplicate(true)}


func _cross(arena: TestArena, id: StringName, target: StringName) -> bool:
	var gate := arena.gate_by_id(id)
	if is_instance_valid(gate) and gate.is_open:
		arena._take_gate(gate)
	var arrived := arena.encounter == target
	t.check(arrived, "Corruption or : accès à %s" % target)
	return arrived


func _target(arena: TestArena) -> Beast:
	for node: Node in arena.actors.get_children():
		if is_instance_valid(node) and node is Beast:
			var beast := node as Beast
			if beast.corruption_target and beast.is_alive():
				return beast
	return null


func _clear(arena: TestArena) -> void:
	for node: Node in arena.actors.get_children():
		if is_instance_valid(node) and node is Enemy and node != arena.biome_miniboss:
			var enemy := node as Enemy
			if enemy.is_alive():
				enemy._die()


func _gold(state: Dictionary) -> int:
	var value: Variant = state.get("biome_gold", 0)
	return value if value is int else -1


func _check_payment(arena: TestArena, dir: String, terrain: Dictionary, fauna: Dictionary) -> TestArena:
	if not _cross(arena, &"exit_a", BiomeLayout.ENTRY) or not _cross(arena, NEXT, BiomeLayout.CACHOT):
		return arena
	arena._travel_to_sector(&"b1", SectorDefs.default_entry(&"b1"))
	t.check(arena.encounter == &"b1" and arena._remaining > 0, "Corruption or : premier combat présent")
	_clear(arena)
	t.check(_gold(arena.run) == 0 and arena.run_corruption() == 15,
		"Corruption or : nettoyage sans cible, aucun bonus")
	arena.run["puits_descent"] = terrain
	arena.run["biome_gold"] = 10
	_pin(arena, BiomeLayout.DESCENTE, fauna)
	arena._travel_to_sector(BiomeLayout.CACHOT, "arrival")
	if not _cross(arena, NEXT, BiomeLayout.DESCENTE):
		return arena
	var target := _target(arena)
	t.check(is_instance_valid(target) and "+5 or au nettoyage" in arena.hud.banner and _gold(arena.run) == 10,
		"Corruption or : gain annoncé à l’entrée, solde intact")
	if not is_instance_valid(target):
		return arena
	target._die()
	t.check(arena._remaining > 0 and _gold(arena.run) == 10, "Corruption or : cible seule tuée, aucun bonus")
	await t._cleanup(arena)
	arena = _open(dir)
	target = _target(arena)
	t.check(arena.encounter == BiomeLayout.DESCENTE and is_instance_valid(target) and _gold(arena.run) == 10,
		"Corruption or : reprise avant nettoyage avec le solde d’entrée et la cible")
	if not is_instance_valid(target):
		return arena
	target._die()
	if not _cross(arena, BACK, BiomeLayout.CACHOT) or not _cross(arena, NEXT, BiomeLayout.DESCENTE):
		return arena
	t.check(not is_instance_valid(_target(arena)) and arena._remaining > 0 and _gold(arena.run) == 10,
		"Corruption or : cible déjà éliminée en revenant dans la salle encore verrouillée")
	# Un gain ordinaire du combat reste soumis au retour au point d'entrée.
	arena.award(arena.local_slot, arena.hero.data.hero_id, 0, 4, 0, {})
	_clear(arena)
	t.check(_gold(arena.run) == 19 and "+5 or d’expédition" in arena.hud.banner,
		"Corruption or : exactement cinq pièces au nettoyage")
	var checkpoint := SaveStore.read(SaveStore.recovery_path(dir), "reprise")
	var saved_run: Dictionary = checkpoint.get("run", {})
	var paid: Variant = saved_run.get(TestArena.CORRUPTION_PAID, {})
	t.check(_gold(saved_run) == 15 and paid is Dictionary and paid.has(arena._biome_route_key(BiomeLayout.DESCENTE)),
		"Corruption or : solde et reçu dans le même point de reprise")
	await t._cleanup(arena)
	arena = _open(dir)
	t.check(arena.encounter == BiomeLayout.DESCENTE and arena._remaining > 0 and _gold(arena.run) == 15,
		"Corruption or : reprise après versement avec le combat d’entrée et l’or acquis")
	_clear(arena)
	t.check(_gold(arena.run) == 15 and "+5 or" not in arena.hud.banner,
		"Corruption or : rejouer le nettoyage ne verse rien")
	if _cross(arena, BACK, BiomeLayout.CACHOT) and _cross(arena, NEXT, BiomeLayout.DESCENTE):
		t.check(arena._remaining == 0 and _gold(arena.run) == 15,
			"Corruption or : revisite sans ennemi ni versement")
		if _cross(arena, BACK, BiomeLayout.CACHOT) and _cross(arena, BiomeLayout.MERCHANT_GATE, BiomeLayout.MERCHANT):
			_check_prices(arena)
	return arena


func _check_prices(arena: TestArena) -> void:
	var merchant := arena.biome_merchant
	t.check(is_instance_valid(merchant) and BiomeMerchant.PRICE == 15 and BiomeMerchant.RELIC_PRICE == 15,
		"Corruption or : soin et relique toujours à 15")
	if not is_instance_valid(merchant):
		return
	var hero := arena.hero
	var pocket := arena.run.duplicate(true)
	pocket["biome_gold"] = 5
	hero.health.hp = 1
	hero.intent.interact_held = true
	hero.global_position = merchant.global_position
	merchant.update_offer(hero, pocket, HealSource.USE_TIME)
	hero.global_position = merchant.global_position + BiomeMerchant.RELIC_OFFSET
	merchant.update_offer(hero, pocket, RewardPedestal.TAKE_TIME)
	t.check(_gold(pocket) == 5 and hero.health.hp == 1 and hero.stat_relics.is_empty(),
		"Corruption or : cinq pièces seules ne paient ni le soin ni la relique")
	merchant.update_offer(hero, arena.run, RewardPedestal.TAKE_TIME)
	t.check(_gold(arena.run) == 0 and hero.stat_relics.size() == 1,
		"Corruption or : dix pièces plus le bonus paient une relique")
	hero.intent.interact_held = false


func _compare_solo(terrain: Dictionary, pairs: Dictionary) -> void:
	for card: StringName in CARDS:
		var pair: Array = pairs.get(card, [])
		for hero_id: StringName in HEROES:
			for effect: int in range(pair.size()):
				await _measure(card, hero_id, effect, terrain, pair[effect])


func _measure(card: StringName, hero_id: StringName, effect: int, terrain: Dictionary, fauna: Dictionary) -> void:
	var arena := _open("", hero_id)
	arena.world.world_seed = SEED
	if hero_id == &"faucheuse":
		var quest := ReaperQuest.new()
		for biome: StringName in ReaperQuest.MINIBOSS_BY_BIOME:
			quest.record_miniboss(biome, ReaperQuest.MINIBOSS_BY_BIOME[biome])
		quest.record_secret_boss()
		arena.profile.reaper_quest = quest.to_dict()
		arena.hero.swap_data(TestArena.hero_data_by_id(hero_id))
		arena._assign_member(arena.hero)
	arena.run["corruption"] = 15
	arena.run["puits_layout_version"] = BiomeLayout.MERCHANT_VERSION
	arena.run["puits_descent"] = terrain
	_pin(arena, card, fauna)
	arena._travel_to_sector(card, "arrival" if card == BiomeLayout.DESCENTE else SectorDefs.default_entry(card))
	var hero := arena.hero
	var has_target := is_instance_valid(_target(arena))
	var valid := arena.encounter == card and hero.data.hero_id == hero_id 		and has_target == (effect == 1) and arena._remaining > 0
	t.check(valid, "Corruption comparaison : montage %s / %s / effet %d" % [card, hero_id, effect])
	if valid:
		var bot: HeroBot = GEOLIER_MEASURE.FaucheuseBot.new() if hero_id == &"faucheuse" else HeroBot.new()
		bot.hero = hero
		bot.noise_seed = SEED
		arena.add_child(bot)
		var initial_hp: int = hero.health.hp
		var initial_gold := _gold(arena.run)
		var ticks: int = 0
		var ticks_per_second := Engine.physics_ticks_per_second
		while ticks < LIMIT_SECONDS * ticks_per_second and not arena._resolved:
			await t.get_tree().physics_frame
			ticks += 1
		var won := arena._remaining == 0 and not hero.is_dead()
		var issue := "victoire" if won else ("défaite" if hero.is_dead() else "délai")
		var paid: Dictionary = arena._corruption_paid()
		t.check(paid.has(arena._biome_route_key(card)) == (won and effect == 1),
			"Corruption comparaison : reçu cohérent avec l’issue %s / %s / effet %d" % [card, hero_id, effect])
		print("CORRUPTION SOLO carte=%s héros=%s effet=%d issue=%s durée=%.2fs pv_perdus=%d coups=%d or=%d" % [
			card, hero_id, effect, issue, float(ticks) / ticks_per_second,
			initial_hp - hero.health.hp, hero.hits_taken, _gold(arena.run) - initial_gold])
	await t._cleanup(arena)
