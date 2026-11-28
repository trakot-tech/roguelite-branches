extends Node
## Démonstration des embranchements (J3) : deux héros pilotés par le bot de test, en coop locale,
## parcourent la route A puis la route B (refuge → route → carrefour → repaire → refuge).
## Vidéo : godot --path . --resolution 1280x720 --fixed-fps 24 --write-movie <f.avi> res://tests/route_demo.tscn -- --shots=<dossier>
## PV du boss réduits pour raccourcir la vidéo (indiqué à l'écran). Ce n'est pas un test humain.

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const DEMO_BOSS_HP: int = 60
const UPSCALE: int = 3

var _shots_dir: String = ""
var _arena: TestArena
var _bots: Array[HeroBot] = []
var _shot_index: int = 0
var _waiting_shot: Dictionary = {}
var _route: String = "A"


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			_shots_dir = arg.substr(8)
	if _shots_dir != "":
		DirAccess.make_dir_recursive_absolute(_shots_dir)
	_arena = ARENA_SCENE.instantiate()
	_arena.start_encounter = SectorDefs.START
	_arena.get_node("Hero").use_device_input = false
	add_child(_arena)
	await get_tree().physics_frame
	_arena.hud.toggle_help()
	_arena.spawn_guest(&"mage")
	_arena.load_sector(SectorDefs.START)
	for h: Hero in [_arena.hero, _arena.hero_for_slot(2)]:
		var bot := HeroBot.new()
		bot.hero = h
		bot.noise_seed = h.player_slot
		_arena.add_child(bot)
		_bots.append(bot)
	_arena.sector_entered.connect(_on_sector)
	await _shot_later("refuge_depart", 0.6)
	for route: String in ["A", "B"]:
		_route = route
		var runner := RouteRunner.new()
		runner.route = route
		_arena.add_child(runner)
		runner.start(_arena, _bots)
		var n: int = 0
		while not runner.done and n < 60 * 150:
			await get_tree().physics_frame
			n += 1
			_label()
			_watch_waiting()
		runner.queue_free()
		await _hold(1.0)
	get_tree().quit()


func _label() -> void:
	var def: Dictionary = _arena.sector_def()
	_arena.hud.encounter_name = "Démo bot · route %s · %s" % [_route, def["title"]]
	if _arena.boss != null and is_instance_valid(_arena.boss) and _arena.boss.health.max_hp != DEMO_BOSS_HP:
		_arena.boss.health.max_hp = DEMO_BOSS_HP
		_arena.boss.health.hp = DEMO_BOSS_HP
	if _arena.encounter == SectorDefs.LAIR and _arena.hud.banner == "":
		_arena.hud.banner = "(démo : PV du boss réduits)"


func _on_sector(sector: StringName, _entry: String) -> void:
	_shot_later("route%s_%s" % [_route, sector], 1.0)


## Capture la première attente de groupe à une sortie, par secteur.
func _watch_waiting() -> void:
	var key: String = _route + String(_arena.encounter)
	if _arena.gate_hint != "" and not _waiting_shot.has(key):
		_waiting_shot[key] = true
		_shot_later("route%s_%s_attente_groupe" % [_route, _arena.encounter], 0.0)


func _hold(seconds: float) -> void:
	for i: int in int(seconds * 60.0):
		await get_tree().physics_frame


func _shot_later(capture_name: String, delay: float) -> void:
	if _shots_dir == "":
		return
	await _hold(delay)
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image.get_width() <= 640:
		image.resize(image.get_width() * UPSCALE, image.get_height() * UPSCALE, Image.INTERPOLATE_NEAREST)
	_shot_index += 1
	image.save_png(_shots_dir.path_join("%02d_%s.png" % [_shot_index, capture_name]))
