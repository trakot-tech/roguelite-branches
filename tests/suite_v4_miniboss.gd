extends RefCounted

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const KIND: StringName = &"mini_boss_puits"


func run(t: Node) -> void:
	t.check(not Bestiary.MINIBOSSES.has(KIND), "Mini-boss des Puits : absent du tirage historique")
	await _check_encounter(t, 30.0, &"puits_balayage", true)
	await _check_encounter(t, 65.0, &"puits_eau_noire", false)


func _check_encounter(t: Node, gap: float, attack_id: StringName, check_defeat: bool) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, SABREUR, 100.0)
	hero.health.max_hp = 999
	hero.health.reset()
	var boss: MiniBossPuits = Bestiary.create(KIND, Beast.Variant.ELITE) as MiniBossPuits
	t.check(boss != null, "Mini-boss des Puits : création par son identifiant")
	if boss == null:
		await t._cleanup(world)
		return
	boss.position = Vector2(100.0 + gap, t.FLOOR_Y)
	world.add_child(boss)
	t.check(boss.is_inside_tree() and boss.is_in_group(&"beasts") and boss.is_alive()
		and boss.species == KIND and boss.variant == Beast.Variant.NORMAL and boss.health.hp == 280,
		"Mini-boss des Puits : apparaît vivant, sans variante élite")
	await _check_attack(t, hero, boss, attack_id)
	if check_defeat:
		_check_second_phase_and_defeat(t, boss)
	await t._cleanup(world)


func _check_attack(t: Node, hero: Hero, boss: MiniBossPuits, attack_id: StringName) -> void:
	var hp_before: int = hero.health.hp
	var warning: Rect2 = Rect2()
	var warning_frames: int = 0
	var announced_hit: bool = false
	for i: int in 180:
		await t._frames(1)
		var threats: Array[Dictionary] = boss.get_threats()
		if boss.phase == Enemy.Phase.WINDUP and threats.size() == 1 and boss.current.id == attack_id:
			if float(threats[0]["time_to_hit"]) > 0.0:
				if warning_frames == 0:
					warning = threats[0]["rect"]
				warning_frames += 1
		if hero.health.hp < hp_before:
			announced_hit = boss.phase == Enemy.Phase.ACTIVE and threats.size() == 1 and boss.current.id == attack_id \
				and warning.is_equal_approx(threats[0]["rect"])
			break
	t.check(warning_frames > 1 and warning.has_area(), "Mini-boss des Puits : %s est annoncé" % attack_id)
	t.check(announced_hit, "Mini-boss des Puits : %s touche après l'annonce, dans la zone annoncée" % attack_id)


func _check_second_phase_and_defeat(t: Node, boss: MiniBossPuits) -> void:
	var defeats: Array[Enemy] = []
	boss.defeated.connect(func(enemy: Enemy) -> void: defeats.append(enemy))
	var windup: float = boss.sweep.windup
	var recovery: float = boss.recovery_time(boss.sweep)
	boss.receive_hit(DamageInfo.make(int(boss.health.max_hp * 0.5), &"test_miniboss"), null)
	t.check(boss.health.hp * 2 == boss.health.max_hp and not boss.in_second_phase(),
		"Mini-boss des Puits : reste en phase 1 à la moitié des PV")
	boss.receive_hit(DamageInfo.make(1, &"test_miniboss"), null)
	t.check(boss.in_second_phase() and boss.recovery_time(boss.sweep) < recovery
		and is_equal_approx(boss.sweep.windup, windup),
		"Mini-boss des Puits : récupération raccourcie sous la moitié, annonce conservée")
	var fatal: DamageInfo = DamageInfo.make(9999, &"test_miniboss")
	var killed: bool = boss.receive_hit(fatal, null)
	var repeated: bool = boss.receive_hit(fatal, null)
	t.check(killed and boss.health.hp == 0 and not boss.is_alive() and not repeated
		and defeats.size() == 1 and defeats[0] == boss,
		"Mini-boss des Puits : meurt et émet sa propre défaite une seule fois")
