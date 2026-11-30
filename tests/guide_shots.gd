extends Node
## Début guidé : captures de chaque étape à l'écran (J7 au clavier, J8 creusé à la manette PS5), cartons E0, dialogue
## de Vernelle, sac lesté (télégraphe), renfort E8, pause « Passer le guide ». Pas headless (rendu réel) :
## studio-display godot --path . --display-driver x11 --rendering-driver opengl3 --audio-driver Dummy \
##   --fixed-fps 60 res://tests/guide_shots.tscn -- --out=<dossier>
## Réglages écrits dans un fichier à part (jamais les réglages réels).

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const UPSCALE: int = 2

var _out_dir: String = "user://captures_guide"


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(_out_dir)
	GameSettings.path_override = "user://guide_shots_reglages.cfg"
	for j8: bool in [false, true]:
		var tag: String = "j8_ps5" if j8 else "j7_clavier"
		InputHints.using_pad = j8
		GameSettings.pad_style_mode = 2 if j8 else 0
		GameSettings.guide_done = false
		# E0 : cartons (joués par le menu avant l'arrivée ; ici seuls, sur écran vide).
		var cards := GuideCards.new()
		cards.read_events = false
		add_child(cards)
		await _frames(20)
		await _capture("guide_%s_e0_carton1" % tag)
		cards.skip_all()
		var arena := await _arena(j8, false)
		await _frames(10)
		var g: DebutGuide = arena.guide
		await _look(arena, 470.0)
		await _capture("guide_%s_e1_bouger" % tag)
		g.done[&"bouger"] = true
		await _look(arena, 430.0, -1)
		await _capture("guide_%s_e2_sauter" % tag)
		g.done[&"sauter"] = true
		await _look(arena, 360.0 if not j8 else 340.0, 1, 264.0)
		await _capture("guide_%s_e3_descendre" % tag)
		g.done[&"descendre"] = true
		var p: TrainingDummy = g._pantin()
		await _look(arena, p.global_position.x - 24.0, 1)
		await _capture("guide_%s_e5_attaquer" % tag)
		g.done[&"attaquer"] = true
		await _frames(4)
		await _capture("guide_%s_e6_zone" % tag)
		g.done[&"zone"] = true
		var bag: GuideBag = p.guide_bag
		await _look(arena, bag.global_position.x - 70.0, 1)
		await _capture("guide_%s_e7_esquiver_invite" % tag)
		arena.hero.global_position = Vector2(bag.global_position.x - 20.0, 318.0)
		await _frames(30)
		await _capture("guide_%s_e7_sac_telegraphe" % tag)
		await _frames(60)
		if not j8:
			# E4 : dialogue du guide avec Vernelle.
			var v: NpcActor = g._vernelle()
			await _look(arena, v.global_position.x - 18.0, 1)
			arena.npc_talk.press(&"interact")
			await _frames(3)
			arena.npc_talk.release(&"interact")
			await _frames(30)
			await _capture("guide_%s_e4_vernelle_dialogue" % tag)
			arena.npc_talk.close()
			await _frames(10)
			# Pause : « Passer le guide ».
			arena.toggle_pause()
			await _frames(5)
			await _capture("guide_%s_pause_passer_le_guide" % tag)
			arena.toggle_pause()
			await _frames(10)
		g.done[&"esquiver"] = true
		g.mark(&"esquiver")
		g._said.erase("guide.bulle.vasque")
		g._said.erase("guide.bulle.depart")
		g._say("guide.bulle.depart", true)
		await _look(arena, 600.0, 1)
		await _capture("guide_%s_e9_bulle_depart" % tag)
		# E8 : sur la route, renfort de l'invite « boire » (PV pleins).
		arena.hero.global_position = Vector2(915, 318)
		await _frames(70)
		var src: HealSource = null
		for n: Node in get_tree().get_nodes_in_group(&"heal_sources"):
			src = n as HealSource
		if src != null:
			await _look(arena, src.global_position.x, 1, src.global_position.y)
			await _capture("guide_%s_e8_source_renfort" % tag)
		arena.queue_free()
		await _frames(3)
	InputHints.using_pad = false
	GameSettings.pad_style_mode = 0
	DirAccess.remove_absolute("user://guide_shots_reglages.cfg")
	get_tree().quit()


func _arena(j8: bool, _cards: bool) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.generated_routes = j8
	arena.start_encounter = SectorDefs.START
	arena.auto_respawn = false
	arena.net_config = {"guide": true}
	arena.get_node("Hero").use_device_input = false
	add_child(arena)
	await _frames(5)
	if arena.hud.is_help_visible():
		arena.hud.toggle_help()
	arena.npc_talk.read_device = false
	return arena


func _look(arena: TestArena, x: float, face: int = 1, y: float = 320.0) -> void:
	arena.hero.global_position = Vector2(x, y - 2.0)
	arena.hero.velocity = Vector2.ZERO
	arena.hero.facing = face
	await _frames(2)
	arena.camera.reset_smoothing()
	await _frames(30)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _capture(capture_name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var size := image.get_size()
	image.resize(size.x * UPSCALE, size.y * UPSCALE, Image.INTERPOLATE_NEAREST)
	var path := _out_dir.path_join(capture_name + ".png")
	image.save_png(path)
	print("capture : ", path)
