extends Node2D
## Captures des poses dans le Bastion et dans les quatre modes de confort.

const ARENA := preload("res://scenes/arena/test_arena.tscn")

var out: String = "user://captures_souverain"


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
	if DirAccess.make_dir_recursive_absolute(out) != OK:
		get_tree().quit(1)
		return

	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.net_config = {"mode": "solo", "dev": true, "net_test": true}
	arena.auto_respawn = false
	var hero := arena.get_node("Hero") as Hero
	hero.use_device_input = false
	add_child(arena)
	arena.biome_rooms_enabled = true
	arena.biome_run = true
	arena.run["biome"] = String(BiomeLayout.CRETES)
	arena.run["boss_id"] = "boss_souverain"
	arena.run["expedition"] = 1
	arena.run["public_cretes"] = true
	arena.load_sector(BiomeLayout.CRETES_BOSS, String(BiomeLayout.CRETES_PASSAGE))
	var boss := arena.tier_boss as BossCretes
	if not is_instance_valid(boss) or not boss._souverain:
		push_error("La salle de capture n’a pas chargé le Souverain.")
		get_tree().quit(1)
		return
	boss.set_physics_process(false)
	hero.set_physics_process(false)
	var feet: Vector2 = boss.position
	hero.position = feet + Vector2(62, 0)
	boss.target = hero
	await get_tree().process_frame

	for mode: String in ["normal", "daltonisme", "effets_reduits", "effets_desactives"]:
		GameSettings.colorblind_mode = 1 if mode == "daltonisme" else 0
		GameSettings.effects_mode = maxi(["normal", "effets_reduits", "effets_desactives"].find(mode), 0)
		boss._phase_pose_until = 0.0
		for attack: AttackSpec in [boss.leap, boss.lance, boss.trail]:
			boss.phase = Enemy.Phase.IDLE
			boss.position = feet
			boss.start_attack(attack)
			if boss.phase != Enemy.Phase.WINDUP or not await _shot(boss, mode):
				get_tree().quit(1)
				return
			# Présente chaque silhouette sans infliger les dégâts du coup de capture.
			boss.phase = Enemy.Phase.ACTIVE
			boss.phase_time = attack.active * 0.6
			if attack == boss.leap:
				boss.position = feet.lerp(boss._leap_to, 0.5) - Vector2(0, BossCretes.LEAP_APEX)
			if not await _shot(boss, mode):
				get_tree().quit(1)
				return
			boss.phase = Enemy.Phase.RECOVERY
			boss.phase_time = attack.recovery
			if attack == boss.leap:
				boss.position = boss._leap_to
				boss._land_pose_cutoff = boss.phase_time - BossCretes.LAND_POSE_TIME
				if not await _shot(boss, mode):
					get_tree().quit(1)
					return
				boss.phase_time = boss._land_pose_cutoff
			if not await _shot(boss, mode):
				get_tree().quit(1)
				return
		boss.phase = Enemy.Phase.IDLE
		boss.current = null
		boss._phase_pose_until = boss._clock + BossCretes.PHASE_POSE_TIME
		if not await _shot(boss, mode):
			get_tree().quit(1)
			return
		boss.phase = Enemy.Phase.DEAD
		for remaining: float in [1.6, 1.0, 0.55]:
			boss.phase_time = remaining
			if not await _shot(boss, mode):
				get_tree().quit(1)
				return
	get_tree().quit()


func _shot(boss: BossCretes, mode: String) -> bool:
	boss.queue_redraw()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var path: String = out.path_join("%s_%s.png" % [mode, boss.art_anim()])
	if get_viewport().get_texture().get_image().save_png(path) != OK:
		push_error("Échec de l’écriture de la capture %s" % path)
		return false
	return true
