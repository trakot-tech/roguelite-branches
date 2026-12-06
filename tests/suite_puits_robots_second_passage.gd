extends "res://tests/suite_gen_visible_lot1.gd"


func run(runner: Node) -> void:
	t = runner
	tree = runner.get_tree()
	runner_scene = tree.current_scene
	_check_mage()
	var auto_quit := tree.auto_accept_quit
	await _check_reserve_recovery()
	tree.auto_accept_quit = auto_quit


func _check_mage() -> void:
	var card := MapPool.load_def(&"a1", 17)
	var nav := MapPool.load_nav(card)
	t.check(not nav.is_empty(), "Puits 51803 : graphe de la Descente")
	if nav.is_empty():
		return
	var sim: ReachSim = nav["sim"]
	var bot := HeroBot.new()
	var web_feet := Vector2(601.5291, 55.92528)
	var web_target := Vector2(673.2214, 39.92526 - 4.5)
	t.check(bot._descent_mage_aim(sim.grid, web_feet, 1, web_target) != 0,
		"Puits 51803 Web : le Mage tire sur le rat de la corniche malgré le faible angle")
	var linux_feet := Vector2(1457.608, 63.92527)
	var linux_target := Vector2(1480.602, 15.92527 - 4.5)
	t.check(bot._line_of_sight(sim.grid, linux_feet + MageKit.MUZZLE, linux_target)
		and bot._descent_mage_aim(sim.grid, linux_feet, 1, linux_target) == 0,
		"Puits 51803 Linux : le rayon passe, le projectile heurte la corniche")
	var start := bot._spot_under(sim, linux_feet)
	if sim.spots.has(start):
		var approach := bot._descent_combat_spot(sim, start, linux_target, true, linux_feet)
		t.check(sim.spots.has(approach) and approach != start and sim.human_plan(start, approach) != null,
			"Puits 51803 Linux : un autre appui permet le tir sur le rat")
	else:
		t.check(false, "Puits 51803 Linux : position d’arrêt sur le graphe")
	bot.free()


func _check_reserve_recovery() -> void:
	var dir := "user://test_puits_retour_reserve_%d" % Time.get_ticks_usec()
	var path := SaveStore.recovery_path(dir)
	t.check(SaveStore.write(SaveStore.world_path(dir), "monde", {"world": {"world_seed": 51803}}),
		"Puits 51803 : monde du test enregistré")
	var arena := _launch(dir, {"hero": &"sabreur"})
	if not is_instance_valid(arena):
		t.check(false, "Puits 51803 : ouverture du solo public")
		_clean_dir(dir)
		return
	if not (_cross(arena, &"exit_a", BiomeLayout.ENTRY)
			and _cross(arena, &"puits_passage", BiomeLayout.CACHOT)
			and _cross(arena, &"puits_detour", BiomeLayout.RESERVE)):
		await _close(arena)
		_clean_dir(dir)
		return
	var earlier := SaveStore.read(path, "reprise")
	t.check(earlier.get("sector", &"") == BiomeLayout.RESERVE, "Puits 51803 : seuil initial de la Réserve")
	for node: Node in arena.actors.get_children():
		var chest := node as RewardPedestal
		if is_instance_valid(chest) and chest.offer_kind == &"coffre":
			arena.hero.position = chest.position
			arena.hero.intent.interact_held = true
			chest._physics_process(RewardPedestal.TAKE_TIME)
			arena.hero.intent.interact_held = false
			break
	if not _cross(arena, &"puits_retour", BiomeLayout.CACHOT):
		await _close(arena)
		_clean_dir(dir)
		return
	var fumee := FumeeExport.new()
	fumee.arena = arena
	var expected := fumee._checkpoint()
	var saved := SaveStore.read(path, "reprise")
	t.check(expected.get("gold", 0) == TestArena.ROOM_CHEST_GOLD and SaveStore.last_error == ""
		and FumeeExport.matches_reserve_checkpoint(saved, expected)
		and not FumeeExport.matches_reserve_checkpoint(earlier, expected),
		"Puits 51803 : le fichier principal remplace le seuil de la Réserve par le retour au Cachot")
	await _close(arena)

	arena = _launch(dir, {"hero": &"mage", "recovery": "resume"})
	if is_instance_valid(arena):
		fumee.arena = arena
		t.check(not arena.recovered_from.is_empty() and fumee._checkpoint() == expected,
			"Puits 51803 : reprise du Sabreur à l’arrivée du Cachot avec le coffre acquis")
		await _close(arena)
	else:
		t.check(false, "Puits 51803 : ouverture de la reprise")
	fumee.free()
	_clean_dir(dir)
