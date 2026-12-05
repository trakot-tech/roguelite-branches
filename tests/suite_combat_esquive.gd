extends RefCounted

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const FAUCHEUSE: HeroData = preload("res://data/heroes/faucheuse.tres")
const GRUNT_SCENE: PackedScene = preload("res://scenes/enemies/grunt.tscn")
const STRIKE := Rect2(85.0, 288.0, 30.0, 32.0)
const MISS := Rect2(0.0, 288.0, 20.0, 32.0)

var t: Node


func run(runner: Node) -> void:
	t = runner
	await _blocked_hit(false)
	await _blocked_hit(true)
	await _miss_and_exit()
	await _other_invulnerability()
	await _coop()
	await _terrain_and_air_dodge()


func _enemy(world: Node2D) -> Grunt:
	var enemy: Grunt = GRUNT_SCENE.instantiate()
	enemy.position = Vector2(125.0, 320.0)
	world.add_child(enemy)
	enemy.set_physics_process(false)
	enemy.start_attack(enemy.lunge)
	enemy._enter_active()
	return enemy


func _blocked_hit(expedition: bool) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, FAUCHEUSE)
	var enemy := _enemy(world)
	var stats: Array[StringName] = []
	hero.progress_stat.connect(func(id: StringName) -> void: stats.append(id))
	hero.mastery_active = expedition
	await t._frames(5)

	t.check(hero.try_dodge() and hero._body_rect().intersects(STRIKE), "Esquive : dash lancé dans le rectangle frappé")
	enemy.hit_heroes_in(STRIKE)
	t.check(hero.perfect_dodges == 1 and hero.health.hp == hero.health.max_hp,
		"Esquive : le premier impact bloqué crédite une parfaite")
	enemy.hit_heroes_in(STRIKE)
	await t._frames(6)
	t.check(hero.is_dodging() and not hero._body_rect().intersects(STRIKE), "Esquive : sortie du même rectangle pendant le dash")
	enemy.hit_heroes_in(STRIKE)
	t.check(hero.perfect_dodges == 1, "Esquive : impacts répétés et sortie de zone partagent le même crédit")

	var kit := hero.kit as FaucheuseKit
	t.check(hero.mastery.snapshot()[2] == (1 if expedition else 0), "Esquive : maîtrise réservée à l'expédition")
	t.check(stats.count(&"dodges") == (1 if expedition else 0)
		and stats.count(&"perfect_dodges") == (1 if expedition else 0)
		and stats.size() == (2 if expedition else 0), "Esquive : crédits de défis historiques")
	t.check(is_equal_approx(kit.gauge.value, SoulGauge.GAIN_PERFECT_DODGE if expedition else 0.0),
		"Esquive : gain d'âmes historique")
	await t._cleanup(world)


func _miss_and_exit() -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, SABREUR)
	var enemy := _enemy(world)
	var decor: Node = StaticBody2D.new()
	world.add_child(decor)
	await t._frames(5)

	t.check(hero.try_dodge(), "Esquive : dash disponible pour les essais hors impact")
	hero.receive_hit(DamageInfo.make(10, &"decor"), decor)
	t.check(hero.perfect_dodges == 0, "Esquive : aucun crédit sur le décor")
	enemy.hit_heroes_in(MISS)
	t.check(hero.perfect_dodges == 0, "Esquive : aucun crédit sur un rectangle raté")
	await t._frames(6)
	t.check(hero.is_dodging() and not hero._body_rect().intersects(STRIKE), "Esquive : le héros a quitté le rectangle initial")
	enemy.hit_heroes_in(STRIKE)
	t.check(hero.perfect_dodges == 1 and hero.health.hp == hero.health.max_hp,
		"Esquive : le premier coup résolu après la sortie de zone crédite une parfaite")

	await t._frames(20)
	hero.dodge_cd.reset()
	var second_strike: Rect2 = hero._body_rect().grow(2.0)
	t.check(hero.try_dodge(), "Esquive : un deuxième dash démarre après la recharge")
	enemy.hit_heroes_in(second_strike)
	t.check(hero.perfect_dodges == 2, "Esquive : une nouvelle activation permet un nouveau crédit")
	await t._frames(20)
	enemy.hit_heroes_in(hero._body_rect().grow(2.0))
	t.check(hero.perfect_dodges == 2 and hero.health.hp < hero.health.max_hp,
		"Esquive : le coup passe sans crédit une fois la protection terminée")
	await t._cleanup(world)


func _other_invulnerability() -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, SABREUR)
	var enemy := _enemy(world)
	await t._frames(5)

	hero.health.grant_invulnerability(1.0)
	enemy.hit_heroes_in(STRIKE)
	t.check(hero.health.hp == hero.health.max_hp and hero.perfect_dodges == 0,
		"Esquive : une protection seule absorbe le coup sans crédit")
	t.check(hero.try_dodge(), "Esquive : dash lancé avec une protection déjà active")
	enemy.hit_heroes_in(STRIKE)
	await t._frames(6)
	enemy.hit_heroes_in(STRIKE)
	t.check(hero.health.hp == hero.health.max_hp and hero.perfect_dodges == 0,
		"Esquive : la protection préexistante exclut aussi bien l'impact que la sortie de zone")
	await t._cleanup(world)


func _coop() -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, SABREUR)
	var enemy := _enemy(world)
	hero.player_slot = Hero.GUEST_SLOT_ID
	var hit := DamageInfo.make(10, &"grunt_strike")
	await t._frames(5)
	var initial_movement: Array = hero.movement_state()

	hero.predicted = true
	hero.intent.dodge_pressed = true
	hero.predict_step(1.0 / 60.0)
	t.check(hero.is_dodging(), "Esquive coop : le dash prédit est simulé")
	hero.receive_hit(hit, enemy)
	t.check(hero.perfect_dodges == 0, "Esquive coop : l'impact pendant un dash prédit ne donne aucun crédit")

	hero.set_movement_state(initial_movement)
	hero.refresh_floor()
	hero.health.invulnerable_time = 0.0
	hero.replaying = true
	hero.predict_step(1.0 / 60.0)
	t.check(hero.is_dodging(), "Esquive coop : le rejeu simule à nouveau le dash")
	hero.receive_hit(hit, enemy)
	t.check(hero.perfect_dodges == 0, "Esquive coop : le rejeu ne donne aucun crédit")

	hero.set_movement_state(initial_movement)
	hero.refresh_floor()
	hero.health.invulnerable_time = 0.0
	hero.replaying = false
	hero.predicted = false
	hero.input_driven = true
	hero.step(1.0 / 60.0)
	t.check(hero.is_dodging(), "Esquive coop : l'intention de l'invité lance le dash côté hôte")
	hero.receive_hit(hit, enemy)
	t.check(hero.perfect_dodges == 1, "Esquive coop : le héros de l'invité reçoit son crédit dans la simulation hôte")
	await t._cleanup(world)


func _terrain_and_air_dodge() -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, SABREUR)
	var enemy := _enemy(world)
	var wall := StaticBody2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(6.0, 96.0)
	var collision := CollisionShape2D.new()
	collision.shape = shape
	wall.add_child(collision)
	wall.position = Vector2(148.0, 272.0)
	world.add_child(wall)
	await t._frames(5)

	t.check(hero.try_dodge(), "Esquive : dash vers l'ennemi et le mur")
	await t._frames(10)
	t.check(hero.global_position.x > enemy.global_position.x and hero.is_on_wall(),
		"Esquive : le héros traverse l'ennemi et rencontre le mur")
	t.check(hero._body_rect().end.x <= 145.01 and hero.perfect_dodges == 0,
		"Esquive : le mur arrête le héros sans crédit")

	await t._frames(12)
	hero.intent.jump_pressed = true
	hero.intent.jump_held = true
	await t._frames(5)
	hero.intent.move = -1.0
	hero.dodge_cd.reset()
	t.check(not hero.is_on_floor() and hero.try_dodge(), "Esquive : premier dash aérien")
	await t._frames(13)
	hero.dodge_cd.reset()
	t.check(not hero.is_on_floor() and not hero.try_dodge(), "Esquive : second dash refusé en l'air malgré recharge prête")
	hero.intent.move = 0.0
	await t._frames(70)
	t.check(hero.is_on_floor() and hero.try_dodge(), "Esquive : l'atterrissage réarme le dash aérien")
	await t._cleanup(world)
