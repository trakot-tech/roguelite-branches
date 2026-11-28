extends Node
## Captures de contrôle visuel (pas headless) :
## godot --path . --fixed-fps 60 res://tests/screenshot_tour.tscn -- --out=<dossier>
## Enregistre l'image interne 640×360 agrandie ×3 (rendu équivalent au plein écran 1080p).

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const UPSCALE: int = 3

var _out_dir: String = "user://captures"
var _arena: Node2D
var _hero: Hero


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(_out_dir)
	_arena = ARENA.instantiate()
	add_child(_arena)
	_hero = _arena.get_node("Hero")
	_hero.use_device_input = false
	await _tour()
	get_tree().quit()


func _tour() -> void:
	await _frames(10)
	await _capture("01_depart_sabreur")
	_hero.intent.move = 1.0
	await _frames(75)
	_hero.intent.move = 0.0
	await _frames(5)
	_hero.intent.attack_pressed = true
	await _frames(3)
	await _capture("02_sabreur_combo")
	await _frames(15)
	_hero.intent.attack_pressed = true
	await _frames(15)
	_hero.intent.attack_pressed = true
	await _frames(3)
	await _capture("03_sabreur_coup_final")
	await _frames(20)
	_hero.intent.zone_pressed = true
	await _frames(3)
	await _capture("04_sabreur_onde")
	_arena.swap_hero()
	await _frames(20)
	_hero.intent.move = -1.0
	await _frames(20)
	_hero.intent.move = 0.0
	await _frames(2)
	_hero.intent.move = 0.01
	_hero.facing = 1
	_hero.intent.attack_held = true
	await _frames(20)
	await _capture("05_mage_tirs")
	_hero.intent.attack_held = false
	await _frames(20)
	_hero.intent.zone_pressed = true
	await _frames(4)
	await _capture("06_mage_zone_telegraphe")
	await _frames(8)
	await _capture("07_mage_zone_impact")
	await _frames(30)
	_hero.intent.jump_pressed = true
	_hero.intent.jump_held = true
	await _frames(8)
	_hero.intent.aim = Vector2(1, -1)
	_hero.intent.dodge_pressed = true
	await _frames(4)
	await _capture("08_mage_esquive_aerienne")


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
	print("capture : ", path, " (interne ", size, ")")
