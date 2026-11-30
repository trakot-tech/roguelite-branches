extends Node
## Exécuter sur la référence avec --phase=avant et sur la version modifiée avec --phase=apres.

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const SECTORS: Array[StringName] = [&"a1", &"b1", &"carrefour", &"repaire", &"chef_puits", &"chef_cretes"]

var _out: String = "res://docs/media_fonds"
var _phase: String = "apres"


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.substr(6)
		elif arg.begins_with("--phase="):
			_phase = arg.substr(8)
	if DisplayServer.get_name() == "headless" or _phase not in ["avant", "apres"]:
		_fail("Un affichage et une phase avant ou apres sont requis.")
		return
	var dir_error := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out))
	if dir_error != OK:
		_fail("Création du dossier de captures impossible (%s)." % error_string(dir_error))
		return

	var arena: TestArena = ARENA.instantiate()
	arena.generated_routes = true
	arena.start_encounter = SectorDefs.START
	arena.save_dir = ""
	arena.auto_respawn = false
	arena.get_node("Hero").use_device_input = false
	add_child(arena)
	arena.world.world_seed = 4242
	await _frames(5)
	if arena.hud.is_help_visible():
		arena.hud.toggle_help()

	for id: StringName in SECTORS:
		arena.load_sector(id, SectorDefs.default_entry(id))
		await _frames(4)
		if arena.terrain_skin == null:
			_fail("TerrainSkin absent pour %s." % id)
			return
		var grid: TerrainGrid = arena.terrain_skin.grid
		arena.hero.global_position = _cave_spot(grid, arena.hero.global_position)
		arena.hero.velocity = Vector2.ZERO
		arena.camera.reset_smoothing()
		await _frames(8)
		arena.camera.reset_smoothing()
		arena.camera.force_update_scroll()
		await RenderingServer.frame_post_draw
		var frame := get_viewport().get_texture().get_image()
		var size := frame.get_size()
		frame.resize(size.x * 2, size.y * 2, Image.INTERPOLATE_NEAREST)
		var path := _out.path_join("%s_%s.png" % [id, _phase])
		var err := frame.save_png(path)
		if err != OK:
			_fail("Écriture de %s impossible (%s)." % [path, error_string(err)])
			return
		print("capture : ", path)
	get_tree().quit()


## Sur un sol praticable, cherche un cadrage abritant suffisamment de paroi.
func _cave_spot(grid: TerrainGrid, fallback: Vector2) -> Vector2:
	var best := fallback
	var best_score := 0
	for x: int in range(4, grid.width - 4, 4):
		for y: int in range(4, grid.height - 1):
			if not grid.is_floor(x, y + 1) or grid.get_cell(x, y) != TerrainGrid.AIR 					or grid.get_back(x, y) != TerrainGrid.BACK_CAVE:
				continue
			var floor_rect := grid.cell_rect(x, y + 1)
			var feet := Vector2(floor_rect.get_center().x, floor_rect.position.y)
			if not grid.body_clear(feet):
				continue
			var score := 0
			for sy: int in range(maxi(0, y - 30), mini(grid.height, y + 8), 4):
				for sx: int in range(maxi(0, x - 36), mini(grid.width, x + 37), 4):
					if grid.get_cell(sx, sy) == TerrainGrid.AIR and grid.get_back(sx, sy) == TerrainGrid.BACK_CAVE:
						score += 1
			if score > best_score:
				best_score = score
				best = feet - Vector2(0, 2)
	return best


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _fail(message: String) -> void:
	push_error(message)
	get_tree().quit(1)
