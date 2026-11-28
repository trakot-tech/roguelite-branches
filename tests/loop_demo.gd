extends Node
## Démonstration J6 de la PREMIÈRE BOUCLE COMPLÈTE, jouée par deux bots de test en coop locale
## (ce n'est pas un test humain) : refuge → route A → carrefour (soutien des défenseurs par un vrai
## premier coup) → chef adverse (PV réels) → récompenses → retour provisoire et bilan → relance du
## jeu (monde relu depuis la sauvegarde) → route B avec la première manifestation surnaturelle →
## chef → retour. Légendes ajoutées par la démo en haut de l'écran.
## Vidéo : godot --path . --resolution 1280x720 --fixed-fps 30 --write-movie <f.avi> res://tests/loop_demo.tscn -- --shots=<dossier>

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const SAVE_DIR: String = "user://loop_demo"
const UPSCALE: int = 2

var _shots_dir: String = ""
var _arena: TestArena
var _caption: Label
var _shot_index: int = 0
var _expedition: int = 1
## Démo compacte (stabilisation J6) : jeu accéléré ×1,75 ; expédition 1 par la route B en soutenant
## les ASSAILLANTS (premier coup sur le guetteur des défenseurs), expédition 2 par la route A.
var _compact: bool = false


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			_shots_dir = arg.substr(8)
		elif arg == "--compact":
			_compact = true
	if _shots_dir != "":
		DirAccess.make_dir_recursive_absolute(_shots_dir)
	if DirAccess.dir_exists_absolute(SAVE_DIR):
		for f: String in DirAccess.get_files_at(SAVE_DIR):
			DirAccess.remove_absolute(SAVE_DIR.path_join(f))
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	_caption = Label.new()
	_caption.position = Vector2(8, 338)
	_caption.add_theme_font_size_override("font_size", 9)
	_caption.add_theme_color_override("font_color", Color(1, 0.95, 0.6))
	_caption.add_theme_color_override("font_outline_color", Color.BLACK)
	_caption.add_theme_constant_override("outline_size", 3)
	layer.add_child(_caption)
	await _new_arena()
	if _compact:
		Engine.time_scale = 1.75
	_say("Démo bot (pas un test humain)%s — Expédition 1 : aucun phénomène. Route %s, soutien des %s." % [" ×1,75" if _compact else "", "B" if _compact else "A", "assaillants" if _compact else "défenseurs"])
	await _hold(2.5)
	await _shot("01_refuge_depart")
	await _run("B" if _compact else "A", not _compact)
	_say("Retour au refuge : bilan (palier franchi ≠ expédition achevée). Monde sauvegardé.")
	await _hold(4.0)
	await _shot("08_refuge_bilan")
	# Relance du jeu : la sauvegarde du refuge suffit à retrouver le monde.
	_arena.queue_free()
	await _hold(0.2)
	await _new_arena()
	_expedition = 2
	_say("Jeu relancé : monde relu depuis la sauvegarde. Expédition 2 par la route %s : première manifestation." % ("A" if _compact else "B"))
	await _hold(3.0)
	await _run("A" if _compact else "B", false)
	_say("Fin de la démonstration — expéditions complètes réussies : %d (jamais en V1)." % _arena.world.expeditions_completed)
	await _hold(3.0)
	await _shot("16_fin")
	get_tree().quit()


func _new_arena() -> void:
	_arena = ARENA_SCENE.instantiate()
	_arena.start_encounter = SectorDefs.START
	_arena.save_dir = SAVE_DIR
	_arena.get_node("Hero").use_device_input = false
	add_child(_arena)
	await get_tree().physics_frame
	_arena.hud.toggle_help()
	_arena.spawn_guest(&"mage")
	_arena.load_sector(SectorDefs.START)
	await get_tree().physics_frame


func _run(route: String, defenders: bool) -> void:
	var st := _arena.conflict
	var bots: Array[HeroBot] = []
	for h: Hero in [_arena.hero, _arena.hero_for_slot(2)]:
		var bot := HeroBot.new()
		bot.hero = h
		bot.noise_seed = h.player_slot + _expedition * 3
		var target: StringName = st.attacker if defenders else &""
		if _compact and _expedition == 1:
			target = st.defender  # soutien des assaillants par un vrai premier coup (guetteur, route B)
		bot.engage_faction = target
		bot.collect_rewards = true
		_arena.add_child(bot)
		bots.append(bot)
	var runner := RouteRunner.new()
	runner.route = route
	_arena.add_child(runner)
	var shots_taken: Dictionary = {}
	_arena.sector_entered.connect(func(sector: StringName, _e: String) -> void:
		if sector == &"a1" or sector == &"b1":
			_say("Expédition %d · route %s : rencontres et détour (trouvaille)." % [_expedition, route])
		elif sector == &"carrefour":
			_say("Carrefour : la bataille est déjà en cours, aucun choix proposé. Le premier coup fixe le camp.")
			if _compact and _expedition == 1:
				for b: Variant in bots:
					if is_instance_valid(b):
						(b as HeroBot).set_plan.call_deferred([Vector2(870, 264)] as Array[Vector2], &"to_lair")  # après le plan du parcours
		elif sector == &"repaire":
			_say("Repaire : le chef du camp OPPOSÉ à l'équipe (PV réels)."))
	runner.start(_arena, bots)
	var n: int = 0
	while not runner.done and n < 60 * 240:
		await get_tree().physics_frame
		n += 1
		var key: String = "%d_%s" % [_expedition, _arena.encounter]
		if not shots_taken.has(key) and n > 0:
			shots_taken[key] = true
			_shot_later("%s_%s" % ["%02d" % (_shot_index + 1), key], 1.2)
		var imp := _arena.imprint
		if imp != null and is_instance_valid(imp):
			if imp.phase == Imprint.Phase.SURFACED and not shots_taken.has("surfaced"):
				shots_taken["surfaced"] = true
				_say("Le phénomène : des contours deviennent des appuis, le chemin haut perd sa consistance (origine inexpliquée).")
				_shot_later("%02d_affleurement" % (_shot_index + 1), 0.4)
			elif imp.phase == Imprint.Phase.SINKING and not shots_taken.has("sinking"):
				shots_taken["sinking"] = true
				_shot_later("%02d_fin_affleurement_clignote" % (_shot_index + 1), 0.2)
		if _arena.conflict != null and _arena.conflict.is_engaged() and not shots_taken.has("engaged"):
			shots_taken["engaged"] = true
			var c := _arena.conflict
			if c.alignment_cause == "inaction":
				_say("Personne n'est intervenu : les assaillants l'emportent ; le chef adverse sera celui des défenseurs.")
			elif c.alignment == c.defender:
				_say("Premier coup sur les assaillants : l'équipe soutient les défenseurs ; le chef adverse sera celui des assaillants.")
			else:
				_say("Premier coup sur le guetteur des défenseurs : l'équipe soutient les assaillants ; le chef adverse sera celui des défenseurs.")
			_shot_later("%02d_engagement" % (_shot_index + 1), 0.1)
		if _arena.tier_boss != null and is_instance_valid(_arena.tier_boss) and not _arena.tier_boss.is_alive() and not shots_taken.has("won%d" % _expedition):
			shots_taken["won%d" % _expedition] = true
			_say("Chef en retraite : palier 1 franchi (contenu provisoire). Récompenses individuelles, retour ouvert.")
			_shot_later("%02d_palier_franchi" % (_shot_index + 1), 0.5)
	for b: HeroBot in bots:
		b.queue_free()
	runner.queue_free()
	await get_tree().physics_frame


func _say(text: String) -> void:
	_caption.text = text


func _hold(seconds: float) -> void:
	for i: int in int(seconds * 60.0):
		await get_tree().physics_frame


func _shot_later(capture_name: String, delay: float) -> void:
	await _hold(delay)
	await _shot(capture_name)


func _shot(capture_name: String) -> void:
	if _shots_dir == "":
		return
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image.get_width() <= 640:
		image.resize(image.get_width() * UPSCALE, image.get_height() * UPSCALE, Image.INTERPOLATE_NEAREST)
	_shot_index += 1
	image.save_png(_shots_dir.path_join("%s.png" % capture_name))
