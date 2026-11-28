extends Node
## Démonstration J7 (bots de test, pas un test humain) : présentation de la démo et menu, puis une
## expédition en coop locale accélérée (×1,5) montrant l'entraide des ennemis, la source de soin,
## une trouvaille et sa récompense, le menu de pause (« Comment jouer »), le chef et le bilan de fin.
## Vidéo : godot --path . --resolution 960x540 --fixed-fps 30 --write-movie <f.avi> res://tests/j7_demo.tscn

const MENU_SCENE: PackedScene = preload("res://scenes/ui/main_menu.tscn")
const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const SAVE_DIR: String = "user://j7_demo"

var _caption: Label
var _arena: TestArena


func _ready() -> void:
	if DirAccess.dir_exists_absolute(SAVE_DIR):
		for f: String in DirAccess.get_files_at(SAVE_DIR):
			DirAccess.remove_absolute(SAVE_DIR.path_join(f))
	GameSettings.path_override = "user://j7_demo_reglages.cfg"
	SessionLog.dir_override = "user://j7_demo_journal"
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_caption = Label.new()
	_caption.position = Vector2(8, 340)
	_caption.add_theme_font_size_override("font_size", 10)
	_caption.add_theme_color_override("font_color", Color(1, 0.95, 0.6))
	_caption.add_theme_color_override("font_outline_color", Color.BLACK)
	_caption.add_theme_constant_override("outline_size", 3)
	layer.add_child(_caption)
	# 1) Présentation puis menu (navigation simulée à la manette).
	GameSettings.intro_seen = false
	GameSettings.save_settings()
	GameSettings.load_settings()
	var menu: MainMenu = MENU_SCENE.instantiate()
	menu.dry_run = true
	menu.save_dir = SAVE_DIR
	add_child(menu)
	_say("Démo J7 (bots, pas un test humain) — premier lancement : présentation des limites de la démo.")
	await _hold(4.0)
	await _shot("01_presentation_demo")
	await _pad(JOY_BUTTON_A)
	_say("Menu entièrement utilisable à la manette (croix + A) : héros, solo, coop, comment jouer, options, nouveau monde.")
	for i: int in 4:
		await _hold(0.5)
		await _pad(JOY_BUTTON_DPAD_DOWN)
	await _hold(1.5)
	await _shot("02_menu_manette")
	menu.queue_free()
	await _hold(0.2)
	# 2) Expédition en coop locale, accélérée.
	Engine.time_scale = 1.5
	_arena = ARENA_SCENE.instantiate()
	_arena.start_encounter = SectorDefs.START
	_arena.save_dir = SAVE_DIR
	_arena.net_config = {"mode": "solo"}
	_arena.quit_after_abandon = false
	_arena.get_node("Hero").use_device_input = false
	add_child(_arena)
	await _hold(0.2)
	_arena.spawn_guest(&"mage")
	_arena.load_sector(SectorDefs.START)
	var bots: Array[HeroBot] = []
	for h: Hero in [_arena.hero, _arena.hero_for_slot(2)]:
		var bot := HeroBot.new()
		bot.hero = h
		bot.noise_seed = h.player_slot
		bot.engage_faction = _arena.conflict.attacker
		bot.collect_rewards = true
		_arena.add_child(bot)
		bots.append(bot)
	var runner := RouteRunner.new()
	runner.route = "A"
	_arena.add_child(runner)
	runner.start(_arena, bots)
	_say("Refuge → route A. Les ennemis attendent leur tour, s'alertent (signal bleu) et se protègent (bouclier).")
	var showed_heal: bool = false
	var showed_pause: bool = false
	var n: int = 0
	while not runner.done and n < 60 * 200:
		await get_tree().physics_frame
		n += 1
		if _arena.encounter == &"a1" and not showed_heal and n > 60 * 6:
			showed_heal = true
			await _show_heal(bots)
		if _arena.encounter == SectorDefs.CONVERGENCE and not showed_pause:
			showed_pause = true
			_say("Pause (Start / Échap) : jamais un abandon. « Comment jouer » s'adapte au clavier ou à la manette.")
			_arena.toggle_pause()
			await _hold(0.6)
			_arena.pause_menu._show_help()
			await _hold(3.0)
			await _shot("05_pause_comment_jouer")
			_arena.pause_menu._on_a()
			await _hold(0.4)
			_arena.toggle_pause()
			_say("Carrefour : le premier coup volontaire choisit le camp. Puis le chef du camp adverse.")
		if _arena.encounter == SectorDefs.LAIR and _arena.tier_boss != null and is_instance_valid(_arena.tier_boss) and not _arena.tier_boss.is_alive():
			_say("Chef vaincu : palier 1 franchi, récompenses individuelles, retour au refuge.")
	Engine.time_scale = 1.0
	_say("Bilan au refuge : fin de la démo annoncée clairement (sans fausse victoire finale).")
	await _hold(2.0)
	await _shot("06_fin_de_demo")
	await _hold(2.0)
	GameSettings.path_override = ""
	SessionLog.dir_override = ""
	get_tree().quit()


## Source de soin : le Sabreur, un peu blessé, y boit (une fois) ; puis la trouvaille de l'alcôve.
func _show_heal(bots: Array[HeroBot]) -> void:
	var src: HealSource = null
	for c: Node in _arena.actors.get_children():
		if c is HealSource:
			src = c
	if src == null:
		return
	bots[0].set_physics_process(false)
	var h := _arena.hero
	h.health.hp = maxi(h.health.hp - 30, 30)
	h.global_position = src.global_position
	h.velocity = Vector2.ZERO
	_say("Soin rare : une source par route (vasque verte « + »), une fois par héros, +25 % des PV.")
	await _hold(0.8)
	for i: int in 45:
		h.intent.interact_held = true
		await get_tree().physics_frame
	h.intent.interact_held = false
	await _hold(0.5)
	await _shot("03_source_de_soin")
	await _hold(1.0)
	_say("Trouvaille : une récompense individuelle se révèle (relique ou technique), lieu mémorisé comme découverte.")
	h.global_position = Vector2(160, 38)
	h.velocity = Vector2.ZERO
	await _hold(1.5)
	await _shot("04_trouvaille_recompense")
	await _hold(1.0)
	bots[0].set_physics_process(true)


func _pad(button: JoyButton) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = true
	get_viewport().push_input(e)
	await _hold(0.1)
	var u := e.duplicate() as InputEventJoypadButton
	u.pressed = false
	get_viewport().push_input(u)


func _say(text: String) -> void:
	_caption.text = text


func _hold(seconds: float) -> void:
	for i: int in int(seconds * 60.0):
		await get_tree().physics_frame


func _shot(capture_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://docs/media_j7")
	img.save_png(ProjectSettings.globalize_path("res://docs/media_j7/%s.png" % capture_name))
