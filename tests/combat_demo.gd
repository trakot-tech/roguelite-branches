extends Node
## Démonstration automatique (bot) des deux héros en combat, pour vidéo et captures.
## Vidéo : godot --path . --resolution 1280x720 --write-movie <f.avi> res://tests/combat_demo.tscn -- --shots=<dossier>
## Le pilotage est celui du bot de test : ce n'est pas une démonstration du ressenti humain.

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const UPSCALE: int = 3
const SEGMENTS: Array[Dictionary] = [
	{"hero": SABREUR, "enc": &"grunts", "secs": 9.0, "boss_hp": 1.0},
	{"hero": SABREUR, "enc": &"boss", "secs": 13.0, "boss_hp": 1.0},
	{"hero": MAGE, "enc": &"boss", "secs": 19.0, "boss_hp": 0.45},
	{"hero": MAGE, "enc": &"grunts", "secs": 6.0, "boss_hp": 1.0},
]

var _shots_dir: String = ""
var _taken: Dictionary = {}
var _capturing: bool = false
var _arena: TestArena
var _hero: Hero


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			_shots_dir = arg.substr(8)
	if _shots_dir != "":
		DirAccess.make_dir_recursive_absolute(_shots_dir)
	_arena = ARENA_SCENE.instantiate()
	_arena.start_encounter = &"grunts"
	_hero = _arena.get_node("Hero")
	_hero.use_device_input = false
	add_child(_arena)
	var bot := HeroBot.new()
	bot.hero = _hero
	_arena.add_child(bot)
	_arena.hud.toggle_help()
	for seg: Dictionary in SEGMENTS:
		_hero.apply_data(seg["hero"])
		_arena.load_encounter(seg["enc"])
		await get_tree().physics_frame
		if _arena.boss != null and float(seg["boss_hp"]) < 1.0:
			var hp: int = _arena.boss.health.max_hp
			_arena.boss.receive_hit(DamageInfo.make(int(hp * (1.0 - float(seg["boss_hp"]))), &"demo"), null)
		_arena.hud.encounter_name = "Démo bot : %s" % _hero.data.display_name
		for i: int in int(float(seg["secs"]) * 60.0):
			await get_tree().physics_frame
			_watch_events()
	get_tree().quit()


## Capture la première occurrence de chaque situation lisible, par héros.
func _watch_events() -> void:
	if _shots_dir == "" or _capturing:
		return
	var who: String = _hero.data.hero_id
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		var e := node as Enemy
		if e == null or not e.is_alive() or e.current == null:
			continue
		if e.phase == Enemy.Phase.WINDUP and e.windup_progress() > 0.55:
			_shot("%s_telegraphe_%s" % [who, e.current.id])
		elif e.phase == Enemy.Phase.ACTIVE:
			_shot("%s_impact_%s" % [who, e.current.id])
	if _hero.is_dodging():
		_shot("%s_esquive" % who)
	if _hero.state == Hero.State.HURT:
		_shot("%s_touche" % who)
	if _arena.boss != null and is_instance_valid(_arena.boss) and _arena.boss.boss_phase == 2:
		_shot("%s_boss_phase2" % who)


func _shot(key: String) -> void:
	if _taken.has(key):
		return
	_taken[key] = true
	_capturing = true
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var size := image.get_size()
	if size.x <= 640:
		image.resize(size.x * UPSCALE, size.y * UPSCALE, Image.INTERPOLATE_NEAREST)
	image.save_png(_shots_dir.path_join("%02d_%s.png" % [_taken.size(), key]))
	_capturing = false
