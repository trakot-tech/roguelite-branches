extends Node
## Captures EN JEU du terrain creusé (J8, réservoir) avec l'habillage : décors peints, héros, ennemis.
## studio-display godot --path . --display-driver x11 --rendering-driver opengl3 --audio-driver Dummy \
##   --fixed-fps 60 res://tests/j8_dressed_shots.tscn -- --out=<dossier>
## Pour chaque route : entrée, chaque groupe d'ennemis, trouvailles, sortie ; image 640×360 agrandie ×2,
## plus une vue d'ensemble réduite de la carte entière (terrain + décor au premier plan seulement).

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const UPSCALE: int = 2

var _out_dir: String = "user://captures_j8_habille"


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var arena: TestArena = ARENA.instantiate()
	arena.generated_routes = true
	arena.start_encounter = SectorDefs.START
	arena.get_node("Hero").use_device_input = false
	add_child(arena)
	await _frames(5)
	if arena.hud.is_help_visible():
		arena.hud.toggle_help()
	for id: StringName in [&"a1", &"b1"]:
		arena.load_sector(id, "from_refuge")
		await _frames(30)
		var def: Dictionary = arena._current_def
		if not def.has("terrain"):
			push_error("pas de carte J8 pour %s" % id)
			continue
		print(id, " identite ", arena.map_identity())
		if OS.get_cmdline_user_args().has("--painted"):
			_paint_backdrop(arena, id)
			await _frames(5)
		var spots: Array = []
		spots.append(["entree", def["spawns"]["entry"]])
		var n: int = 0
		for g: Vector2 in def.get("grunts", []):
			n += 1
			if n % 2 == 1:
				spots.append(["ennemis_%d" % n, g + Vector2(-90, 0)])
		n = 0
		for t: Vector2 in def.get("trouvailles", []):
			n += 1
			spots.append(["trouvaille_%d" % n, t + Vector2(-40, 0)])
		spots.append(["sortie", def["spawns"]["exit"] + Vector2(-60, 0)])
		var k: int = 0
		for s: Array in spots:
			k += 1
			arena.hero.global_position = s[1]
			arena.hero.velocity = Vector2.ZERO
			await _frames(25)
			await _capture("%s_%02d_%s" % [id, k, s[0]])
		await _overview(arena, id)
	get_tree().quit()


## Vue d'ensemble : la caméra est retirée, le monde entier est rendu dans la fenêtre réduit.
func _overview(arena: TestArena, id: StringName) -> void:
	var grid: TerrainGrid = arena._current_def["terrain"]
	var size: Vector2 = grid.size_px()
	var cam := Camera2D.new()
	arena.add_child(cam)
	var z: float = minf(640.0 / size.x, 360.0 / size.y)
	cam.zoom = Vector2(z, z)
	cam.global_position = grid.origin + size * 0.5
	cam.make_current()
	await _frames(10)
	await _capture("%s_00_ensemble" % id)
	cam.queue_free()
	arena.camera.make_current()
	await _frames(3)


## Aperçu : fond peint du lieu (parallaxe far/mid) à la place du ciel uni de TerrainSkin.
func _paint_backdrop(arena: TestArena, id: StringName) -> void:
	var bd: Node2D = SectorDecor.make_backdrop(SectorDecor.place_for(id), arena.camera)
	if bd == null:
		return
	for c: Node in arena.terrain_skin.get_children():
		if c is CanvasItem and (c as CanvasItem).z_index <= -22:
			(c as CanvasItem).visible = false
	arena.level.add_child(bd)
	bd.z_index = -30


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
