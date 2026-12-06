extends RefCounted


func run(t: Node) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, TestArena.MAGE)
	await t._frames(5)
	var bot := HeroBot.new()
	bot.hero = hero
	bot._out = hero.intent
	bot.nav_input_delay = 0.26
	var sim := ReachSim.new(TerrainGrid.new(8, 8))
	var foot := sim.spot_key(hero.global_position)
	var destination := foot + Vector2i(1, 0)
	sim.spots[foot] = hero.global_position
	sim.runs[foot] = 0
	sim.runs[destination] = 1
	bot._edge = {"kind": &"jump", "to": destination, "moves": [[0, 1.0]], "drop": false, "hold": 8}
	bot._edge_from = foot
	bot._edge_frame = 5
	bot._edge_stall = 0.08
	bot._exec_edge(sim, 0.016)
	t.check(hero.is_on_floor() and bot._edge_frame == 6 and bot.nav_misses.is_empty()
		and hero.intent.jump_held and hero.intent.move == 1.0,
		"CI coop V4 : les commandes du saut continuent tant que l'hôte attend le relais")
	bot._exec_edge(sim, 0.26)
	t.check(bot._edge.is_empty() and bot.nav_misses.size() == 1,
		"CI coop V4 : un saut toujours au départ après le délai reste un échec")
	bot.free()
	await t._cleanup(world)
