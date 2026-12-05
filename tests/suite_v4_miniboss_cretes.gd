extends RefCounted

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const KIND: StringName = &"mini_boss_cretes"
const BIOME: StringName = &"biome_cretes"


func run(t: Node) -> void:
	var definition: Dictionary = WorldGraph.biome(BIOME)
	var kind: Variant = definition.get("mini_boss_id")
	var status: Variant = definition.get("status")
	t.check(kind is StringName and kind == KIND and status is StringName and status == &"a_venir",
		"Guetteur : identifiant du graphe résolu pour les Crêtes à venir")
	t.check(not Bestiary.MINIBOSSES.has(KIND) and not Bestiary.SPECIES.has(KIND)
		and not BiomeFauna.BIOMES[BIOME]["species"].has(KIND),
		"Guetteur : exclu des tirages historiques et de la faune des Crêtes")
	await _check_encounter(t, 24.0, &"cretes_ascendance", Rect2(-34.0, -100.0, 68.0, 100.0), true)
	await _check_encounter(t, 65.0, &"cretes_rafale", Rect2(-110.0, -46.0, 108.0, 30.0), false)


func _check_encounter(t: Node, gap: float, attack_id: StringName, relative_zone: Rect2, check_defeat: bool) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, SABREUR, 100.0)
	var boss: MiniBossCretes = Bestiary.create(KIND, Beast.Variant.ELITE) as MiniBossCretes
	t.check(hero != null and boss != null, "Guetteur : héros et créature instanciés")
	if hero == null or boss == null:
		if boss != null:
			boss.free()
		await t._cleanup(world)
		return
	boss.position = Vector2(100.0 + gap, t.FLOOR_Y)
	world.add_child(boss)
	t.check(boss.is_in_group(&"beasts") and boss.is_alive() and boss.species == KIND
		and boss.variant == Beast.Variant.NORMAL and boss.health.hp == 280 and boss.attacks().size() == 2,
		"Guetteur : deux attaques, 280 PV et aucune variante élite")
	await _check_attack(t, hero, boss, attack_id, relative_zone)
	if check_defeat:
		_check_second_phase_and_defeat(t, boss)
	await t._cleanup(world)


func _check_attack(t: Node, hero: Hero, boss: MiniBossCretes, attack_id: StringName, relative_zone: Rect2) -> void:
	var hp_before: int = hero.health.hp
	var warning: Rect2 = Rect2()
	var warning_frames: int = 0
	var stable_warning: bool = true
	var announced_hit: bool = false
	for i: int in 180:
		await t._frames(1)
		var threats: Array[Dictionary] = boss.get_threats()
		if threats.size() != 1 or boss.current == null or boss.current.id != attack_id:
			if hero.health.hp < hp_before:
				break
			continue
		var time_to_hit: Variant = threats[0].get("time_to_hit")
		var zone: Variant = threats[0].get("rect")
		if time_to_hit is not float or zone is not Rect2:
			break
		if hero.health.hp < hp_before:
			announced_hit = boss.phase == Enemy.Phase.ACTIVE and is_zero_approx(time_to_hit) \
				and warning.is_equal_approx(zone) and hp_before - hero.health.hp == boss.current.damage
			break
		if boss.phase == Enemy.Phase.WINDUP and time_to_hit > 0.0:
			if warning_frames == 0:
				warning = zone
			var expected := Rect2(boss.global_position + relative_zone.position, relative_zone.size)
			stable_warning = stable_warning and warning.is_equal_approx(zone) and expected.is_equal_approx(zone)
			warning_frames += 1
	t.check(warning_frames > 1 and stable_warning, "Guetteur : %s annonce une zone fixe de la forme attendue" % attack_id)
	t.check(announced_hit, "Guetteur : %s inflige ses dégâts dans la zone annoncée après la préparation" % attack_id)


func _check_second_phase_and_defeat(t: Node, boss: MiniBossCretes) -> void:
	var quest := ReaperQuest.new()
	var defeats: Array[Enemy] = []
	var awards: Array[bool] = []
	boss.defeated.connect(func(enemy: Enemy) -> void:
		var creature := enemy as Beast
		if creature != null:
			defeats.append(creature)
			awards.append(quest.record_miniboss(BIOME, creature.species))
	)
	var updraft_windup: float = boss.updraft.windup
	var gust_windup: float = boss.gust.windup
	boss.receive_hit(DamageInfo.make(int(boss.health.max_hp * 0.5), &"test_miniboss"), null)
	t.check(boss.health.hp * 2 == boss.health.max_hp and not boss.in_second_phase()
		and is_equal_approx(boss.recovery_time(boss.updraft), boss.updraft.recovery)
		and is_equal_approx(boss.recovery_time(boss.gust), boss.gust.recovery)
		and quest.souls_count() == 0,
		"Guetteur : à mi-vie, récupérations normales et aucune âme")
	boss.receive_hit(DamageInfo.make(1, &"test_miniboss"), null)
	t.check(boss.in_second_phase()
		and is_equal_approx(boss.recovery_time(boss.updraft), boss.updraft.recovery * 0.75)
		and is_equal_approx(boss.recovery_time(boss.gust), boss.gust.recovery * 0.75)
		and is_equal_approx(boss.updraft.windup, updraft_windup)
		and is_equal_approx(boss.gust.windup, gust_windup),
		"Guetteur : récupérations réduites de 25 % sous la moitié, annonces conservées")
	var fatal: DamageInfo = DamageInfo.make(9999, &"test_miniboss")
	var killed: bool = boss.receive_hit(fatal, null)
	var repeated: bool = boss.receive_hit(fatal, null)
	t.check(killed and boss.health.hp == 0 and not boss.is_alive() and not repeated
		and defeats.size() == 1 and defeats[0] == boss,
		"Guetteur : une seule émission de sa propre défaite")
	var duplicate_award: bool = quest.record_miniboss(BIOME, KIND)
	t.check(awards.size() == 1 and awards[0] and not duplicate_award and quest.souls_count() == 1,
		"Guetteur : la défaite attribue exactement une âme des Crêtes")
