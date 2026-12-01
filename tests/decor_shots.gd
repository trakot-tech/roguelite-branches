extends Node
## Lancer avec le pilote graphique, depuis la racine. Voir docs/ROCHE_RAPPORT.md.

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const MENU: PackedScene = preload("res://scenes/ui/main_menu.tscn")
const UPSCALE := 2
const SHOTS := [
	["j8_refuge", &"refuge", true, Vector2(400, 204)],
	["j8_a1", &"a1", true, Vector2.ZERO],
	["j8_a1_sortie", &"a1", true, Vector2.ZERO],
	["j8_b1", &"b1", true, Vector2.ZERO],
	["j8_carrefour", &"carrefour", true, Vector2(440, 210)],
	["j8_repaire", &"repaire", true, Vector2(320, 180)],
	["j7_refuge", &"refuge", false, Vector2(385, 180)],
	["j7_a1", &"a1", false, Vector2(480, 180)],
	["guide", &"refuge", true, Vector2(700, 180)],
]

var _out_dir := "res://docs/media_decor"
var _failed := false
var _legacy_mode := false
## --hero=mage : captures avec le Mage (Sabreur par défaut).
var _hero := ""


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("decor_shots exige un affichage graphique.")
		get_tree().quit(1)
		return
	_legacy_mode = "--legacy" in OS.get_cmdline_user_args()
	if _legacy_mode:
		_out_dir = "user://captures_decors"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.substr(6)
		elif arg.begins_with("--hero="):
			_hero = arg.substr(7)
	var error := DirAccess.make_dir_recursive_absolute(_out_dir)
	if error != OK:
		push_error("Dossier de captures : %s" % error_string(error))
		get_tree().quit(1)
		return
	if _legacy_mode:
		await _legacy()
	else:
		for shot: Array in SHOTS:
			await _shot(shot[0], shot[1], shot[2], shot[3])
	get_tree().quit(1 if _failed else 0)


func _shot(capture_name: String, sector: StringName, j8: bool, camera_center: Vector2) -> void:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = sector
	if _hero != "":
		arena.net_config = {"hero": StringName(_hero)}
	arena.generated_routes = j8
	arena.auto_respawn = false
	arena.get_node("Hero").use_device_input = false
	if j8 and SectorBuilder.is_generated(sector):
		var def := MapPool.load_def(sector, 0)
		if def.is_empty():
			push_error("Carte de capture absente : %s" % sector)
			_failed = true
			arena.free()
			return
		arena._forced_gen = def["gen"]
	if capture_name == "guide":
		arena.net_config = {"guide": false, "net_test": true}
	add_child(arena)
	if arena.hud.is_help_visible():
		arena.hud.toggle_help()
	if capture_name == "guide":
		arena.guide.test_guided_slots = [NetSync.HOST_SLOT]
	await _frames(5)
	if capture_name == "guide" and not is_instance_valid(arena.guide.pantin):
		push_error("Pantin du guide absent.")
		_failed = true
	arena.set_process(false)
	if capture_name == "j8_a1_sortie":
		var gates: Array = arena.effective_def()["gates"]
		if not gates.is_empty():
			camera_center = RunGraph.gate_foot(gates[0]) + Vector2(-140, -85)
	if camera_center == Vector2.ZERO:
		camera_center = arena.hero.global_position + Vector2(200, -90)
	arena.camera.global_position = camera_center
	arena.camera.reset_smoothing()
	arena.camera.force_update_scroll()
	await _capture(capture_name)
	arena.queue_free()
	await get_tree().process_frame


func _legacy() -> void:
	var menu: Node = MENU.instantiate()
	add_child(menu)
	menu.show_screen(&"main")
	await _frames(10)
	await _capture("decors_01_titre")
	menu.queue_free()
	await _frames(3)
	await _places()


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
	var error := image.save_png(path)
	if error == OK:
		print("Capture : ", path)
	else:
		push_error("Capture %s : %s" % [path, error_string(error)])
		_failed = true
