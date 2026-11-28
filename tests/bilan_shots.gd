extends Node
## Captures du bilan d'expédition (outil) : victoire/défaite x texte normal/agrandi.
## Lancement (écran virtuel requis) : godot --path . --rendering-driver opengl3 --audio-driver Dummy res://tests/bilan_shots.tscn -- <dossier>
const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")


func _ready() -> void:
	var out: String = "user://bilan_shots"
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	GameSettings.path_override = "user://bilan_shots_cfg.cfg"
	for victory: bool in [true, false]:
		for large: bool in [false, true]:
			GameSettings.large_text = large
			var arena: TestArena = ARENA_SCENE.instantiate()
			arena.start_encounter = SectorDefs.START
			arena.auto_respawn = false
			var h: Hero = arena.get_node("Hero")
			h.data = SABREUR
			h.use_device_input = false
			add_child(arena)
			for i in 3:
				await get_tree().process_frame
			arena._take_gate(arena.gate_by_id(&"exit_a"))
			await get_tree().process_frame
			arena.conflict.alignment = WorldState.CRETES
			if victory:
				arena.run["chief_defeated"] = String(WorldState.PUITS)
				arena._arrival_reason = "fin_contenu"
			else:
				arena._arrival_reason = "echec"
			arena.load_sector(SectorDefs.START, "")
			for i in 6:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.resize(img.get_width() * 2, img.get_height() * 2, Image.INTERPOLATE_NEAREST)
			var path: String = out.path_join("bilan_%s_%s.png" % ["victoire" if victory else "defaite", "agrandi" if large else "normal"])
			img.save_png(path)
			print("capture : ", path)
			arena.queue_free()
			await get_tree().process_frame
	get_tree().quit()
