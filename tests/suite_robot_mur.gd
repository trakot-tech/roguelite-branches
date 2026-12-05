extends RefCounted

const MAGE: HeroData = preload("res://data/heroes/mage.tres")


func run(t: Node) -> void:
	var sounds := Sfx.played.duplicate()
	var world: Node2D = t._make_world()
	var pillar := StaticBody2D.new()
	pillar.collision_layer = Combat.WORLD_MASK
	pillar.position = Vector2(419, 296)
	var shape := RectangleShape2D.new()
	shape.size = Vector2(14, 48)
	var collision := CollisionShape2D.new()
	collision.shape = shape
	pillar.add_child(collision)
	world.add_child(pillar)

	var boss := Geolier.new()
	boss.position = Vector2(470, 320)
	world.add_child(boss)
	boss.set_physics_process(false)
	var hero: Hero = t._spawn_hero(world, MAGE, 434.0)
	hero.intent.move = -1.0
	await t._frames(8)
	t.check(hero.is_on_floor() and hero.is_on_wall() and absf(hero.position.x - 432.0) < 0.5,
		"Robot Mage : appuyé contre le pilier à gauche")
	boss.target = hero
	boss.start_attack(boss.falling_grid)
	var mark: Rect2 = boss.telegraph_rects()[0]
	t.check(mark.intersects(hero._body_rect()), "Robot Mage : placé dans la grille annoncée")

	var bot := HeroBot.new()
	bot.hero = hero
	bot.offense_enabled = false
	bot.timing_noise = 0.0
	world.add_child(bot)  # Comme la mesure, sans nav_arena.
	var step: float = 1.0 / Engine.physics_ticks_per_second
	var hits_before: int = hero.hits_taken
	while boss.phase_time > step:
		await t._frames(1)
		boss.step(step)
	t.check(boss.phase == Enemy.Phase.WINDUP and hero._body_rect().position.x >= mark.end.x,
		"Robot Mage : le corps entier franchit le bord libre avant l'impact")
	boss.step(step)
	t.check(boss.phase == Enemy.Phase.ACTIVE and hero.hits_taken == hits_before,
		"Robot Mage : la grille s'abat sans toucher le Mage")
	await t._cleanup(world)
	Sfx.played = sounds
