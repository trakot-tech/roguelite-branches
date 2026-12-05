extends RefCounted
## Combat V4, lot 4.

const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const DT: float = 1.0 / 60.0

var t: Node


func run(runner: Node) -> void:
	t = runner
	await _chain(false)
	await _chain(true)
	await _dash_exit()
	await _plunge()
	await _cancel_charge()


func _shots(world: Node2D) -> Array[Projectile]:
	var shots: Array[Projectile] = []
	for child: Node in world.get_children():
		if is_instance_valid(child) and child is Projectile and not child.is_queued_for_deletion():
			shots.append(child as Projectile)
	return shots


func _advance(hero: Hero, frames: int) -> void:
	for i: int in frames:
		hero.step(DT)
		hero.intent.clear_edges()


func _chain(charged: bool) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, MAGE)
	await t._frames(5)

	hero.intent.aim = Vector2.UP
	hero.intent.attack_pressed = true
	_advance(hero, 6)
	var shots: Array[Projectile] = _shots(world)
	t.check(shots.size() == 1 and shots[0].velocity.y < 0.0 and shots[0].radius == Projectile.RADIUS,
		"Mage : le trait ordinaire suit la direction haute")

	hero.intent.heavy_pressed = true
	hero.intent.heavy_held = true
	hero.intent.aim = Vector2.DOWN
	_advance(hero, 39 if charged else 12)
	t.check(hero.act == Hero.Act.CHARGE and _shots(world).size() == 1,
		"Mage : le lourd lié conserve sa préparation et sa charge")
	var auth: Array = hero.movement_state()
	var links: Dictionary = hero.kit.link_state()
	hero.set_movement_state(auth.slice(0, 33))
	t.check(hero.kit.link_state() == MageKit.new().link_state(),
		"Mage coop : un instantané ancien initialise les fenêtres")

	hero.set_movement_state(auth)
	hero.refresh_floor()
	t.check(hero.kit.link_state() == links, "Mage coop : le lourd lié est restauré")
	hero.intent.heavy_held = false
	hero.replaying = true
	hero.predict_step(DT)
	hero.replaying = false
	var replayed: Dictionary = hero.kit.link_state()
	t.check(_shots(world).size() == 1 and hero.act == Hero.Act.NONE,
		"Mage coop : le rejeu termine le lourd sans créer de projectile")

	hero.set_movement_state(auth)
	hero.refresh_floor()
	_advance(hero, 1)
	shots = _shots(world)
	var damage: int = MageKit.CHARGED_DAMAGE if charged else MageKit.HEAVY_DAMAGE
	t.check(shots.size() == 2 and shots[1].velocity.y > 0.0 and shots[1].info.amount == damage
		and hero.kit.link_state() == replayed, "Mage : l’hôte seul émet le lourd vers le bas, même au sol")

	_advance(hero, 45 if charged else 16)
	hero.intent.aim = Vector2.ZERO
	hero.intent.attack_pressed = true
	_advance(hero, 1)
	shots = _shots(world)
	var radius: float = Projectile.RADIUS if charged else MageKit.HEAVY_RADIUS
	t.check(shots.size() == 3 and shots[2].radius == radius and shots[2].info.amount == MageKit.PROJ_DAMAGE,
		"Mage : le trait de retour est élargi jusqu’à expiration de la fenêtre")
	await t._cleanup(world)


func _dash_exit() -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, MAGE)
	await t._frames(5)
	hero.intent.dodge_pressed = true
	hero.intent.attack_pressed = true
	hero.intent.attack_held = true
	_advance(hero, 7)
	var shots: Array[Projectile] = _shots(world)
	t.check(not hero.is_dodging() and shots.size() == 1 and shots[0].radius == Projectile.RADIUS,
		"Mage : le maintien et l’appui du début de dash donnent seulement un trait ordinaire")

	hero.intent.attack_held = false
	_advance(hero, 1)
	hero.intent.attack_pressed = true
	hero.intent.attack_held = true
	hero.intent.aim = Vector2.UP
	_advance(hero, 1)
	hero.intent.aim = Vector2.ZERO
	_advance(hero, 13)
	shots = _shots(world)
	t.check(shots.size() == 2 and shots[1].radius == MageKit.HEAVY_RADIUS and shots[1].velocity.y < 0.0,
		"Mage : le nouvel appui pendant la recharge réserve le tir de sortie et sa direction")
	_advance(hero, 16)
	shots = _shots(world)
	t.check(shots.size() == 3 and shots[2].radius == Projectile.RADIUS,
		"Mage : le tir maintenu revient au trait ordinaire après la sortie")
	await t._cleanup(world)


func _plunge() -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, MAGE)
	var dummy: TrainingDummy = t._spawn_dummy(world, 128.0)
	await t._frames(5)
	hero.intent.jump_pressed = true
	hero.intent.jump_held = true
	await t._frames(10)
	hero.intent.heavy_pressed = true
	await t._frames(2)
	t.check(hero.act == Hero.Act.PLUNGE and dummy.total_damage == 0,
		"Mage : le lourd en l’air commence une plongée")
	await t._frames(35)
	t.check(hero.is_on_floor() and dummy.total_damage == MageKit.PLUNGE_DAMAGE and _shots(world).is_empty(),
		"Mage : la plongée explose une fois au sol")
	await t._cleanup(world)


func _cancel_charge() -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, MAGE)
	await t._frames(5)
	hero.intent.attack_pressed = true
	_advance(hero, 6)
	hero.intent.heavy_pressed = true
	hero.intent.heavy_held = true
	_advance(hero, 12)
	var linked: Variant = hero.kit.link_state().get("linked", false)
	t.check(hero.act == Hero.Act.CHARGE and linked is bool and linked,
		"Mage : le lourd lié est prêt à partir au relâchement")
	hero.intent.heavy_held = false
	hero.intent.dodge_pressed = true
	_advance(hero, 45)
	t.check(hero.act == Hero.Act.NONE and _shots(world).size() == 1
		and hero.kit.link_state() == MageKit.new().link_state(),
		"Mage : l’esquive annule le lourd et les fenêtres expirent")
	await t._cleanup(world)
