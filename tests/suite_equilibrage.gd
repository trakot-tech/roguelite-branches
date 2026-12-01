extends RefCounted

const MAGE: HeroData = preload("res://data/heroes/mage.tres")


func run(t: Node) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, MAGE)
	var chief := BossCretes.new()
	chief.position = hero.position + Vector2(60.0, 0.0)
	world.add_child(chief)
	chief.phase = Enemy.Phase.RECOVERY
	var bot := HeroBot.new()
	bot.hero = hero
	world.add_child(bot)
	bot.set_physics_process(false)
	bot._out = HeroIntent.new()

	bot._attack()
	t.check(not bot._out.zone_pressed and bot._out.move < 0.0, "Crêtes : sans reliques, le bot recule à cette distance")
	hero.loadout.add(&"grimoire_reactions")
	hero.facing = -1
	bot._out = HeroIntent.new()
	bot._attack()
	t.check(not bot._out.zone_pressed and bot._out.attack_pressed and bot._out.move > 0.2,
		"Grimoire : après une esquive dos au chef, le bot se retourne avant de lancer sa zone")
	hero.facing = 1
	bot._out = HeroIntent.new()
	bot._attack()
	t.check(bot._out.zone_pressed and bot._out.attack_held,
		"Grimoire : le bot lance la zone à portée et maintient le tir")

	chief.position.y -= 70.0
	bot._out = HeroIntent.new()
	bot._attack()
	t.check(not bot._out.zone_pressed, "Grimoire : le bot garde la zone si le chef est trop haut")
	chief.position.y = hero.position.y
	chief.phase = Enemy.Phase.ACTIVE
	bot._out = HeroIntent.new()
	bot._attack()
	t.check(not bot._out.zone_pressed, "Grimoire : le bot attend la fin de l'attaque active")

	chief.phase = Enemy.Phase.IDLE
	await t._cleanup(world)
