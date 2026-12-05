extends RefCounted

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const KIND: StringName = &"mini_boss_foret"
const BIOME: StringName = &"biome_foret"


func run(t: Node) -> void:
	var definition: Dictionary = WorldGraph.biome(BIOME)
	var kind: Variant = definition.get("mini_boss_id", &"")
	t.check(kind is StringName and kind == KIND, "Souche : identifiant attendu dans le graphe de la Forêt")
	var fauna: Dictionary = BiomeFauna.BIOMES.get(BIOME, {})
	var species: Variant = fauna.get("species", {})
	t.check(species is Dictionary and not species.is_empty() and not species.has(KIND)
		and not Bestiary.SPECIES.has(KIND) and not Bestiary.MINIBOSSES.has(KIND),
		"Souche : absente de la faune de la Forêt et des tirages historiques")
	await _check_encounter(t, 40.0, &"foret_racines_jumelles",
		[Rect2(-58, -20, 34, 20), Rect2(24, -20, 34, 20)], true, false)
	await _check_encounter(t, 85.0, &"foret_poche_de_spores", [Rect2(-18, -46, 36, 46)], false, false)
	await _check_encounter(t, 85.0, &"foret_poche_de_spores", [Rect2(-18, -46, 36, 46)], false, true)


func _check_encounter(t: Node, gap: float, attack_id: StringName, relative_zones: Array[Rect2],
		check_defeat: bool, leave_zone: bool) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, SABREUR, 100.0)
	var creature: Beast = Bestiary.create(KIND, Beast.Variant.ELITE)
	var boss := creature as MiniBossForet
	t.check(boss != null, "Souche : le bestiaire charge la créature par son identifiant")
	if boss == null:
		if creature != null:
			creature.free()
		await t._cleanup(world)
		return
	boss.position = Vector2(100.0 + gap, t.FLOOR_Y)
	world.add_child(boss)
	t.check(boss.is_in_group(&"beasts") and boss.is_alive() and boss.species == KIND
		and boss.variant == Beast.Variant.NORMAL and boss.health.hp == 280 and boss.attacks().size() == 2,
		"Souche : deux attaques, 280 PV et aucune variante élite")
	await _check_attack(t, hero, boss, attack_id, relative_zones, leave_zone)
	if check_defeat:
		_check_second_phase_and_defeat(t, boss)
	await t._cleanup(world)


func _check_attack(t: Node, hero: Hero, boss: MiniBossForet, attack_id: StringName,
		relative_zones: Array[Rect2], leave_zone: bool) -> void:
	var hp_before: int = hero.health.hp
	var initial_hero_x: float = hero.global_position.x
	var origin: Vector2 = Vector2.ZERO
	var warning_frames: int = 0
	var stable_zones: bool = true
	var saw_active: bool = false
	var reached_recovery: bool = false
	for i: int in 180:
		await t._frames(1)
		if boss.phase == Enemy.Phase.RECOVERY:
			reached_recovery = true
			break
		if boss.phase != Enemy.Phase.WINDUP and boss.phase != Enemy.Phase.ACTIVE:
			continue
		var threats: Array[Dictionary] = boss.get_threats()
		var winding_up: bool = boss.phase == Enemy.Phase.WINDUP
		if winding_up and warning_frames == 0:
			origin = boss.global_position
			if attack_id == &"foret_poche_de_spores":
				origin.x = initial_hero_x
		if boss.current == null or boss.current.id != attack_id \
				or not _match_threats(threats, origin, relative_zones, winding_up):
			stable_zones = false
			break
		if winding_up:
			if hero.health.hp != hp_before:
				stable_zones = false
				break
			warning_frames += 1
			if leave_zone and warning_frames == 2:
				hero.global_position.x -= 50.0
		else:
			saw_active = true
	t.check(warning_frames > 1 and stable_zones and saw_active and reached_recovery,
		"Souche : %s annonce des zones fixes qui restent les mêmes pendant le coup" % attack_id)
	if leave_zone:
		t.check(reached_recovery and hero.health.hp == hp_before,
			"Souche : les spores restent à l'endroit annoncé si le héros s'éloigne")
	else:
		var spec: AttackSpec = boss.attack_by_id(attack_id)
		t.check(reached_recovery and spec != null and hp_before - hero.health.hp == spec.damage,
			"Souche : %s inflige les dégâts d'un seul impact avant la récupération" % attack_id)


func _match_threats(threats: Array[Dictionary], origin: Vector2, relative_zones: Array[Rect2],
		winding_up: bool) -> bool:
	if threats.size() != relative_zones.size():
		return false
	for index: int in relative_zones.size():
		var time_to_hit: Variant = threats[index].get("time_to_hit", -1.0)
		var zone: Variant = threats[index].get("rect", Rect2())
		if time_to_hit is not float or zone is not Rect2:
			return false
		var relative_zone: Rect2 = relative_zones[index]
		var expected := Rect2(origin + relative_zone.position, relative_zone.size)
		if not expected.is_equal_approx(zone):
			return false
		if (winding_up and time_to_hit <= 0.0) or (not winding_up and not is_zero_approx(time_to_hit)):
			return false
	return true


func _check_second_phase_and_defeat(t: Node, boss: MiniBossForet) -> void:
	var quest := ReaperQuest.new()
	var puits_award: bool = quest.record_miniboss(&"biome_puits", &"mini_boss_puits")
	var cretes_award: bool = quest.record_miniboss(&"biome_cretes", &"mini_boss_cretes")
	var defeats: Array[Enemy] = []
	var awards: Array[bool] = []
	boss.defeated.connect(func(enemy: Enemy) -> void:
		var creature := enemy as Beast
		if creature != null:
			defeats.append(creature)
			awards.append(quest.record_miniboss(BIOME, creature.species))
	)
	var roots_windup: float = boss.roots.windup
	var spores_windup: float = boss.spores.windup
	boss.receive_hit(DamageInfo.make(140, &"test_miniboss"), null)
	t.check(boss.health.hp * 2 == boss.health.max_hp and not boss.in_second_phase()
		and is_equal_approx(boss.recovery_time(boss.roots), boss.roots.recovery)
		and is_equal_approx(boss.recovery_time(boss.spores), boss.spores.recovery),
		"Souche : récupérations normales à exactement mi-vie")
	boss.receive_hit(DamageInfo.make(1, &"test_miniboss"), null)
	t.check(boss.health.hp == 139 and boss.in_second_phase()
		and is_equal_approx(boss.recovery_time(boss.roots), boss.roots.recovery * 0.75)
		and is_equal_approx(boss.recovery_time(boss.spores), boss.spores.recovery * 0.75)
		and is_equal_approx(boss.roots.windup, roots_windup)
		and is_equal_approx(boss.spores.windup, spores_windup),
		"Souche : récupérations réduites de 25 % sous la moitié, annonces conservées")
	t.check(puits_award and cretes_award and quest.souls_count() == 2 and not quest.sanctuary_open()
		and defeats.is_empty() and awards.is_empty(),
		"Souche : tant qu'elle vit, les deux premières âmes ne suffisent pas à ouvrir le Sanctuaire")
	var fatal: DamageInfo = DamageInfo.make(9999, &"test_miniboss")
	var killed: bool = boss.receive_hit(fatal, null)
	var repeated: bool = boss.receive_hit(fatal, null)
	t.check(killed and boss.health.hp == 0 and not boss.is_alive() and not repeated
		and defeats.size() == 1 and defeats[0] == boss,
		"Souche : une seule émission de sa propre défaite")
	var duplicate_award: bool = quest.record_miniboss(BIOME, KIND)
	t.check(awards.size() == 1 and awards[0] and not duplicate_award and quest.souls_count() == 3
		and quest.sanctuary_open() and not quest.reaper_unlocked(),
		"Souche : sa défaite donne la troisième âme et ouvre le Sanctuaire une seule fois")
