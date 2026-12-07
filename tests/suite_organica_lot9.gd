extends RefCounted
## Lot 9 d'Organica : espèces en combat (MOB-01, MOB-02).

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")


func run(t: Node) -> void:
	await _test_crawler(t)
	await _test_split(t)
	await _test_eye(t)
	await _test_guardian(t)
	await _test_leech(t)
	await _test_antibody(t)
	await _test_maw(t)


func _spawn(world: Node2D, beast: OrganicaBeast, x: float) -> void:
	beast.position = Vector2(x, 320)
	world.add_child(beast)
	beast.set_physics_process(false)


func _test_crawler(t: Node) -> void:
	var world: Node2D = t._make_world()
	var plain := OrganicaCrawler.new()
	var mutated := OrganicaCrawler.new()
	t.check(not plain.configure(5, OrganicaHostility.DORMANCE) and not plain.configure(0, &"rage"),
		"MOB-01 · refus d'un stade ou d'un niveau inconnu")
	plain.configure(OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE)
	mutated.configure(OrganicaBestiary.ABOMINATION, OrganicaHostility.AGRESSION)
	_spawn(world, plain, 200.0)
	_spawn(world, mutated, 200.0)
	await t._frames(2)
	t.check(plain.health.max_hp == 30 and mutated.health.max_hp == 56,
		"MOB-01 · les PV suivent le stade et l'hostilité (30 et 56 : %d, %d)" % [plain.health.max_hp, mutated.health.max_hp])
	t.check(plain._pick_attack(Vector2(10, 0)) == plain.bite and plain._pick_attack(Vector2(100, 0)) == null,
		"MOB-01 · le rampant Originel mord au contact et ne bondit pas")
	mutated.facing = 1
	t.check(mutated._pick_attack(Vector2(100, 0)) == mutated.leap,
		"MOB-01 · le rampant muté bondit vers un héros à moyenne distance")
	await t._cleanup(world)


func _test_split(t: Node) -> void:
	var world: Node2D = t._make_world()
	var big := OrganicaCrawler.new()
	big.configure(OrganicaBestiary.ABOMINATION, OrganicaHostility.AGONIE)
	_spawn(world, big, 300.0)
	var small := OrganicaCrawler.new()
	small.configure(OrganicaBestiary.MUTE, OrganicaHostility.IRRITATION)
	_spawn(world, small, 100.0)
	await t._frames(2)
	big._die()
	big._die()
	small._die()
	await t._frames(2)
	var children: Array[OrganicaCrawler] = []
	for node: Node in world.get_children():
		var crawler := node as OrganicaCrawler
		if crawler != null and crawler != big and crawler != small:
			children.append(crawler)
	var fair: bool = children.size() == 2
	for child: OrganicaCrawler in children:
		fair = fair and not child.can_split and child.stage == OrganicaBestiary.ORIGINEL and child.is_alive()
	t.check(fair, "MOB-01 · l'Abomination se divise en 2 petits à sa mort, une seule fois (%d)" % children.size())
	if children.size() > 0:
		children[0]._die()
		await t._frames(2)
	var after: int = 0
	for node: Node in world.get_children():
		if node is OrganicaCrawler:
			after += 1
	t.check(after == 4, "MOB-01 · les petits ne se divisent pas à leur tour")
	await t._cleanup(world)


func _test_eye(t: Node) -> void:
	var world: Node2D = t._make_world()
	var calm := OrganicaEye.new()
	calm.configure(OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE)
	_spawn(world, calm, 300.0)
	var angry := OrganicaEye.new()
	angry.configure(OrganicaBestiary.ABOMINATION, OrganicaHostility.AGRESSION)
	_spawn(world, angry, 300.0)
	var buddy := OrganicaCrawler.new()
	buddy.configure(OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE)
	_spawn(world, buddy, 380.0)
	var far := OrganicaCrawler.new()
	far.configure(OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE)
	_spawn(world, far, 300.0 + OrganicaEye.ALERT_RANGE + 60.0)
	var hero: Hero = t._spawn_hero(world, SABREUR, 100.0)
	await t._frames(2)
	t.check(calm.move_speed == 0.0 and calm._pick_attack(Vector2(-150, 0)) == null,
		"MOB-01 · l'Œil Originel ne bouge pas et ne tire pas")
	calm.target = hero
	var alerted: int = calm.alert_allies()
	t.check(buddy.target == hero and far.target != hero and alerted >= 1,
		"MOB-01 · l'Œil alerte les monstres proches, pas les lointains")
	angry.facing = -1
	t.check(angry._pick_attack(Vector2(-250, 0)) == angry.ray and angry._pick_attack(Vector2(-350, 0)) == null,
		"MOB-01 · l'Œil en Abomination tire un rayon de 300 px")
	var beam: Rect2 = angry.ray_rect()
	t.check(beam.size.x == 300.0 and beam.end.x == 300.0 and beam.size.y == OrganicaEye.RAY_HEIGHT,
		"MOB-02 · le rayon est étroit et part de l'Œil vers le héros")
	await t._cleanup(world)


func _test_guardian(t: Node) -> void:
	var world: Node2D = t._make_world()
	var guard := OrganicaGuardian.new()
	guard.configure(OrganicaBestiary.MUTE, OrganicaHostility.IRRITATION)
	_spawn(world, guard, 300.0)
	var brute := OrganicaGuardian.new()
	brute.configure(OrganicaBestiary.ABOMINATION, OrganicaHostility.AGRESSION)
	_spawn(world, brute, 300.0)
	var plain := OrganicaGuardian.new()
	plain.configure(OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE)
	_spawn(world, plain, 300.0)
	await t._frames(2)
	guard.phase = Enemy.Phase.IDLE
	var before: int = guard.health.hp
	guard.receive_hit(DamageInfo.make(20, &"test"), null)
	var closed: int = before - guard.health.hp
	guard.health.invulnerable_time = 0.0
	guard.phase = Enemy.Phase.RECOVERY
	before = guard.health.hp
	guard.receive_hit(DamageInfo.make(20, &"test"), null)
	var opened: int = before - guard.health.hp
	t.check(closed == 10 and opened == 20 and not plain.armored(),
		"MOB-02 · le Gardien muté encaisse moitié moins, sauf après son coup (%d, %d)" % [closed, opened])
	brute.facing = 1
	var zones: Array[Rect2] = brute.slam_rects()
	t.check(plain.slam_rects().size() == 1 and zones.size() == 2
		and is_equal_approx(zones[0].get_center().x - 300.0, 300.0 - zones[1].get_center().x),
		"MOB-01 · le Gardien en Abomination frappe aussi derrière lui")
	await t._cleanup(world)


func _test_leech(t: Node) -> void:
	var world: Node2D = t._make_world()
	var plain := OrganicaLeech.new()
	plain.configure(OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE)
	_spawn(world, plain, 300.0)
	var mutated := OrganicaLeech.new()
	mutated.configure(OrganicaBestiary.MUTE, OrganicaHostility.IRRITATION)
	_spawn(world, mutated, 300.0)
	var worst := OrganicaLeech.new()
	worst.configure(OrganicaBestiary.ABOMINATION, OrganicaHostility.AGRESSION)
	_spawn(world, worst, 300.0)
	await t._frames(2)
	t.check(plain._pick_attack(Vector2(10, 0)) == plain.bite and plain._pick_attack(Vector2(100, 0)) == null
		and mutated._pick_attack(Vector2(100, 0)) == mutated.beam and worst._pick_attack(Vector2(40, 0)) == worst.pool,
		"MOB-01 · morsure, puis drain à distance (Muté), puis drain de zone (Abomination)")
	plain.health.hp = 10
	var healed: int = plain.drain(10)
	t.check(healed == 5 and plain.health.hp == 15 and plain.drained == 10 and plain.drain(0) == 0,
		"MOB-01 · la Sangsue se soigne de la moitié des dégâts infligés")
	plain.health.hp = plain.health.max_hp - 1
	t.check(plain.drain(20) == 1, "MOB-02 · le soin ne dépasse jamais les PV maximum")
	await t._cleanup(world)


func _test_antibody(t: Node) -> void:
	var world: Node2D = t._make_world()
	var plain := OrganicaAntibody.new()
	plain.configure(OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE)
	_spawn(world, plain, 200.0)
	var guard := OrganicaAntibody.new()
	guard.configure(OrganicaBestiary.MUTE, OrganicaHostility.IRRITATION)
	_spawn(world, guard, 300.0)
	var fury := OrganicaAntibody.new()
	fury.configure(OrganicaBestiary.ABOMINATION, OrganicaHostility.AGRESSION)
	_spawn(world, fury, 400.0)
	await t._frames(2)
	var full: int = guard.health.hp
	var blocked: bool = not guard.receive_hit(DamageInfo.make(10, &"test"), null) and guard.health.hp == full
	var landed: bool = guard.receive_hit(DamageInfo.make(10, &"test"), null) and guard.health.hp < full
	guard.tick_shield(OrganicaAntibody.SHIELD_RELOAD + 0.1)
	t.check(not plain.shield_up and blocked and landed and guard.shield_up,
		"MOB-01 · l'Anticorps muté bloque un coup, puis son bouclier revient après 4 s")
	fury.start_attack(fury.strike)
	var first: int = fury.combo_left()
	fury.phase = Enemy.Phase.IDLE
	fury._on_attack_finished()
	var again: bool = fury.phase == Enemy.Phase.WINDUP and fury.combo_left() == 1
	fury.phase = Enemy.Phase.IDLE
	fury._on_attack_finished()
	t.check(first == 2 and again and fury.phase == Enemy.Phase.IDLE and fury.combo_left() == 0,
		"MOB-01 · l'Anticorps en Abomination enchaîne 2 frappes annoncées, pas plus")
	await t._cleanup(world)


func _test_maw(t: Node) -> void:
	var world: Node2D = t._make_world()
	var plain := OrganicaMaw.new()
	plain.configure(OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE)
	_spawn(world, plain, 100.0)
	var lead := OrganicaMaw.new()
	lead.configure(OrganicaBestiary.ABOMINATION, OrganicaHostility.AGRESSION)
	_spawn(world, lead, 400.0)
	var near := OrganicaMaw.new()
	near.configure(OrganicaBestiary.ABOMINATION, OrganicaHostility.AGRESSION)
	_spawn(world, near, 500.0)
	var far := OrganicaMaw.new()
	far.configure(OrganicaBestiary.MUTE, OrganicaHostility.IRRITATION)
	_spawn(world, far, 400.0 + OrganicaMaw.LINK_RANGE + 40.0)
	await t._frames(2)
	t.check(plain.move_speed == 0.0 and plain._pick_attack(Vector2(60, 0)) == null
		and far._pick_attack(Vector2(60, 0)) == far.tongue and far._pick_attack(Vector2(10, 0)) == far.bite,
		"MOB-01 · la Gueule mord au contact ; mutée, sa langue attrape à 90 px")
	lead.start_attack(lead.bite)
	t.check(near.current == near.bite and near.phase == Enemy.Phase.WINDUP and far.current == null,
		"MOB-01 · en Abomination, les Gueules proches mordent ensemble, pas les lointaines")
	await t._cleanup(world)
