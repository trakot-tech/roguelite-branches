extends Node
## Unité PNJ : captures des cinq PNJ en place (J7 et J8) et de la boîte de dialogue (clavier, manette, texte agrandi).
## Pas headless (rendu réel) :
## studio-display godot --path . --display-driver x11 --rendering-driver opengl3 --audio-driver Dummy \
##   --fixed-fps 60 res://tests/pnj_shots.tscn -- --out=<dossier>

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const UPSCALE: int = 2

var _out_dir: String = "user://captures_pnj"


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(_out_dir)
	for j8: bool in [false, true]:
		var tag: String = "j8" if j8 else "j7"
		var arena := await _arena(j8)
		await _look(arena, 690.0)
		await _capture("pnj_%s_refuge_vernelle_cabre" % tag)
		var tr := _npc(arena, &"tracelin")
		await _look(arena, tr.global_position.x + 56.0, -1, tr.global_position.y)
		await _capture("pnj_%s_refuge_tracelin" % tag)
		if not j8:
			# Première rencontre au refuge J7 : boîte au clavier avec Vernelle, puis en texte agrandi avec Cabre.
			var v := _npc(arena, &"vernelle")
			await _talk(arena, v)
			await _capture("pnj_dialogue_clavier_vernelle")
			arena.npc_talk.close()
			await _frames(10)
			GameSettings.large_text = true
			var c := _npc(arena, &"cabre")
			await _talk(arena, c)
			await _capture("pnj_dialogue_texte_agrandi_cabre")
			arena.npc_talk.close()
			GameSettings.large_text = false
		for id: StringName in [&"a1", &"b1"]:
			arena.load_sector(id, "from_refuge")
			await _frames(4)
			var n := _npc(arena, NpcDefs.ROUTE_NPC[id])
			await _look(arena, n.global_position.x + 70.0 if n != null else 200.0, -1, n.global_position.y if n != null else 320.0)
			await _capture("pnj_%s_%s_%s" % [tag, id, NpcDefs.ROUTE_NPC[id]])
		if j8:
			# Boîte de dialogue à la manette (noms PlayStation) avec Lisandre, route B creusée.
			var l := _npc(arena, &"lisandre")
			if l != null:
				InputHints.using_pad = true
				GameSettings.pad_style_mode = 2
				await _talk(arena, l)
				await _capture("pnj_dialogue_manette_ps5_lisandre")
				arena.npc_talk.close()
				InputHints.using_pad = false
				GameSettings.pad_style_mode = 0
		arena.queue_free()
		await _frames(3)
	get_tree().quit()


func _arena(j8: bool) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.generated_routes = j8
	arena.start_encounter = SectorDefs.START
	arena.auto_respawn = false
	arena.get_node("Hero").use_device_input = false
	add_child(arena)
	await _frames(5)
	if arena.hud.is_help_visible():
		arena.hud.toggle_help()
	arena.npc_talk.read_device = false
	return arena


func _npc(arena: Node, id: StringName) -> NpcActor:
	for n: Node in arena.actors.get_children():
		if n is NpcActor and (n as NpcActor).npc_id == id:
			return n
	return null


func _look(arena: TestArena, x: float, face: int = 1, y: float = 320.0) -> void:
	arena.hero.global_position = Vector2(x, y - 2.0)
	arena.hero.velocity = Vector2.ZERO
	arena.hero.facing = face
	await _frames(2)
	arena.camera.reset_smoothing()
	await _frames(40)


func _talk(arena: TestArena, n: NpcActor) -> void:
	arena.hero.global_position = n.global_position + Vector2(-18.0, -2.0)
	arena.hero.velocity = Vector2.ZERO
	arena.hero.facing = 1
	await _frames(2)
	arena.camera.reset_smoothing()
	await _frames(20)
	arena.npc_talk.press(&"interact")
	await _frames(3)
	arena.npc_talk.release(&"interact")
	await _frames(30)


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
