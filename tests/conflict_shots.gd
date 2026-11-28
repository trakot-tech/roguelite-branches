extends Node
## Captures du conflit J4 (pas headless) :
## godot --path . --fixed-fps 60 res://tests/conflict_shots.tscn -- --out=<dossier>
## Trois expéditions mises en scène : arrivée par A (observation), sans intervention ;
## arrivée par B, soutien des défenseurs (bascule visible) ; repaire avec le chef adverse.

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const UPSCALE: int = 2

var _out_dir: String = "user://captures_j4"


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(_out_dir)
	await _no_intervention()
	await _support_defenders()
	get_tree().quit()


func _new_arena() -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.get_node("Hero").use_device_input = false
	add_child(arena)
	await _frames(5)
	if arena.hud.is_help_visible():
		arena.hud.toggle_help()  # aide clavier masquée pour la lisibilité des captures
	return arena


func _no_intervention() -> void:
	var arena := await _new_arena()
	arena.load_sector(&"a1")
	arena.load_sector(SectorDefs.CONVERGENCE, "from_a")
	arena.hero.global_position = Vector2(170, 208)
	await _frames(60)
	await _capture("01_arrivee_A_bataille_en_cours")
	await _frames(300)
	await _capture("02_porteurs_a_la_reserve")
	while not arena.conflict.resolved:
		await _frames(10)
	await _frames(20)
	await _capture("03_sans_intervention_assaillants_vainqueurs")
	var foot := RunGraph.gate_foot(arena.gate_by_id(&"to_lair").data)
	arena.hero.global_position = foot
	await _frames(60)
	await _capture("04_repaire_chef_des_defenseurs")
	arena.queue_free()
	await _frames(3)


func _support_defenders() -> void:
	var arena := await _new_arena()
	arena.spawn_guest(&"mage")
	arena.load_sector(SectorDefs.START)
	await _frames(3)
	arena.load_sector(&"b1")
	arena.load_sector(SectorDefs.CONVERGENCE, "from_b")
	await _frames(30)
	await _capture("05_arrivee_B_coop")
	var st: ConflictState = arena.conflict
	for h: Hero in arena.present_heroes():
		h.global_position = Vector2(560 + 20 * h.player_slot, 320)
		var bot := HeroBot.new()
		bot.hero = h
		bot.noise_seed = h.player_slot
		bot.engage_faction = st.attacker
		arena.add_child(bot)
	while not st.is_engaged():
		await _frames(1)
	await _frames(20)
	await _capture("06_bascule_soutien_defenseurs")
	await _frames(90)
	await _capture("07_assaillants_hostiles_defenseurs_allies")
	while not st.resolved:
		await _frames(10)
	await _frames(20)
	await _capture("08_defenseurs_vainqueurs_avec_equipe")
	arena.queue_free()
	await _frames(3)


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
