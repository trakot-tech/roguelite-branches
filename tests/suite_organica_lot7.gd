extends RefCounted
## Lot 7 d'Organica, première paire : cœurs nerveux et blindé (HRT-01).

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")


func run(t: Node) -> void:
	var seen: Dictionary = {}
	for kind: StringName in OrganicaHeart.FACTS:
		seen[OrganicaHeart.FACTS[kind]["consequence"]] = true
	t.check(seen.size() == OrganicaHeart.FACTS.size(), "HRT-01 · une conséquence distincte par cœur")
	await _test_nerves(t)
	await _test_armor(t)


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
