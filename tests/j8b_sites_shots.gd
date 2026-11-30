extends Node
## J8-b u7 : captures avant/après des sites fixes (refuge, carrefour, repaire), en jeu.
## avant = habillage peint J7 (blocs en tuiles) ; après = TerrainSkin sur la grille visuelle (J8).
## studio-display godot --path . --display-driver x11 --rendering-driver opengl3 --audio-driver Dummy \
##   --fixed-fps 60 res://tests/j8b_sites_shots.tscn -- --out=<dossier>
## Par site : deux cadrages (entrée par défaut, puis point haut du site), agrandis ×2.

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const UPSCALE: int = 2
const SPOTS: Dictionary = {
	&"refuge": [Vector2(480, 320), Vector2(110, 152)],
	&"carrefour": [Vector2(170, 208), Vector2(1040, 320)],
	&"repaire": [Vector2(130, 320)],
}

var _out_dir: String = "user://captures_sites"
## --site=refuge : un seul site ; --prefix=u8_ : préfixe des fichiers ; --modes=avant,apres
var _only: StringName = &""
var _prefix: String = ""
var _modes: Array[String] = ["avant", "apres"]
## --siteskin : u11, habillage de la grille visuelle des sites (sites creusés désactivés, site_skin_enabled vrai) ;
## --noatlas : atlas procédural de secours (comparaison avec l'atlas peint).
var _siteskin: bool = false


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.substr(6)
		elif arg.begins_with("--site="):
			_only = StringName(arg.substr(7))
		elif arg.begins_with("--prefix="):
			_prefix = arg.substr(9)
		elif arg == "--siteskin":
			_siteskin = true
		elif arg == "--noatlas":
			TerrainSkin.painted_enabled = false
		elif arg.begins_with("--modes="):
			_modes = []
			for m: String in arg.substr(8).split(","):
				_modes.append(m)
	DirAccess.make_dir_recursive_absolute(_out_dir)
	for mode: String in _modes:
		var arena: TestArena = ARENA.instantiate()
		arena.generated_routes = mode == "apres"
		if _siteskin and mode == "apres":
			arena.dug_sites_enabled = false
			arena.site_skin_enabled = true
		arena.start_encounter = SectorDefs.START
		arena.get_node("Hero").use_device_input = false
		add_child(arena)
		await _frames(5)
		if arena.hud.is_help_visible():
			arena.hud.toggle_help()
		for id: StringName in SPOTS:
			if _only != &"" and id != _only:
				continue
			arena.load_sector(id, SectorDefs.default_entry(id))
			await _frames(20)
			var k: int = 0
			for p: Vector2 in SPOTS[id]:
				k += 1
				arena.hero.global_position = p
				arena.hero.velocity = Vector2.ZERO
				await _frames(25)
				await _capture("%s%s_%s_%d" % [_prefix, id, mode, k])
		arena.queue_free()
		await _frames(5)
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
