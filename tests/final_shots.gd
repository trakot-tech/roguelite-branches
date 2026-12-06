extends Node2D
## Poses dans la Retenue, avec deux héros espacés et les quatre modes de confort.

const ARENA := preload("res://scenes/arena/test_arena.tscn")

var out: String = "user://captures_final"


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
		elif arg == "--web-frame":
			get_window().size = Vector2i(640, 360)
	if DirAccess.make_dir_recursive_absolute(out) != OK:
		get_tree().quit(1)
		return

	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = true
	arena.net_config = {"net_test": true}
	arena.auto_respawn = false
	add_child(arena)
	arena._take_gate(arena.gate_by_id(&"exit_a"))
	arena.run["biome"] = String(WorldGraph.FINAL_ID)
	arena.run["boss_id"] = String(WorldGraph.FINAL_ID)
	arena.run[WorldGraph.FINAL_ACCESS] = true
	arena.run["completed_biomes"] = [String(BiomeLayout.PUITS), String(BiomeLayout.CRETES), String(BiomeLayout.FORET)]
	arena.load_sector(BiomeLayout.FINAL_ROOM, "arrival")
	var boss := arena.tier_boss as BossVeilleur
	if not is_instance_valid(boss) or not is_instance_valid(arena._retenue_art):
		push_error("La salle de capture n’a pas chargé le Veilleur et ses conduites.")
		get_tree().quit(1)
		return

	var hero := arena.local_hero()
	var partner := arena.spawn_guest(&"mage")
	hero.use_device_input = false
	partner.use_device_input = false
	boss.set_physics_process(false)
	hero.global_position = Vector2(394, 280)
	partner.global_position = Vector2(60, 280)
	for _tick: int in 4:
		await get_tree().physics_frame
	boss.target = hero

	for mode: String in ["normal", "daltonisme", "effets_reduits", "effets_desactives"]:
		GameSettings.colorblind_mode = 1 if mode == "daltonisme" else 0
		GameSettings.effects_mode = maxi(["normal", "effets_reduits", "effets_desactives"].find(mode), 0)
		arena._retenue_art.frame = 0
		boss.phase = Enemy.Phase.IDLE
		boss.current = null
		boss._zones.clear()
		if not await _shot(boss, mode):
			get_tree().quit(1)
			return
		for attack: AttackSpec in [boss.valve, boss.sweep, boss.roots, boss.drain_sweep]:
			boss.phase = Enemy.Phase.IDLE
			boss.start_attack(attack)
			if boss.phase != Enemy.Phase.WINDUP:
				push_error("Attaque refusée pour la capture : %s" % attack.id)
				get_tree().quit(1)
				return
			boss.phase_time = attack.windup * 0.6
			if not await _shot(boss, mode, attack.id):
				get_tree().quit(1)
				return
			# Présente l'impact sans jouer ses dégâts.
			boss.phase = Enemy.Phase.ACTIVE
			boss.phase_time = attack.active * 0.6
			if not await _shot(boss, mode, attack.id):
				get_tree().quit(1)
				return

		boss._zones.clear()
		boss.phase = Enemy.Phase.RECOVERY
		boss.current = null
		boss.phase_time = BossVeilleur.PHASE_PAUSE
		if not await _shot(boss, mode):
			get_tree().quit(1)
			return
		boss.current = boss.drain_sweep
		boss.phase_time = BossVeilleur.DRAIN_OPENING
		if not await _shot(boss, mode):
			get_tree().quit(1)
			return
		boss.phase = Enemy.Phase.DEAD
		boss.current = null
		arena._update_retenue_art()
		if arena._retenue_art.frame != 1 or not await _shot(boss, mode):
			get_tree().quit(1)
			return
	get_tree().quit()


func _shot(boss: BossVeilleur, mode: String, attack: StringName = &"") -> bool:
	boss.queue_redraw()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var name_parts: PackedStringArray = [mode, String(boss.art_anim())]
	if attack != &"":
		name_parts.append(String(attack))
	var path: String = out.path_join("_".join(name_parts) + ".png")
	if get_viewport().get_texture().get_image().save_png(path) != OK:
		push_error("Échec de l’écriture de la capture %s" % path)
		return false
	return true
