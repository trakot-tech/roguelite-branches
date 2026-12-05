extends Node
## Comparaison solo indépendante de la suite ordinaire.

const ARENA := preload("res://scenes/arena/test_arena.tscn")
const HEROES: Array[StringName] = [&"sabreur", &"mage", &"faucheuse"]
const SEEDS: Array[int] = [1, 2, 3]
const BOSS_PUITS: StringName = &"chef_puits"
const LIMIT_S: int = 150
const START_FEET := Vector2(440, 320)


class FaucheuseBot extends HeroBot:
	# HeroBot traite par défaut les autres kits comme des kits à distance.
	# La Faucheuse suit ici l'approche de mêlée du Sabreur avec sa propre attaque.
	func _attack() -> void:
		var target := _nearest_enemy()
		if target == null:
			return
		var dx: float = target.global_position.x - hero.global_position.x
		var toward: float = signf(dx) if dx != 0.0 else float(hero.facing)
		var distance: float = absf(dx) - target.body_size.x / 2.0
		if distance > SABREUR_RANGE:
			_out.move = 0.0 if _hazard_ahead(toward) else toward
		else:
			_out.move = toward * 0.25
			_out.attack_pressed = true
			if hero.zone_cd.is_ready() and _zone_is_safe():
				_out.zone_pressed = true


func _ready() -> void:
	var start_ms: int = Time.get_ticks_msec()
	for hero_id: StringName in HEROES:
		for sector: StringName in [SectorDefs.GEOLIER_TEST, BOSS_PUITS]:
			var wins: int = 0
			var defeats: int = 0
			var win_seconds: float = 0.0
			var hp_lost: int = 0
			var hits: int = 0
			for seed_value: int in SEEDS:
				var result: Dictionary = await _fight(sector, hero_id, seed_value)
				if result.is_empty():
					get_tree().quit(1)
					return
				var outcome: String = result["issue"]
				if outcome == "victoire":
					wins += 1
					win_seconds += float(result["duree"])
				elif outcome == "defaite":
					defeats += 1
				hp_lost += int(result["pv_perdus"])
				hits += int(result["coups_recus"])
			var mean_time: String = "%.2f s" % (win_seconds / wins) if wins > 0 else "sans victoire"
			print("MESURE GEOLIER bilan boss=%s heros=%s victoires=%d/%d defaites=%d delais=%d duree_moy_victoires=%s pv_perdus_moy=%.1f coups_recus_moy=%.1f" % [
				sector, hero_id, wins, SEEDS.size(), defeats, SEEDS.size() - wins - defeats,
				mean_time, float(hp_lost) / SEEDS.size(), float(hits) / SEEDS.size()])
	print("MESURE GEOLIER termine duree_reelle=%.2f s" % ((Time.get_ticks_msec() - start_ms) / 1000.0))
	get_tree().quit()


static func make_arena(sector: StringName, hero_id: StringName, seed_value: int) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = sector
	arena.net_config = {"mode": "solo", "dev": true, "net_test": true, "hero": hero_id}
	arena.generated_routes = true  # Même repaire creusé dans les deux rencontres.
	arena.auto_respawn = false
	arena.boss_seed = seed_value
	var hero := arena.get_node("Hero") as Hero
	hero.use_device_input = false
	return arena


static func valid_fight(arena: TestArena, sector: StringName, hero_id: StringName) -> bool:
	var boss: TierBoss = arena.tier_boss
	return arena.encounter == sector and arena.present_heroes().size() == 1 \
		and arena.hero.data.hero_id == hero_id and arena.save_dir.is_empty() \
		and ((sector == SectorDefs.GEOLIER_TEST and boss is Geolier) \
			or (sector == BOSS_PUITS and boss is BossPuits)) and not boss.coop


static func add_bot(arena: TestArena, seed_value: int) -> HeroBot:
	var hero: Hero = arena.hero
	# Le départ de la salle est derrière un pilier que le robot sans navigation
	# peut confondre avec un problème de portée. Départ du test réseau, à découvert.
	hero.position = START_FEET
	var bot: HeroBot = FaucheuseBot.new() if hero.data.kind == HeroData.Kind.FAUCHEUSE else HeroBot.new()
	bot.hero = hero
	bot.noise_seed = seed_value
	arena.add_child(bot)
	return bot


func _fight(sector: StringName, hero_id: StringName, seed_value: int) -> Dictionary:
	# Placer le héros et démarrer le bot avant le premier pas du combat.
	await get_tree().physics_frame
	var arena := make_arena(sector, hero_id, seed_value)
	add_child(arena)
	if not valid_fight(arena, sector, hero_id):
		push_error("MESURE GEOLIER montage invalide boss=%s heros=%s graine=%d" % [sector, hero_id, seed_value])
		arena.queue_free()
		return {}
	var hero: Hero = arena.hero
	var boss: TierBoss = arena.tier_boss
	var hp_start: int = hero.health.hp
	var boss_hp_start: int = boss.health.hp
	var won: Array[bool] = [false]
	arena.encounter_cleared.connect(func(_id: StringName) -> void: won[0] = true)
	var bot: HeroBot = add_bot(arena, seed_value)
	if hero_id == &"mage":
		var logged_hits: Array[int] = [hero.hits_taken]
		hero.hurt.connect(func(info: DamageInfo) -> void:
			# Les dégâts d'affliction émettent aussi hurt, sans compter comme impact.
			if hero.hits_taken > logged_hits[0]:
				logged_hits[0] = hero.hits_taken
				_log_mage_hit(sector, seed_value, hero, boss, bot, info))
	var ticks: int = 0
	var ticks_per_second: int = Engine.physics_ticks_per_second
	while ticks < LIMIT_S * ticks_per_second and not won[0] and not hero.is_dead():
		await get_tree().physics_frame
		ticks += 1
	var outcome: String = "delai_atteint"
	if won[0]:
		outcome = "victoire"
	elif hero.is_dead():
		outcome = "defaite"
	var seconds: float = float(ticks) / ticks_per_second
	var hp_lost: int = hp_start - hero.health.hp
	var hits: int = hero.hits_taken
	var boss_hp_left: int = boss.health.hp if is_instance_valid(boss) else 0
	print("MESURE GEOLIER boss=%s heros=%s graine=%d issue=%s duree=%.2f s pv_perdus=%d/%d coups_recus=%d pv_boss=%d/%d" % [
		sector, hero_id, seed_value, outcome, seconds, hp_lost, hp_start, hits, boss_hp_left, boss_hp_start])
	arena.queue_free()
	await get_tree().process_frame
	return {"issue": outcome, "duree": seconds, "pv_perdus": hp_lost, "coups_recus": hits}


func _log_mage_hit(sector: StringName, seed_value: int, hero: Hero, boss: TierBoss,
		bot: HeroBot, info: DamageInfo) -> void:
	var distance: String = "n/a"
	var positions: String = ""
	if is_instance_valid(boss):
		var dx: float = absf(hero.global_position.x - boss.global_position.x)
		distance = "%.1f" % (dx - boss.body_size.x / 2.0)
		positions = " boss_pos=%s zones=%s" % [boss.global_position, boss.telegraph_rects()]
	print("MESURE GEOLIER coup boss=%s heros=mage graine=%d impact=%d attaque=%s distance_x_bord_px=%s degats=%d pv=%d hero_pos=%s mur=%s action=%s%s" % [
		sector, seed_value, hero.hits_taken, info.ability_id, distance, info.amount, hero.health.hp,
		hero.global_position, hero.is_on_wall(), bot.last_action, positions])
