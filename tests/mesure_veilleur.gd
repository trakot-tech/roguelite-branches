extends Node
## Trois combats solo par héros, avec l'équipement de départ.

const GEOLIER_MEASURE := preload("res://tests/mesure_geolier.gd")
const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const HEROES: Array[StringName] = [&"sabreur", &"mage", &"faucheuse"]
const SEEDS: Array[int] = [1, 2, 3]
const LIMIT_S: int = 150


static func make_arena(hero_id: StringName, seed_value: int) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = true
	arena.net_config = {"net_test": true, "hero": hero_id}
	var quest := ReaperQuest.new()
	for biome: StringName in ReaperQuest.MINIBOSS_BY_BIOME:
		quest.record_miniboss(biome, ReaperQuest.MINIBOSS_BY_BIOME.get(biome, &""))
	quest.record_secret_boss()
	arena.net_config["test_profile"] = {"reaper_quest": quest.to_dict()}
	arena.auto_respawn = false
	arena.boss_seed = seed_value
	var hero := arena.get_node("Hero") as Hero
	hero.use_device_input = false
	return arena


static func open_retenue(arena: TestArena) -> void:
	arena._take_gate(arena.gate_by_id(&"exit_a"))
	arena.run["biome"] = String(BiomeLayout.FORET)
	arena.run["boss_id"] = String(WorldGraph.biome(BiomeLayout.FORET)["boss_id"])
	arena.run["biome_boss_defeated"] = arena.run["boss_id"]
	arena.run["completed_biomes"] = [String(BiomeLayout.PUITS), String(BiomeLayout.CRETES)]
	BiomeRoomState.edit(arena.run, BiomeLayout.FORET_BOSS)["cleared"] = true
	arena.load_sector(BiomeLayout.FORET_EXIT)
	arena.travel_world_map(WorldGraph.FINAL_ID)


func _ready() -> void:
	for hero_id: StringName in HEROES:
		var wins: int = 0
		for seed_value: int in SEEDS:
			var outcome: String = await _fight(hero_id, seed_value)
			if outcome == "invalide":
				get_tree().quit(1)
				return
			if outcome == "victoire":
				wins += 1
		print("MESURE VEILLEUR bilan heros=%s victoires=%d/%d" % [hero_id, wins, SEEDS.size()])
	get_tree().quit()


func _fight(hero_id: StringName, seed_value: int) -> String:
	await get_tree().physics_frame
	var arena: TestArena = make_arena(hero_id, seed_value)
	add_child(arena)
	open_retenue(arena)
	var hero: Hero = arena.hero
	var boss := arena.tier_boss as BossVeilleur
	if not is_instance_valid(boss) or hero.data.hero_id != hero_id or not arena.save_dir.is_empty() or boss.coop:
		push_error("MESURE VEILLEUR montage invalide heros=%s graine=%d" % [hero_id, seed_value])
		arena.queue_free()
		return "invalide"
	var hp_start: int = hero.health.hp
	var phases_seen: Array[int] = [1]
	boss.phase_changed.connect(func(value: int) -> void: phases_seen.append(value))
	# Départ de mesure au pied intérieur du gradin, à portée de l'approche des robots.
	hero.position = Vector2(240, 280)
	var bot: HeroBot = GEOLIER_MEASURE.FaucheuseBot.new() if hero_id == &"faucheuse" else HeroBot.new()
	bot.hero = hero
	bot.noise_seed = seed_value
	arena.add_child(bot)

	var ticks: int = 0
	var ticks_per_second: int = Engine.physics_ticks_per_second
	var attacks: Dictionary = {}
	var converted: Dictionary = {}
	var previous_phase: int = boss.phase
	var punished: bool = false
	while ticks < LIMIT_S * ticks_per_second and is_instance_valid(boss) and boss.is_alive() and not hero.is_dead():
		var hp_before: int = boss.health.hp
		await get_tree().physics_frame
		ticks += 1
		if not is_instance_valid(boss):
			break
		if boss.phase == Enemy.Phase.ACTIVE and previous_phase != Enemy.Phase.ACTIVE and boss.current != null:
			var id: StringName = boss.current.id
			attacks[id] = int(attacks.get(id, 0)) + 1
		var vulnerability: bool = previous_phase == Enemy.Phase.RECOVERY and boss.current != null
		if vulnerability and not punished and boss.health.hp < hp_before:
			var id: StringName = boss.current.id
			converted[id] = int(converted.get(id, 0)) + 1
			punished = true
		if boss.phase != Enemy.Phase.RECOVERY:
			punished = false
		previous_phase = boss.phase
	var outcome: String = "delai_atteint"
	if hero.is_dead():
		outcome = "defaite"
	elif not is_instance_valid(boss) or not boss.is_alive():
		outcome = "victoire"
	var seconds: float = float(ticks) / ticks_per_second
	print("MESURE VEILLEUR heros=%s graine=%d issue=%s duree=%.2f pv_perdus=%d coups_recus=%d phases=%s attaques=%s ouvertures_converties=%s" % [
		hero_id, seed_value, outcome, seconds, hp_start - hero.health.hp, hero.hits_taken, phases_seen, attacks, converted])
	arena.queue_free()
	await get_tree().process_frame
	return outcome
