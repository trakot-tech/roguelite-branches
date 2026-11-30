extends Node
## J8-b u11 : télégraphes des chefs sur le repaire creusé avec l'atlas peint et le fond de caverne (pas headless).
## studio-display godot --path . --display-driver x11 --rendering-driver opengl3 --audio-driver Dummy \
##   --fixed-fps 60 res://tests/u11_shots.tscn -- --out=<dossier>

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const UPSCALE: int = 2

var _out_dir: String = "user://captures_u11"


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var arena: TestArena = ARENA.instantiate()
	arena.generated_routes = true
	arena.start_encounter = &"chef_puits"
	arena.auto_respawn = false
	arena.get_node("Hero").use_device_input = false
	add_child(arena)
	await _frames(5)
	if arena.hud.is_help_visible():
		arena.hud.toggle_help()
	var b := arena.tier_boss as BossPuits
	b._gap = 1.0e9
	arena.hero.global_position = Vector2(400, 320)
	b.facing = -1
	await _frames(30)
	b.target = b._find_target()
	b.start_attack(b.slam)
	await _frames(30)
	await _capture("u11_puits_telegraphe_martelement")
	await _frames(90)
	arena.hero.global_position = Vector2(320, 214)
	await _frames(20)
	b.target = b._find_target()
	b.start_attack(b.stones)
	await _frames(30)
	await _capture("u11_puits_telegraphe_pierres_passerelle")
	arena.queue_free()
	await _frames(3)
	get_tree().quit()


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
