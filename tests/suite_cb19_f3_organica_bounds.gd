extends RefCounted
## Mesures F3 sur acteurs de production : sol réel, IA et chronométrage Godot, collisions,
## PV d'un Sabreur sans équipement. Arène plate de recette, pas un trajet de campagne.
## godot --headless --path . --fixed-fps 60 res://tests/test_runner.tscn -- --only=res://tests/suite_cb19_f3_organica_bounds.gd
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const CENTER := 320.0


func run(t: Node) -> void:
	var count := 0
	# Tous les multiplicateurs de difficulté ; comparaison à distance identique.
	for index: int in OrganicaHostility.LEVELS.size():
		var level := OrganicaHostility.LEVELS[index]
		await _heart(t, 1, level, 44, &"coeur_contraction", [14, 15, 17, 18][index])
		await _heart(t, 1, level, 148, &"coeur_ondes", [10, 10, 11, 13][index])
		await _guardian(t, level, false, [14, 15, 16, 18][index])
		await _guardian(t, level, true, [17, 18, 19, 22][index])
		count += 4
	for tier: int in [2, 3]:
		await _heart(t, tier, OrganicaHostility.AGONIE, 44, &"coeur_contraction", 18)
		await _heart(t, tier, OrganicaHostility.AGONIE, 148, &"coeur_ondes", 13)
		count += 2
	await _heart(t, 3, OrganicaHostility.AGONIE, 148, &"veine", 8)
	await _guardian(t, OrganicaHostility.AGONIE, true, 22)
	await _guardian(t, OrganicaHostility.AGONIE, true, 22, OrganicaBestiary.ABOMINATION)
	count += 3
	for repeat: int in 2:
		await _worm(t, 24, &"ver_morsure", 18)
		await _worm(t, 65, &"ver_balayage", 14)
		await _worm(t, 145, &"ver_eruption", 11)
		count += 3
	await _worm(t, 24, &"ver_morsure", 13, true)
	await _worm(t, 24, &"ver_morsure", 22, false, true)
	await _worm(t, 65, &"ver_balayage", 20, false, true)
	await _worm(t, 145, &"ver_eruption", 13, false, true)
	count += 4
	print("F3BATCH ", JSON.stringify({"samples": count, "seed_worm": _expedition_seed(), "physics_hz": Engine.physics_ticks_per_second}))


func _heart(t: Node, tier: int, level: StringName, dx: float, attack: StringName, amount: int) -> void:
	var world: Node2D = t._make_world()
	var boss := OrganicaPrimordial.new()
	var valid := boss.configure_primordial([&"musculaire"], [&"blinde", &"nerveux", &"immunitaire"], level)
	boss.position = Vector2(CENTER, 320)
	world.add_child(boss)
	boss._gap = 8.0
	await t._frames(3)
	var hero: Hero = t._spawn_hero(world, SABREUR, CENTER + dx)
	if tier > 1:
		boss.health.hp = floori(boss.health.max_hp * (0.65 if tier == 2 else 0.30))
		await t._frames(100) # vraies transitions et annonces de phase, sans déclencher le coup testé
	if attack != &"veine":
		boss._gap = 0.0
	var before := boss.health.max_hp
	var outcome := await _observe(t, boss, hero, attack)
	var want_hp := roundi(900.0 * OrganicaHostility.heart_scale(level).x)
	var stats_ok: bool = valid and boss.tier == tier and before == want_hp
	var evidence_ok := _validate_hit(outcome, attack, amount)
	_emit(t, "primordial", {"niveau": String(level), "phase": tier, "pv_max": before, "distance_demandee": dx},
		outcome, stats_ok and evidence_ok)
	await t._cleanup(world)


func _expedition_seed() -> int:
	for seed_value: int in range(1, 100):
		if OrganicaWorm.is_present(seed_value):
			return seed_value
	return -1


func _worm(t: Node, dx: float, attack: StringName, amount: int, jaw: bool = false, hybrid: bool = false) -> void:
	var world: Node2D = t._make_world()
	var wc := OrganicaWorm.create(_expedition_seed(), 3)
	wc.wake(true)
	wc.engage()
	var boss := OrganicaWormBoss.new()
	var valid := boss.configure_worm(wc)
	boss.position = Vector2(CENTER, 320)
	world.add_child(boss)
	boss._gap = 7.0
	var hero: Hero = t._spawn_hero(world, SABREUR, CENTER + dx)
	await t._frames(4)
	if jaw:
		var probe := Node2D.new()
		world.add_child(probe)
		probe.global_position = boss.global_position + Vector2(30, -5)
		boss.receive_hit(DamageInfo.make(OrganicaWorm.part_max_hp(), &"recette"), probe)
		valid = valid and wc.part_broken(&"machoire")
	if hybrid:
		valid = valid and boss.become_primordial([&"musculaire"])
	boss._gap = 0.0
	var hp := boss.health.max_hp
	var outcome := await _observe(t, boss, hero, attack)
	_emit(t, "ver", {"variante": "primordial musculaire" if hybrid else ("machoire cassée" if jaw else "originel"),
		"pv_max": hp, "distance_demandee": dx}, outcome,
		valid and hp == (2025 if hybrid else 1500) and _validate_hit(outcome, attack, amount))
	await t._cleanup(world)


func _guardian(t: Node, level: StringName, tether: bool, amount: int, stage: int = OrganicaBestiary.ORIGINEL) -> void:
	var world: Node2D = t._make_world()
	var guard := OrganicaGuardian.new()
	var valid := guard.configure(stage, level)
	guard.position = Vector2(CENTER, 320)
	world.add_child(guard)
	if tether:
		var weaver := OrganicaWeaver.new()
		valid = valid and weaver.configure(OrganicaBestiary.ORIGINEL, level)
		weaver.position = Vector2(CENTER - 100, 320)
		world.add_child(weaver)
		weaver.set_physics_process(false) # pas de choc du Tisseur ; la vraie liaison est calculée séparément
		valid = valid and weaver.weave() == 1 and weaver.links.has(guard)
	var hero: Hero = t._spawn_hero(world, SABREUR, CENTER + 22)
	var outcome := await _observe(t, guard, hero, &"gardien_coup")
	_emit(t, "gardien", {"niveau": String(level), "stade": stage, "pv_max": guard.health.max_hp,
		"tisseur": tether, "multiplicateur": guard.damage_mult, "distance_demandee": 22}, outcome,
		valid and guard.slam.damage == 14 and _validate_hit(outcome, &"gardien_coup", amount))
	await t._cleanup(world)


func _observe(t: Node, foe: Enemy, hero: Hero, expected: StringName) -> Dictionary:
	var hit: Dictionary = {}
	var wind := -1
	var gap := -1.0
	var notice: float = -1.0
	var start := Engine.get_physics_frames()
	var hp0 := hero.health.hp
	hero.hurt.connect(func(info: DamageInfo) -> void:
		if hit.is_empty():
			hit["id"] = String(info.ability_id)
			hit["element"] = String(info.element)
			hit["dmg"] = hp0 - hero.health.hp
			hit["f"] = Engine.get_physics_frames() - start)
	for frame: int in 430:
		if foe.phase == Enemy.Phase.WINDUP and foe.current != null and wind < 0 and not foe.telegraph_rects().is_empty():
			wind = Engine.get_physics_frames() - start
			notice = foe.current.windup
			gap = absf(hero.global_position.x - foe.global_position.x)
		if expected == &"veine" and wind < 0:
			for node: Node in foe.get_parent().get_children():
				var hazard := node as Hazard
				if hazard != null and hazard.element == &"veine":
					wind = Engine.get_physics_frames() - start
					notice = hazard.arm_delay
					gap = absf(hero.global_position.x - foe.global_position.x)
					break
		if not hit.is_empty():
			break
		await t.get_tree().physics_frame
	return {"hit": hit, "annonce_tick": wind, "annonce_config_s": notice,
		"delai_impact_ticks": int(hit.get("f", -1)) - wind + 1 if wind >= 0 else -1, "distance_annonce": gap}


func _validate_hit(observed: Dictionary, attack: StringName, amount: int) -> bool:
	var hit: Dictionary = observed["hit"]
	return int(hit.get("dmg", -1)) == amount and (hit.get("id") == String(attack) or hit.get("element") == String(attack)) \
		and observed["annonce_tick"] >= 0 and observed["delai_impact_ticks"] > 0


func _emit(t: Node, boss: String, meta: Dictionary, measured: Dictionary, ok: bool) -> void:
	var data := meta.duplicate()
	data.merge(measured)
	data["boss"] = boss
	print("F3MESURE ", JSON.stringify(data))
	t.check(ok, "F3 %s %s" % [boss, JSON.stringify(meta)])
