extends RefCounted
## Lot 7 d'Organica : les 6 cœurs après le cœur musculaire (HRT-01).

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")


func run(t: Node) -> void:
	var seen: Dictionary = {}
	for kind: StringName in OrganicaHeart.FACTS:
		seen[OrganicaHeart.FACTS[kind]["consequence"]] = true
	t.check(seen.size() == OrganicaHeart.FACTS.size(), "HRT-01 · une conséquence distincte par cœur")
	await _test_nerves(t)
	await _test_armor(t)
	await _test_immune(t)
	await _test_acid(t)
	await _test_symbiosis(t)
	await _test_mutant(t)


func _heart(t: Node, kind: StringName, hero_x: float) -> OrganicaHeart:
	var world: Node2D = t._make_world()
	var heart := OrganicaHeart.new()
	heart.configure(kind, OrganicaHostility.DORMANCE)
	heart.position = Vector2(320, 320)
	world.add_child(heart)
	heart.set_physics_process(false)
	var hero: Hero = t._spawn_hero(world, SABREUR, hero_x)
	hero.player_slot = 1
	heart.setup_team(1)
	await t._frames(3)
	heart.target = hero
	hero.global_position.x = hero_x
	return heart


func _test_nerves(t: Node) -> void:
	var plain := await _heart(t, &"musculaire", 480.0)
	var plain_count: int = plain._zones_for(plain.shoots).size()
	await t._cleanup(plain.get_parent())
	var heart := await _heart(t, &"nerveux", 480.0)
	var zones: Array[Rect2] = heart._zones_for(heart.shoots)
	var third_far: bool = zones.size() == 3 and zones[2].position.x > 500.0
	if not third_far:
		print("  détail décharges : ", zones)
	t.check(plain_count == 2 and third_far, "HRT-01 · le cœur nerveux ajoute une troisième décharge, plus loin")
	heart.start_attack(heart.shoots)
	t.check(heart.phase == Enemy.Phase.WINDUP and heart.telegraph_rects().size() == 3,
		"HRT-01 · les trois décharges sont annoncées ensemble")
	await t._cleanup(heart.get_parent())


func _test_armor(t: Node) -> void:
	var heart := await _heart(t, &"blinde", 330.0)
	heart.phase = Enemy.Phase.IDLE
	var before: int = heart.health.hp
	heart.receive_hit(DamageInfo.make(20, &"test"), null)
	var closed_loss: int = before - heart.health.hp
	heart.health.invulnerable_time = 0.0
	heart.phase = Enemy.Phase.RECOVERY
	heart.current = heart.sweep
	before = heart.health.hp
	heart.receive_hit(DamageInfo.make(20, &"test"), null)
	var open_loss: int = before - heart.health.hp
	t.check(closed_loss == 5 and open_loss == 20,
		"HRT-01 · le cœur blindé encaisse 1/4 des coups, et tout pendant ses ouvertures (%d, %d)" % [closed_loss, open_loss])
	heart.health.invulnerable_time = 0.0
	heart.phase = Enemy.Phase.IDLE
	before = heart.health.hp
	heart.receive_hit(DamageInfo.make(2, &"test"), null)
	t.check(before - heart.health.hp == 1, "HRT-01 · un petit coup traverse toujours l'armure (1 PV)")
	await t._cleanup(heart.get_parent())


func _test_immune(t: Node) -> void:
	var heart := await _heart(t, &"immunitaire", 400.0)
	var counts: Array[int] = []
	for done: int in [0, 2, 4, 8]:
		heart.series = done
		counts.append(heart._zones_for(heart.shoots).size())
	t.check(counts == [2, 3, 4, 4], "HRT-01 · le cœur immunitaire ajoute des décharges toutes les 2 séries, 4 au plus (%s)" % [counts])
	heart.series = 0
	heart.start_attack(heart.sweep if heart.choose_attack() == heart.sweep else heart.shoots)
	heart._on_attack_finished()
	t.check(heart.series == 1, "HRT-01 · une série terminée est comptée")
	await t._cleanup(heart.get_parent())


func _test_acid(t: Node) -> void:
	var heart := await _heart(t, &"corrosif", 480.0)
	heart.start_attack(heart.shoots)
	var started: bool = heart.phase == Enemy.Phase.WINDUP
	# Le héros quitte les décharges avant l'impact.
	var hero: Hero = heart.target
	hero.global_position.x = 60.0
	await t._frames(2)
	heart._enter_active()
	heart._enter_recovery()
	await t._frames(1)
	var puddles: Array[Hazard] = []
	for node: Node in heart.get_tree().get_nodes_in_group(&"hazards"):
		var hazard := node as Hazard
		if is_instance_valid(hazard) and hazard.element == OrganicaHeart.ACID:
			puddles.append(hazard)
	var fair: bool = puddles.size() == 2
	for puddle: Hazard in puddles:
		fair = fair and puddle.rect.size.y == OrganicaHeart.ACID_HEIGHT and puddle.arm_delay == OrganicaHeart.ACID_ARM \
			and puddle.duration == OrganicaHeart.ACID_LIFE
	t.check(started and fair, "HRT-01 · le cœur corrosif laisse 2 flaques d'acide au pied des décharges (%d)" % puddles.size())
	var under: Rect2 = hero._body_rect()
	t.check(heart.lay_acid(Rect2(under.position.x, under.end.y - 8.0, under.size.x, 8.0)) == null,
		"HRT-01 · jamais de flaque sous un héros")
	await t._cleanup(heart.get_parent())


func _test_symbiosis(t: Node) -> void:
	var heart := await _heart(t, &"symbiotique", 480.0)
	var world := heart.get_parent()
	# Un monstre lié près du cœur, un autre trop loin.
	var near := OrganicaHeart.new()
	near.position = Vector2(400, 320)
	world.add_child(near)
	near.set_physics_process(false)
	var far := OrganicaHeart.new()
	far.position = Vector2(320 + OrganicaHeart.LINK_RANGE + 80.0, 320)
	world.add_child(far)
	far.set_physics_process(false)
	await t._frames(2)
	near.health.hp = 100
	far.health.hp = 100
	heart.health.hp = 100
	heart.current = heart.shoots
	heart._on_attack_finished()
	t.check(near.health.hp == 160 and far.health.hp == 100 and heart.health.hp == 100,
		"HRT-01 · le cœur symbiotique soigne les monstres proches (+10 %%), ni les lointains ni lui-même (%d, %d, %d)" % [
			near.health.hp, far.health.hp, heart.health.hp])
	await t._cleanup(world)


func _test_mutant(t: Node) -> void:
	var picks: Dictionary = {}
	var distinct: bool = true
	for run_seed: int in range(1, 40):
		var pair: Array[StringName] = OrganicaHeart.mutant_traits(run_seed)
		distinct = distinct and pair.size() == 2 and pair[0] != pair[1]
		picks[pair[0]] = true
		picks[pair[1]] = true
	t.check(distinct and picks.size() >= 5 and OrganicaHeart.mutant_traits(7) == OrganicaHeart.mutant_traits(7),
		"HRT-01 · le cœur mutant tire 2 propriétés distinctes, toujours les mêmes pour une graine")
	var refused := OrganicaHeart.new()
	var same: Array[StringName] = [&"nerveux", &"nerveux"]
	var alone: Array[StringName] = [&"nerveux"]
	t.check(not refused.configure(&"mutant", OrganicaHostility.DORMANCE, same)
		and not refused.configure(&"mutant", OrganicaHostility.DORMANCE, alone)
		and not refused.configure(&"nerveux", OrganicaHostility.DORMANCE, alone),
		"HRT-01 · refus d'un mutant mal formé")
	refused.free()
	var world: Node2D = t._make_world()
	var heart := OrganicaHeart.new()
	var borrowed: Array[StringName] = [&"nerveux", &"blinde"]
	t.check(heart.configure(&"mutant", OrganicaHostility.DORMANCE, borrowed), "HRT-01 · cœur mutant nerveux et blindé")
	heart.position = Vector2(320, 320)
	world.add_child(heart)
	heart.set_physics_process(false)
	var hero: Hero = t._spawn_hero(world, SABREUR, 480.0)
	hero.player_slot = 1
	heart.setup_team(1)
	await t._frames(3)
	heart.target = hero
	hero.global_position.x = 480.0
	var zones: int = heart._zones_for(heart.shoots).size()
	heart.phase = Enemy.Phase.IDLE
	var before: int = heart.health.hp
	heart.receive_hit(DamageInfo.make(20, &"test"), null)
	var expected: Array[StringName] = [&"chocs", &"fragilite"]
	t.check(zones == 3 and before - heart.health.hp == 5 and heart.consequences() == expected,
		"HRT-01 · le mutant combine les 2 propriétés et leurs 2 conséquences")
	await t._cleanup(world)
