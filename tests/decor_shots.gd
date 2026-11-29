extends Node
## Captures des décors (pas headless) :
## studio-display godot --path . --display-driver x11 --rendering-driver opengl3 --audio-driver Dummy \
##   --fixed-fps 60 res://tests/decor_shots.tscn -- --out=<dossier>
## Image interne 640×360 agrandie ×2.

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const MENU: PackedScene = preload("res://scenes/ui/main_menu.tscn")
const UPSCALE: int = 2

var _out_dir: String = "user://captures_decors"


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var menu: Node = MENU.instantiate()
	add_child(menu)
	menu.show_screen(&"main")
	await _frames(10)
	await _capture("decors_01_titre")
	menu.queue_free()
	await _frames(3)
	await _places()
	get_tree().quit()


func _new_arena(sector: StringName) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = sector
	arena.get_node("Hero").use_device_input = false
	add_child(arena)
	await _frames(5)
	if arena.hud.is_help_visible():
		arena.hud.toggle_help()
	return arena


func _places() -> void:
	var arena := await _new_arena(SectorDefs.START)
	await _frames(40)
	await _capture("decors_02_refuge")
	arena.hero.global_position = Vector2(300, 320)
	await _frames(40)
	await _capture("decors_03_refuge_milieu")
	arena.hero.global_position = Vector2(870, 320)
	await _frames(40)
	await _capture("decors_04_refuge_sortie_B")
	arena.load_sector(&"a1", "from_refuge")
	await _frames(40)
	await _capture("decors_05_route_A_bas")
	arena.hero.global_position = Vector2(400, 40)
	await _frames(40)
	await _capture("decors_06_route_A_haut")
	arena.load_sector(&"b1", "from_refuge")
	await _frames(40)
	await _capture("decors_07_route_B")
	arena.hero.global_position = Vector2(1300, 320)
	await _frames(40)
	await _capture("decors_08_route_B_fin")
	arena.load_sector(&"a1", "from_refuge")
	arena.load_sector(SectorDefs.CONVERGENCE, "from_a")
	arena.hero.global_position = Vector2(170, 208)
	await _frames(120)
	await _capture("decors_09_carrefour_bataille")
	var units: Array = get_tree().get_nodes_in_group(&"faction_units")
	if not units.is_empty():
		var cx: float = 0.0
		for u: Node in units:
			cx += (u as Node2D).global_position.x
		arena.hero.global_position = Vector2(cx / units.size() + 110.0, 320)
		await _frames(30)
		var fighters: Array = get_tree().get_nodes_in_group(&"faction_units")
		var fx: float = 0.0
		for u2: Node in fighters:
			fx += (u2 as Node2D).global_position.x
		var screen_x: int = int(fx / maxi(fighters.size(), 1) - (arena.camera.get_screen_center_position().x - 320.0))
		await _capture("decors_13_carrefour_combat_rapproche", Rect2i(clampi(screen_x - 107, 0, 426), 240, 214, 120), 3)
	arena.hero.global_position = Vector2(560, 320)
	await _frames(120)
	await _capture("decors_10_carrefour_sol")
	arena.load_sector(SectorDefs.LAIR, "from_carrefour")
	await _frames(60)
	await _capture("decors_11_repaire")
	arena.load_sector(&"chef_puits")
	await _frames(5)
	arena.hero.global_position = Vector2(268, 320)
	await _frames(40)
	await _capture("decors_14_destructible")
	arena.load_sector(&"grunts")
	await _frames(5)
	var grunts: Array = get_tree().get_nodes_in_group(&"enemies")
	if not grunts.is_empty():
		arena.hero.global_position = (grunts[0] as Node2D).global_position + Vector2(-60, 0)
	for i: int in 8:
		await _frames(12)
		await _capture("decors_12_ennemi_%d" % i)
	arena.queue_free()
	await _frames(3)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _capture(capture_name: String, crop: Rect2i = Rect2i(), scale: int = UPSCALE) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if crop.size != Vector2i.ZERO:
		image = image.get_region(crop)
	var size := image.get_size()
	image.resize(size.x * scale, size.y * scale, Image.INTERPOLATE_NEAREST)
	var path := _out_dir.path_join(capture_name + ".png")
	image.save_png(path)
	print("capture : ", path)
