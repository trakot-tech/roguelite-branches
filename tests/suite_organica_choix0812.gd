extends RefCounted
## Choix de l'utilisateur du 08/12 (relecture ChatGPT, écarts 4, 5 et 6 du cahier) :
## 4 = les yeux du Ver, 5 = les attaques prises par les boss hybrides, 6 = les 3 phases du Cœur primordial.

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")


func run(t: Node) -> void:
	await _test_eyes(t)
	await _test_worm_takes_powers(t)
	await _test_parasite_takes_attacks(t)
	await _test_primordial_phases(t)


func _list(values: Array) -> Array[StringName]:
	var result: Array[StringName] = []
	result.assign(values)
	return result


func _fighting_worm() -> OrganicaWorm:
	var worm := OrganicaWorm.create(1, 3)
	worm.state = OrganicaWorm.FIGHTING
	return worm


func _worm_boss(world: Node2D, state: OrganicaWorm, x: float) -> OrganicaWormBoss:
	var boss := OrganicaWormBoss.new()
	boss.configure_worm(state)
	boss.position = Vector2(x, 320)
	world.add_child(boss)
	boss.set_physics_process(false)
	return boss


func _break(state: OrganicaWorm, part: StringName) -> void:
	state.part_hp[part] = 0
	state.materials.append(OrganicaWorm.PARTS[part]["material"])


## 4 : sans yeux, il vise où était sa cible 0,8 s plus tôt.
func _test_eyes(t: Node) -> void:
	var world: Node2D = t._make_world()
	var state := _fighting_worm()
	var boss := _worm_boss(world, state, 200.0)
	var hero: Hero = t._spawn_hero(world, SABREUR, 500.0)
	await t._frames(3)
	boss.target = hero
	var now: float = boss._clock
	boss._seen.assign([Vector2(now - 1.0, 400.0), Vector2(now - 0.7, 450.0), Vector2(now, 500.0)])
	var sharp: float = boss.aim_x()
	_break(state, &"yeux")
	var blind: float = boss.aim_x()
	var zones: Array[Rect2] = boss._zones_for(boss.shoots)
	t.check(is_equal_approx(sharp, hero.global_position.x) and is_equal_approx(blind, 450.0)
		and not zones.is_empty() and absf(zones[0].get_center().x - 450.0) <= 1.0 and is_equal_approx(boss.tracking(), 0.5),
		"VER-04 · yeux cassés : il vise où était le héros 0,8 s plus tôt (visée %.0f, colonne %.0f)"
		% [blind, zones[0].get_center().x if not zones.is_empty() else -1.0])
	await t._cleanup(world)


## 5 : le Ver primordial prend les pouvoirs actifs du Cœur.
func _test_worm_takes_powers(t: Node) -> void:
	var world: Node2D = t._make_world()
	var state := _fighting_worm()
	var boss := _worm_boss(world, state, 320.0)
	await t._frames(2)
	var sweep_before: int = boss.sweep.damage
	var took: bool = boss.become_primordial(_list([&"nerveux", &"blinde", &"musculaire", &"inconnu"]))
	t.check(took and boss.stolen.size() == 3 and not boss.stolen.has(&"inconnu") and boss.eruption_columns() == 3
		and boss.sweep.damage == int(round(int(round(sweep_before * 1.2)) * 1.2)),
		"BOS-03 · Ver primordial : pouvoirs du Cœur pris (colonne en plus, balayage plus fort), pouvoir inconnu ignoré")
	boss.health.invulnerable_time = 0.0
	boss.phase = Enemy.Phase.IDLE
	var before: int = boss.health.hp
	boss.receive_hit(DamageInfo.make(100, &"test"), null)
	var armored: int = before - boss.health.hp
	boss.health.invulnerable_time = 0.0
	boss.phase = Enemy.Phase.RECOVERY
	before = boss.health.hp
	boss.receive_hit(DamageInfo.make(100, &"test"), null)
	t.check(armored == 50 and before - boss.health.hp == 100,
		"BOS-03 · armure prise à un cœur blindé : moitié des dégâts, sauf pendant sa récupération (%d puis %d)"
		% [armored, before - boss.health.hp])
	await t._cleanup(world)


## 5 : le Cœur parasitaire prend la morsure du Ver, avec ses blessures.
func _test_parasite_takes_attacks(t: Node) -> void:
	var world: Node2D = t._make_world()
	var whole := OrganicaPrimordial.new()
	whole.configure_primordial(_list([&"musculaire"]), _list([]), OrganicaHostility.AGONIE)
	whole.position = Vector2(200, 320)
	world.add_child(whole)
	whole.set_physics_process(false)
	var hurt := OrganicaPrimordial.new()
	hurt.configure_primordial(_list([&"musculaire"]), _list([]), OrganicaHostility.AGONIE)
	hurt.position = Vector2(500, 320)
	world.add_child(hurt)
	hurt.set_physics_process(false)
	var hero: Hero = t._spawn_hero(world, SABREUR, 230.0)
	await t._frames(3)
	var columns_before: int = whole.extra_columns()
	whole.become_parasite(_fighting_worm())
	var wounded := _fighting_worm()
	_break(wounded, &"machoire")
	_break(wounded, &"pointes")
	hurt.become_parasite(wounded)
	t.check(whole.stolen_bite != null and whole.stolen_bite.damage == int(round(OrganicaWormBoss.BASE_BITE * 1.2))
		and whole.extra_columns() == columns_before + 1,
		"BOS-03 · Cœur parasitaire : morsure du Ver (+20 %%) et une décharge de plus (pointes intactes)")
	t.check(hurt.stolen_bite.damage == int(round(int(round(OrganicaWormBoss.BASE_BITE * 0.7)) * 1.2))
		and hurt.extra_columns() == columns_before,
		"BOS-03 · Ver blessé : morsure à 70 %% (mâchoire cassée), pas de décharge en plus (pointes cassées) (%d)"
		% hurt.stolen_bite.damage)
	whole.target = hero
	whole.facing = 1
	t.check(whole.choose_attack() == whole.stolen_bite and not whole._zones_for(whole.stolen_bite).is_empty()
		and whole.attack_by_id(&"parasite_morsure") == whole.stolen_bite,
		"BOS-03 · Cœur parasitaire : il mord le héros au contact, et l'attaque est reconnue sur le réseau")
	await t._cleanup(world)


## 6 : sur place, puis il marche vers sa cible, puis l'arène attaque.
func _test_primordial_phases(t: Node) -> void:
	var world: Node2D = t._make_world()
	var heart := OrganicaPrimordial.new()
	heart.configure_primordial(_list([&"musculaire"]), _list([&"nerveux"]), OrganicaHostility.AGONIE)
	heart.position = Vector2(200, 320)
	world.add_child(heart)
	heart.set_physics_process(false)
	var hero: Hero = t._spawn_hero(world, SABREUR, 450.0)
	await t._frames(3)
	heart.target = hero
	heart._move_idle(0.5)
	var still: bool = heart.behavior() == &"suspendu" and is_zero_approx(heart.velocity.x)
	heart.health.hp = int(heart.health.max_hp * 0.6)
	heart.check_tier()
	heart._move_idle(0.5)
	var walks: bool = heart.behavior() == &"mobile" and heart.velocity.x > 0.0
	heart.health.hp = int(heart.health.max_hp * 0.3)
	heart.check_tier()
	heart._move_idle(0.5)
	t.check(still and walks and heart.behavior() == &"arene" and is_zero_approx(heart.velocity.x),
		"BOS-02 · phases du Cœur primordial : sur place, puis il marche vers le héros, puis il s'arrête")
	var before: int = world.get_tree().get_nodes_in_group(&"hazards").size()
	heart._phase_pose_until = 0.0
	heart._vein_wait = 0.05
	heart._pulse_arena(0.1)
	var veins: Array[Node] = world.get_tree().get_nodes_in_group(&"hazards")
	var vein: Hazard = veins.back() as Hazard if veins.size() > before else null
	t.check(vein != null and vein.element == OrganicaPrimordial.VEIN
		and is_equal_approx(vein.arm_delay, OrganicaPrimordial.VEIN_ARM)
		and absf(vein.rect.get_center().x - hero.global_position.x) <= 1.0
		and heart.element_immunities.has(OrganicaPrimordial.VEIN),
		"BOS-02 · phase 3 : une veine sort du sol sous le héros, annoncée avant de blesser, sans blesser le cœur")
	await t._cleanup(world)
