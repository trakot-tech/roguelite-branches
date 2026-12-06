extends RefCounted

const DRIVER: GDScript = preload("res://tests/net_test_driver.gd")
const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")


func run(t: Node) -> void:
	var arena: TestArena = ARENA.instantiate()
	var driver = DRIVER.new()
	driver.arena = arena
	arena.profile = PlayerProfile.new()
	driver._lot5_unlock_reaper()
	driver._lot5_unlock_reaper()
	t.check(PlayerProfile.from_dict(arena.profile.to_dict()).faucheuse_unlocked(),
		"CI coop V4 : la quête préparée est relue comme débloquée par le profil")
	arena.current_gen = {"p": "coop_v4", "geometry": "empreinte"}
	var view := {"sv": 7, "ident": arena.current_gen.duplicate(true),
		"coop_geometry": "empreinte", "loading": false}
	t.check(driver._lot6_map_matches(view, 7) and not driver._lot6_map_matches(view, 8),
		"CI coop V4 : seul le bon numéro de visite confirme la carte")
	view["ident"] = arena.map_identity()
	t.check(not driver._lot6_map_matches(view, 7),
		"CI coop V4 : l'identité vide du réservoir ne confirme pas une salle")
	view["ident"] = arena.current_gen.duplicate(true)
	view["coop_geometry"] = "autre empreinte"
	t.check(not driver._lot6_map_matches(view, 7),
		"CI coop V4 : une autre géométrie est refusée malgré une identité égale")
	driver.free()
	arena.free()

	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, TestArena.SABREUR)
	await t._frames(5)
	var bot := HeroBot.new()
	bot.hero = hero
	bot._out = hero.intent
	var sim := ReachSim.new(TerrainGrid.new(8, 8))
	var foot := sim.spot_key(hero.global_position)
	sim.spots[foot] = hero.global_position
	var old_destination := Vector2i(74, 27)
	sim.runs[foot] = 0
	bot._edge = {"kind": &"jump", "to": old_destination}
	bot._edge_from = foot
	bot._edge_stall = 3.0
	bot._edge_frame = 4
	bot._steps = [bot._edge]
	bot._exec_edge(sim, 0.1)
	t.check(bot._edge.is_empty() and bot._steps.is_empty() and bot._fails.is_empty(),
		"CI coop V4 : une destination absente invalide le plan sans pénaliser une bande")
	bot._edge = {"kind": &"jump", "to": foot}
	bot._edge_stall = 3.0
	bot._steps = [bot._edge, {"suivant": true}]
	bot._exec_edge(sim, 0.1)
	t.check(bot._edge.is_empty() and bot._steps.size() == 1 and bot._fails.is_empty(),
		"CI coop V4 : une arrivée sur la bande prévue conserve l'étape suivante")
	bot.free()
	await t._cleanup(world)
