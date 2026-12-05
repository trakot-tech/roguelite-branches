extends Node2D
## Captures des annonces dans la salle développeur, avec le HUD et les réglages réels.

const ARENA := preload("res://scenes/arena/test_arena.tscn")

var out: String = "user://captures_geolier"


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
	if DirAccess.make_dir_recursive_absolute(out) != OK:
		get_tree().quit(1)
		return

	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.GEOLIER_TEST
	arena.net_config = {"mode": "solo", "dev": true, "net_test": true}
	var hero := arena.get_node("Hero") as Hero
	hero.use_device_input = false
	add_child(arena)
	var boss := arena.tier_boss as Geolier
	if boss == null:
		push_error("La salle de capture n’a pas chargé le Geôlier.")
		get_tree().quit(1)
		return
	hero.position = Vector2(420, 320)
	boss.set_physics_process(false)
	boss.target = hero
	boss.facing = -1
	for mode: String in ["normal", "daltonisme", "effets_reduits", "effets_desactives"]:
		GameSettings.colorblind_mode = 1 if mode == "daltonisme" else 0
		GameSettings.effects_mode = maxi(["normal", "effets_reduits", "effets_desactives"].find(mode), 0)
		boss.boss_phase = 1
		boss.health.hp = boss.health.max_hp
		for attack: AttackSpec in [boss.lock_strike, boss.falling_grid, boss.double_grid, boss.counterweight_drag]:
			if attack == boss.double_grid:
				boss.health.hp = floori(boss.health.max_hp * 0.5)
				boss._release_counterweight()
			boss.start_attack(attack)
			boss.phase_time = attack.windup * 0.4
			boss.queue_redraw()
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var path: String = out.path_join("%s_%s.png" % [mode, attack.id])
			if get_viewport().get_texture().get_image().save_png(path) != OK:
				push_error("Échec de l’écriture de la capture %s" % path)
				get_tree().quit(1)
				return
	get_tree().quit()
