extends RefCounted

const Mesure := preload("res://tests/mesure_geolier.gd")


func run(t: Node) -> void:
	var tree: SceneTree = t.get_tree()
	var previous_auto_quit: bool = tree.auto_accept_quit
	var previous_pause: bool = tree.paused
	var previous_sfx: Sfx = Sfx._instance
	var previous_corpses: Array[Dictionary] = Servant.corpses.duplicate()
	for sector: StringName in [SectorDefs.GEOLIER_TEST, Mesure.BOSS_PUITS]:
		for hero_id: StringName in Mesure.HEROES:
			var arena := Mesure.make_arena(sector, hero_id, Mesure.SEEDS[0])
			t.add_child(arena)
			var valid: bool = Mesure.valid_fight(arena, sector, hero_id)
			t.check(valid, "Mesure Geôlier : montage solo %s / %s" % [sector, hero_id])
			if valid:
				var bot := Mesure.add_bot(arena, Mesure.SEEDS[0])
				t.check(bot.hero == arena.hero and not bot.hero.use_device_input \
					and bot.hero.position.is_equal_approx(Mesure.START_FEET) \
					and bot.noise_seed == arena.boss_seed and not arena.auto_respawn,
					"Mesure Geôlier : départ et pilotage %s / %s" % [sector, hero_id])
			arena.free()
	Servant.corpses.assign(previous_corpses)
	Sfx._instance = previous_sfx
	tree.auto_accept_quit = previous_auto_quit
	tree.paused = previous_pause
