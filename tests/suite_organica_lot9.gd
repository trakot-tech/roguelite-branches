extends RefCounted
## Lot 9 d'Organica, 1re paire : Parasite rampant et Œil sentinelle (MOB-01, MOB-02).

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")


func run(t: Node) -> void:
	await _test_crawler(t)
	await _test_split(t)
	await _test_eye(t)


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
