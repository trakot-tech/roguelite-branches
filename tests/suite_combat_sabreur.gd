extends RefCounted
## Combat V4, lot 3.

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const DT: float = 1.0 / 60.0

var t: Node


func run(runner: Node) -> void:
	t = runner
	await _chain(false, false)
	await _chain(true, false)
	await _chain(false, true)
	await _directions()
	await _dash_exit()
	await _cancel_charge()
	await _replay_charge()


func _chain(charged: bool, late: bool) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, SABREUR)
	var dummy: TrainingDummy = t._spawn_dummy(world, 128.0)
	var second_shape := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(16.0, 20.0)
	second_shape.shape = shape
	second_shape.position.y = -18.0
	dummy.add_child(second_shape)
	await t._frames(5)

	# Règle CB-20261217-01 : les contacts légers sont différés (5 images), T juste après le 1er C est la
	# projection (CTT), après CC le lourd garde sa préparation/charge et son retour lié vers le finisseur.
	var light: int = SabreurKit.REPRISE_DAMAGE[0][0]
	var second: int = SabreurKit.REPRISE_DAMAGE[1][0]
	var finisher: int = 0
	for amount: int in SabreurKit.REPRISE_DAMAGE[3]:
		finisher += amount
	hero.intent.attack_pressed = true
	await t._frames(14)
	t.check(dummy.total_damage == light, "Sabreur : un léger ne touche qu'une fois un mannequin à deux formes")
	hero.intent.attack_pressed = true
	await t._frames(12)
	hero.intent.heavy_pressed = true
	hero.intent.heavy_held = true
	await t._frames(39 if charged else 2)
	t.check(hero.act == Hero.Act.CHARGE and dummy.total_damage == light + second,
		"Sabreur : le lourd lié conserve sa préparation")
	hero.intent.heavy_held = false
	await t._frames(42)
	var heavy: int = SabreurKit.CHARGED_HIT["damage"] if charged else SabreurKit.HEAVY_HIT["damage"]
	t.check(dummy.total_damage == light + second + heavy, "Sabreur : le lourd lié touche une fois, même chargé")
	if late:
		await t._frames(35)
	hero.intent.attack_pressed = true
	await t._frames(20)
	t.check(dummy.total_damage == light + second + heavy + (light if late else finisher),
		"Sabreur : le retour au léger donne le finisseur dans la fenêtre et le premier coup après expiration")
	await t._cleanup(world)


func _directions() -> void:
	for direction: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.RIGHT]:
		var world: Node2D = t._make_world()
		var hero: Hero = t._spawn_hero(world, SABREUR)
		var upper: TrainingDummy = t._spawn_dummy(world, 100.0, t.FLOOR_Y - 34.0)
		var lower: TrainingDummy = t._spawn_dummy(world, 100.0, t.FLOOR_Y + 46.0)
		var front: TrainingDummy = t._spawn_dummy(world, 128.0)
		await t._frames(5)
		hero.intent.aim = direction
		hero.intent.attack_pressed = true
		await t._frames(8)
		var light: int = SabreurKit.REPRISE_DAMAGE[0][0]
		t.check(upper.total_damage == (light if direction == Vector2.UP else 0)
			and lower.total_damage == (light if direction == Vector2.DOWN else 0)
			and front.total_damage == (light if direction == Vector2.RIGHT else 0),
			"Sabreur : seul le secteur de la direction tenue est touché (%s)" % direction)
		await t._cleanup(world)


func _dash_exit() -> void:
	for late: bool in [false, true]:
		var world: Node2D = t._make_world()
		var hero: Hero = t._spawn_hero(world, SABREUR)
		var dummy: TrainingDummy = t._spawn_dummy(world, 185.0)
		await t._frames(5)
		hero.intent.dodge_pressed = true
		hero.intent.attack_held = true
		await t._frames(14)
		t.check(not hero.is_dodging() and dummy.total_damage == 0,
			"Sabreur : le maintien du léger ne déclenche pas la sortie de dash")
		if late:
			await t._frames(30)
		hero.intent.attack_pressed = true
		await t._frames(25)
		var expected: int = SabreurKit.COMBO[0]["damage"] if late else SabreurKit.AIR_HIT["damage"]
		t.check(dummy.total_damage == expected, "Sabreur : nouvel appui après le dash, une seule frappe selon la fenêtre")
		await t._cleanup(world)


func _cancel_charge() -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, SABREUR)
	var dummy: TrainingDummy = t._spawn_dummy(world, 128.0)
	await t._frames(5)
	hero.intent.attack_pressed = true
	await t._frames(14)
	hero.intent.heavy_pressed = true
	hero.intent.heavy_held = true
	await t._frames(5)
	t.check(hero.act == Hero.Act.CHARGE, "Sabreur : lourd lié effectivement en préparation")
	hero.intent.heavy_held = false
	hero.intent.dodge_pressed = true
	hero.intent.move = -1.0
	await t._frames(1)
	hero.intent.move = 0.0
	await t._frames(80)
	var light: int = SabreurKit.COMBO[0]["damage"]
	t.check(hero.act == Hero.Act.NONE and hero.state == Hero.State.NORMAL and dummy.total_damage == light,
		"Sabreur : l'annulation au relâchement ne laisse aucun impact lourd")
	await t._cleanup(world)


func _replay_charge() -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, SABREUR)
	var upper: TrainingDummy = t._spawn_dummy(world, 100.0, t.FLOOR_Y - 34.0)
	var front: TrainingDummy = t._spawn_dummy(world, 128.0)
	await t._frames(5)
	hero.intent.attack_pressed = true
	await t._frames(14)
	hero.intent.attack_pressed = true
	await t._frames(12)
	hero.intent.aim = Vector2.UP
	hero.intent.heavy_pressed = true
	hero.intent.heavy_held = true
	await t._frames(12)
	t.check(hero.act == Hero.Act.CHARGE and upper.total_damage == 0,
		"Sabreur coop : capture une charge haute en cours")
	var auth: Array = hero.movement_state()
	var old: Array = auth.slice(0, 33)
	hero.set_movement_state(old)
	var kit := hero.kit as SabreurKit
	t.check(kit.link_state() == {"linked": false, "vertical": 0, "return": 0.0, "exit": 0.0},
		"Sabreur coop : un instantané antérieur initialise les liaisons")
	hero.set_movement_state(auth)
	hero.refresh_floor()
	hero.intent.aim = Vector2.ZERO
	hero.intent.heavy_held = false
	hero.replaying = true
	hero.predict_step(DT)
	hero.replaying = false
	var replayed: Dictionary = kit.link_state()
	t.check(hero.act == Hero.Act.NONE and upper.total_damage == 0,
		"Sabreur coop : le rejeu termine la charge sans appliquer les dégâts")

	hero.set_movement_state(auth)
	hero.refresh_floor()
	hero.step(DT)
	var heavy: int = SabreurKit.HEAVY_HIT["damage"]
	var light: int = SabreurKit.REPRISE_DAMAGE[0][0] + SabreurKit.REPRISE_DAMAGE[1][0]
	t.check(upper.total_damage == heavy and front.total_damage == light and kit.link_state() == replayed,
		"Sabreur coop : l'hôte résout seul le lourd haut et ouvre la même fenêtre")
	await t._cleanup(world)
