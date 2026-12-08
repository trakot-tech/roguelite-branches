extends RefCounted
## Lot 9 d'Organica : espèces en combat (MOB-01, MOB-02).

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")


func run(t: Node) -> void:
	_test_population(t)
	await _test_crawler(t)
	await _test_split(t)
	await _test_eye(t)
	await _test_guardian(t)
	await _test_leech(t)
	await _test_antibody(t)
	await _test_maw(t)
	await _test_assimilated(t)
	await _test_brooder(t)
	await _test_weaver(t)
	await _test_devourer(t)
	await _test_triggers(t)
	await _test_servants(t)
	await _test_review_fixes(t)
	await _test_network(t)
	await _test_review_0812(t)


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
		"MOB-01 · en Abomination, les Gueules proches mordent ensemble, pas les lointaines (%s)" % [far.current != null])
	var chain := OrganicaMaw.new()
	chain.configure(OrganicaBestiary.ABOMINATION, OrganicaHostility.AGRESSION)
	_spawn(world, chain, 700.0)
	await t._frames(1)
	near.current = null
	near.phase = Enemy.Phase.IDLE
	lead.current = null
	lead.phase = Enemy.Phase.IDLE
	t.check(lead.echo_bite() == 1 and near.current == near.bite and chain.current == null,
		"MOB-02 · l'écho ne se propage pas de Gueule en Gueule")
	await t._cleanup(world)


func _test_assimilated(t: Node) -> void:
	var world: Node2D = t._make_world()
	var plain := OrganicaAssimilated.new()
	plain.configure(OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE)
	_spawn(world, plain, 200.0)
	var smart := OrganicaAssimilated.new()
	smart.configure(OrganicaBestiary.MUTE, OrganicaHostility.IRRITATION)
	_spawn(world, smart, 300.0)
	var genius := OrganicaAssimilated.new()
	genius.configure(OrganicaBestiary.ABOMINATION, OrganicaHostility.AGRESSION)
	_spawn(world, genius, 400.0)
	await t._frames(2)
	var losses: Array[int] = []
	for ability: StringName in [&"coup", &"coup", &"sort", &"coup"]:
		smart.health.invulnerable_time = 0.0
		var before: int = smart.health.hp
		smart.receive_hit(DamageInfo.make(10, ability), null)
		losses.append(before - smart.health.hp)
	t.check(losses == [10, 5, 10, 10] and smart.learned == [&"coup"] and plain.memory_size() == 0,
		"MOB-01 · l'Assimilé muté retient la dernière technique, pas les anciennes (%s)" % [losses])
	genius.learn(&"a")
	genius.learn(&"b")
	genius.learn(&"c")
	genius.learn(&"b")
	t.check(genius.learned == [&"c", &"b"], "MOB-01 · l'Assimilé en Abomination retient 2 techniques (%s)" % [genius.learned])
	await t._cleanup(world)


func _test_brooder(t: Node) -> void:
	var world: Node2D = t._make_world()
	var plain := OrganicaBrooder.new()
	plain.configure(OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE)
	_spawn(world, plain, 200.0)
	var queen := OrganicaBrooder.new()
	queen.configure(OrganicaBestiary.ABOMINATION, OrganicaHostility.AGRESSION)
	_spawn(world, queen, 400.0)
	await t._frames(2)
	var first: OrganicaCrawler = plain.lay_egg()
	t.check(first != null and plain.lay_egg() == null and first.stage == OrganicaBestiary.ORIGINEL and not first.can_split,
		"MOB-01 · la Génitrice Originelle garde 1 petit vivant au plus")
	first._die()
	t.check(plain.lay_egg() != null and plain.laid == 2, "MOB-01 · elle repond quand son petit meurt")
	var brood: Array[OrganicaCrawler] = []
	for _try: int in range(5):
		var child: OrganicaCrawler = queen.lay_egg()
		if child != null:
			brood.append(child)
	t.check(brood.size() == 3 and brood[0].stage == OrganicaBestiary.MUTE,
		"MOB-01 · en Abomination : 3 petits au plus, nés Mutés")
	queen._die()
	t.check(queen.lay_egg() == null, "MOB-02 · une Génitrice morte ne pond plus")
	await t._cleanup(world)


func _test_weaver(t: Node) -> void:
	var world: Node2D = t._make_world()
	var weaver := OrganicaWeaver.new()
	weaver.configure(OrganicaBestiary.MUTE, OrganicaHostility.IRRITATION)
	_spawn(world, weaver, 300.0)
	var friends: Array[OrganicaCrawler] = []
	for x: float in [330.0, 360.0, 390.0]:
		var friend := OrganicaCrawler.new()
		friend.configure(OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE)
		_spawn(world, friend, x)
		friends.append(friend)
	await t._frames(2)
	var linked: int = weaver.weave()
	t.check(linked == 2 and is_equal_approx(friends[0].damage_mult, 1.2) and is_equal_approx(friends[2].damage_mult, 1.0),
		"MOB-01 · le Tisseur muté relie les 2 monstres les plus proches (+20 %% de dégâts)")
	t.check(weaver.weave() == 2 and is_equal_approx(friends[0].damage_mult, 1.2),
		"MOB-02 · relier à nouveau ne cumule pas le bonus")
	friends[0]._die()
	weaver.weave()
	t.check(weaver.links.size() == 2 and is_equal_approx(friends[2].damage_mult, 1.2),
		"MOB-01 · un lien perdu est remplacé par le monstre suivant")
	weaver._die()
	t.check(weaver.links.is_empty() and is_equal_approx(friends[1].damage_mult, 1.0)
		and is_equal_approx(friends[2].damage_mult, 1.0), "MOB-01 · tuer le Tisseur coupe tous les liens")
	await t._cleanup(world)


func _test_devourer(t: Node) -> void:
	var world: Node2D = t._make_world()
	var eater := OrganicaDevourer.new()
	eater.configure(OrganicaBestiary.MUTE, OrganicaHostility.IRRITATION)
	_spawn(world, eater, 300.0)
	var near := OrganicaCrawler.new()
	near.configure(OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE)
	_spawn(world, near, 320.0)
	var far := OrganicaCrawler.new()
	far.configure(OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE)
	_spawn(world, far, 500.0)
	await t._frames(2)
	near._die()
	far._die()
	await t._frames(2)
	t.check(world.get_tree().get_nodes_in_group(&"organica_corpses").size() == 2,
		"MOB-01 · chaque monstre d'Organica laisse un cadavre")
	eater.health.hp = 20
	var strength: float = eater.damage_mult
	var healed: int = eater.eat_nearby()
	var expected: int = roundi(eater.health.max_hp * 0.25)
	t.check(healed == expected and eater.meals == 1 and is_equal_approx(eater.damage_mult, strength * 1.1),
		"MOB-01 · le Dévoreur muté mange le cadavre proche : +25 %% de PV et +10 %% de dégâts (%d sur %d)" % [healed, expected])
	await t._frames(1)
	t.check(eater.eat_nearby() == -1 and eater.meals == 1,
		"MOB-02 · un cadavre ne se mange qu'une fois, et pas de loin")
	var corpse := OrganicaCorpse.new()
	world.add_child(corpse)
	t.check(corpse.age(1.0) and not corpse.age(OrganicaCorpse.LIFE) and not eater.leaves_corpse(),
		"MOB-02 · un cadavre disparaît après 8 s ; le Dévoreur n'en laisse pas")
	await t._cleanup(world)


func _test_population(t: Node) -> void:
	var broken: Array[String] = []
	for run_seed: int in range(1, 81):
		var layout: Dictionary = OrganicaLayout.generate(run_seed)
		var population: Array = OrganicaPopulation.plan(run_seed, layout["rooms"], layout["entry"])
		var problems := OrganicaPopulation.validate(population, layout["rooms"], layout["entry"])
		if not problems.is_empty():
			broken.append("%d : %s" % [run_seed, ", ".join(problems)])
	t.check(broken.is_empty(), "MOB-01 · 80 expéditions : salles bien peuplées, 10 espèces chacune (%s)" % [broken.slice(0, 3)])
	var layout: Dictionary = OrganicaLayout.generate(51803)
	t.check(OrganicaPopulation.plan(51803, layout["rooms"], 0) == OrganicaPopulation.plan(51803, layout["rooms"], 0)
		and OrganicaLayout.generate(51803) == layout, "MOB-01 · même graine, mêmes monstres ; le plan des salles ne change pas")
	var expedition := OrganicaState.begin(51803)
	var total: int = 0
	var counted: bool = expedition != null
	if counted:
		for room_id: int in range(layout["rooms"].size()):
			total += expedition.monsters_in(room_id).size()
		counted = expedition.monsters_in(layout["entry"]).is_empty() and total == expedition.bestiary.count()
	t.check(counted and total > 0, "MOB-01 · l'expédition enregistre ses monstres, salle d'entrée vide (%d)" % total)
	var made: Array[String] = []
	for kind: StringName in OrganicaBestiary.SPECIES:
		var beast: OrganicaBeast = OrganicaPopulation.create(kind, OrganicaBestiary.MUTE, OrganicaHostility.IRRITATION, 7)
		if beast == null or beast.monster_id != 7 or beast.stage != OrganicaBestiary.MUTE:
			made.append(String(kind))
		if beast != null:
			beast.free()
	t.check(made.is_empty() and OrganicaPopulation.create(&"inconnu", 0, OrganicaHostility.DORMANCE) == null
		and OrganicaPopulation.create(&"oeil", 9, OrganicaHostility.DORMANCE) == null,
		"MOB-01 · chaque espèce se crée, réglée sur son stade (%s)" % [made])


## Chaque espèce compte les actions de son propre déclencheur, et seulement elles.
func _test_triggers(t: Node) -> void:
	var world: Node2D = t._make_world()
	var made: Dictionary = {}
	var x: float = 100.0
	for kind: StringName in OrganicaBestiary.SPECIES:
		var beast: OrganicaBeast = OrganicaPopulation.create(kind, OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE, 40)
		_spawn(world, beast, x)
		made[kind] = beast
		x += 40.0
	var hero: Hero = t._spawn_hero(world, SABREUR, 60.0)
	await t._frames(2)
	var heard: Array[int] = []
	(made[&"parasite"] as OrganicaBeast).acted.connect(func(id: int, amount: int) -> void: heard.append(id * 10 + amount))
	var idle: bool = true
	for kind: StringName in made:
		idle = idle and (made[kind] as OrganicaBeast).actions == 0
	(made[&"parasite"] as OrganicaBeast).receive_hit(DamageInfo.make(3, &"coup"), null)
	var eye := made[&"oeil"] as OrganicaEye
	eye.target = hero
	eye.alert_allies()
	(made[&"gardien"] as OrganicaBeast).receive_hit(DamageInfo.make(3, &"coup"), null)
	(made[&"sangsue"] as OrganicaLeech).drain(4)
	(made[&"sangsue"] as OrganicaLeech).drain(0)
	var copycat := made[&"assimile"] as OrganicaAssimilated
	for ability: StringName in [&"coup", &"sort", &"coup"]:
		copycat.health.invulnerable_time = 0.0
		copycat.receive_hit(DamageInfo.make(2, ability), null)
	(made[&"genitrice"] as OrganicaBrooder).lay_egg()
	(made[&"tisseur"] as OrganicaWeaver).weave()
	var corpse := OrganicaCorpse.new()
	corpse.position = (made[&"devoreur"] as OrganicaBeast).position
	world.add_child(corpse)
	(made[&"devoreur"] as OrganicaDevourer).eat_nearby()
	var counts: Dictionary = {}
	for kind: StringName in made:
		counts[kind] = (made[kind] as OrganicaBeast).actions
	t.check(idle and counts[&"parasite"] == 1 and counts[&"oeil"] == 1 and counts[&"gardien"] == 1
		and counts[&"sangsue"] == 1 and counts[&"assimile"] == 2 and counts[&"genitrice"] == 1
		and counts[&"tisseur"] == 1 and counts[&"devoreur"] == 1,
		"MOB-01 · chaque espèce compte son déclencheur (%s)" % [counts])
	t.check(heard == [401], "MOB-01 · le signal donne l'identifiant du monstre et le nombre d'actions (%s)" % [heard])
	var dead := made[&"parasite"] as OrganicaBeast
	dead._die()
	dead.act()
	t.check(dead.actions == 1, "MOB-02 · un monstre mort ne compte plus rien")
	await t._cleanup(world)


## H-6 : un cadavre d'Organica ne sert qu'une fois, relevé par la Faucheuse ou mangé par un Dévoreur.
func _test_servants(t: Node) -> void:
	Servant.clear_corpses()
	var world: Node2D = t._make_world()
	var eater := OrganicaDevourer.new()
	eater.configure(OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE)
	_spawn(world, eater, 600.0)
	var raised := OrganicaCrawler.new()
	raised.configure(OrganicaBestiary.MUTE, OrganicaHostility.IRRITATION)
	_spawn(world, raised, 200.0)
	var eaten := OrganicaCrawler.new()
	eaten.configure(OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE)
	_spawn(world, eaten, 610.0)
	await t._frames(2)
	for victim: OrganicaCrawler in [raised, eaten]:
		victim._die()
		Servant.register_corpse(victim)
	await t._frames(2)
	# La Faucheuse relève le rampant muté : le serviteur garde son stade, le cadavre disparaît.
	var taken: Dictionary = Servant.take_corpse(Vector2(200, 320), 30.0)
	var servant := Servant.new()
	if not taken.is_empty():
		servant.configure(taken, 1)
	await t._frames(1)
	var left: int = 0
	for node: Node in world.get_tree().get_nodes_in_group(&"organica_corpses"):
		if (node as Node2D).global_position.x < 400.0:
			left += 1
	t.check(int(taken.get("stage", -1)) == OrganicaBestiary.MUTE and servant.organica_stage == OrganicaBestiary.MUTE
		and left == 0, "H-6 · le serviteur garde la mutation, et le cadavre relevé ne peut plus être mangé")
	servant.free()
	# Le Dévoreur mange l'autre : la Faucheuse ne peut plus le relever.
	t.check(eater.eat_nearby() > -1, "H-6 · le Dévoreur mange le cadavre proche")
	t.check(Servant.take_corpse(Vector2(610, 320), 30.0).is_empty(),
		"H-6 · un cadavre mangé ne peut plus être relevé")
	Servant.clear_corpses()
	await t._cleanup(world)


## Défauts trouvés par la relecture du 07/12 : chacun a son test.
func _test_review_fixes(t: Node) -> void:
	var world: Node2D = t._make_world()
	# Génitrice : un petit mort puis supprimé de la scène ne bloque plus la ponte.
	var mother := OrganicaBrooder.new()
	mother.configure(OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE)
	_spawn(world, mother, 200.0)
	await t._frames(2)
	var baby: OrganicaCrawler = mother.lay_egg()
	t.check(baby != null and not baby.leaves_corpse(), "Relecture · les petits de la Génitrice ne laissent pas de cadavre")
	baby._die()
	baby.queue_free()
	await t._frames(2)
	t.check(mother.brood_alive() == 0 and mother.lay_egg() != null,
		"Relecture · la Génitrice repond après la disparition de son petit")
	# Tisseur : un monstre relié supprimé de la scène ne casse ni les liens ni le dessin.
	var weaver := OrganicaWeaver.new()
	weaver.configure(OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE)
	_spawn(world, weaver, 500.0)
	var linked := OrganicaGuardian.new()
	linked.configure(OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE)
	_spawn(world, linked, 530.0)
	await t._frames(2)
	weaver.weave()
	var had_link: bool = weaver.links.size() == 1
	linked.queue_free()
	await t._frames(2)
	weaver.queue_redraw()
	await t._frames(1)
	weaver.weave()
	t.check(had_link and weaver.links.size() <= 1, "Relecture · le Tisseur survit à la disparition d'un monstre relié")
	# Œil : l'alerte élargit vraiment la vue du monstre alerté.
	var eye := OrganicaEye.new()
	eye.configure(OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE)
	_spawn(world, eye, 800.0)
	var sleeper := OrganicaGuardian.new()
	sleeper.configure(OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE)
	_spawn(world, sleeper, 900.0)
	var hero: Hero = t._spawn_hero(world, SABREUR, 760.0)
	await t._frames(2)
	var before: float = sleeper.detect_range
	eye.target = hero
	var alone_eye := OrganicaEye.new()
	alone_eye.configure(OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE)
	_spawn(world, alone_eye, 3000.0)
	await t._frames(1)
	alone_eye.target = hero
	alone_eye.alert_allies()
	t.check(eye.alert_allies() >= 1 and sleeper.detect_range >= OrganicaEye.ALERTED_RANGE and before < OrganicaEye.ALERTED_RANGE
		and alone_eye.actions == 0, "Relecture · l'alerte de l'Œil élargit la vue ; un Œil seul ne mute pas pour rien")
	# Gueule : une Gueule étourdie n'est pas forcée à mordre.
	var lead := OrganicaMaw.new()
	lead.configure(OrganicaBestiary.ABOMINATION, OrganicaHostility.AGRESSION)
	_spawn(world, lead, 1400.0)
	var dazed := OrganicaMaw.new()
	dazed.configure(OrganicaBestiary.ABOMINATION, OrganicaHostility.AGRESSION)
	_spawn(world, dazed, 1460.0)
	await t._frames(2)
	dazed.phase = Enemy.Phase.STAGGER
	t.check(lead.echo_bite() == 0 and dazed.phase == Enemy.Phase.STAGGER,
		"Relecture · l'écho de la Gueule ne réveille pas une Gueule étourdie")
	await t._cleanup(world)


## H-5 (début) : l'invité sait créer chaque espèce et reçoit son stade.
func _test_network(t: Node) -> void:
	var world: Node2D = t._make_world()
	var missing: Array[String] = []
	var x: float = 100.0
	for kind: StringName in OrganicaBestiary.SPECIES:
		var beast: OrganicaBeast = OrganicaPopulation.create(kind, OrganicaBestiary.ABOMINATION, OrganicaHostility.AGRESSION)
		_spawn(world, beast, x)
		x += 50.0
		var type: StringName = beast.net_type()
		if not NetSync.ENTITY_REGISTRY.has(type) or not ResourceLoader.exists(String(NetSync.ENTITY_REGISTRY[type])):
			missing.append(String(type))
			continue
		# L'invité crée le monstre depuis le registre réseau, puis applique l'état reçu de l'hôte.
		var copy := load(String(NetSync.ENTITY_REGISTRY[type])).new() as OrganicaBeast
		copy.position = Vector2(x, 200)
		world.add_child(copy)
		copy.set_physics_process(false)
		var state: Dictionary = beast.net_state()
		copy.apply_net_state(state)
		if copy.stage != OrganicaBestiary.ABOMINATION:
			missing.append("%s (stade)" % type)
		state["sg"] = 9
		copy.apply_net_state(state)
		if copy.stage != OrganicaBestiary.ABOMINATION:
			missing.append("%s (stade faux accepté)" % type)
	t.check(missing.is_empty() and NetSync.ENTITY_REGISTRY.has(&"organica_heart"),
		"H-5 · l'invité sait créer les 10 espèces et le cœur, et reçoit le stade (%s)" % [missing])
	await t._cleanup(world)


## Relecture ChatGPT du 08/12 (BUG-13, 15, 16).
func _test_review_0812(t: Node) -> void:
	var world: Node2D = t._make_world()
	var first := OrganicaWeaver.new()
	first.configure(OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE)
	_spawn(world, first, 300.0)
	var second := OrganicaWeaver.new()
	second.configure(OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE)
	_spawn(world, second, 360.0)
	var friend := OrganicaCrawler.new()
	friend.configure(OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE)
	_spawn(world, friend, 330.0)
	await t._frames(2)
	first.weave()
	second.weave()
	var both: float = friend.damage_mult
	first._die()
	var one_left: float = friend.damage_mult
	second._die()
	t.check(is_equal_approx(both, 1.2) and is_equal_approx(one_left, 1.2) and is_equal_approx(friend.damage_mult, 1.0),
		"MOB-02 · BUG-15 · deux Tisseurs sur le même monstre : +20 %% seulement, retiré avec le dernier lien (%.2f, %.2f, %.2f)"
		% [both, one_left, friend.damage_mult])
	# BUG-16 : relier, perdre puis relier encore le même monstre ne compte qu'une fois.
	var weaver := OrganicaWeaver.new()
	weaver.configure(OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE)
	_spawn(world, weaver, 600.0)
	var buddy := OrganicaCrawler.new()
	buddy.configure(OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE)
	_spawn(world, buddy, 640.0)
	await t._frames(2)
	for round_trip: int in range(4):
		weaver.weave()
		buddy.global_position.x = 640.0 + OrganicaWeaver.LINK_RANGE * 2.0
		weaver.weave()
		buddy.global_position.x = 640.0
	t.check(weaver.woven == 1, "MOB-02 · BUG-16 · va-et-vient du même monstre : une seule action comptée (%d)" % weaver.woven)
	# BUG-13 : un Dévoreur ne mange pas un cadavre d'une autre salle, même au même endroit.
	var eater := OrganicaDevourer.new()
	eater.configure(OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE)
	_spawn(world, eater, 900.0)
	var other_room := Node2D.new()
	world.add_child(other_room)
	var corpse := OrganicaCorpse.new()
	corpse.position = Vector2(900, 320)
	other_room.add_child(corpse)
	await t._frames(1)
	var refused: bool = eater.eat_nearby() == -1
	var here := OrganicaCorpse.new()
	here.position = Vector2(905, 320)
	world.add_child(here)
	await t._frames(1)
	t.check(refused and eater.eat_nearby() > -1,
		"MOB-02 · BUG-13 · le Dévoreur ignore un cadavre d'une autre salle, mange celui de la sienne")
	await t._cleanup(world)
