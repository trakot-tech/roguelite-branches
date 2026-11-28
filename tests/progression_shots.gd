extends Node
## Captures J5-b / J5-c (pas headless) :
## godot --path . --fixed-fps 60 res://tests/progression_shots.tscn -- --out=<dossier>
## Piédestaux individuels, panneau de remplacement, reliques/technique dans le HUD, états
## (brûlure, givre, marque, entaille), détonation et éclats, Prison de givre sur un chef.

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const GRUNT_SCENE: PackedScene = preload("res://scenes/enemies/grunt.tscn")
const UPSCALE: int = 2

var _out_dir: String = "user://captures_j5bc"


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(_out_dir)
	await _pedestals()
	await _synergies()
	await _frost_on_chief()
	get_tree().quit()


func _arena(sector: StringName, coop: bool) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = sector
	arena.auto_respawn = false
	arena.get_node("Hero").use_device_input = false
	add_child(arena)
	await _frames(5)
	if coop:
		arena.spawn_guest(&"mage")
		arena.load_sector(sector)
		await _frames(3)
	if arena.hud.is_help_visible():
		arena.hud.toggle_help()
	for h: Hero in arena.present_heroes():
		h.health.grant_invulnerability(1000.0)
	return arena


func _grunt(arena: TestArena, x: float) -> Grunt:
	var g: Grunt = GRUNT_SCENE.instantiate()
	g.position = Vector2(x, 320)
	g.max_hp = 2000
	g.poise = 0
	g.move_speed = 0.0
	arena.actors.add_child(g)
	return g


func _pedestals() -> void:
	# Vraie récompense : secteur de route nettoyé en coop -> un piédestal par joueur.
	var arena := await _arena(SectorDefs.START, true)
	arena.load_sector(&"a1")
	await _frames(3)
	for n: Node in arena.actors.get_children():
		if n is Enemy:
			(n as Enemy).health.hp = 1
			(n as Enemy).receive_hit(DamageInfo.from_player(1, 5, &"t"), null)
	await _frames(10)
	var peds: Array = arena.actors.get_children().filter(func(n: Node) -> bool: return n is RewardPedestal)
	if not peds.is_empty():
		arena.hero.global_position = (peds[0] as RewardPedestal).global_position + Vector2(40, 0)
		arena.hero_for_slot(2).global_position = arena.hero.global_position + Vector2(-10, 0)
	await _frames(20)
	await _capture("01_recompenses_individuelles_apres_secteur")
	# Emplacements pleins : panneau de destruction explicite.
	var h := arena.hero
	for id: StringName in [&"echo_frappe", &"fer_leste", &"braise_captive", &"sang_froid", &"pas_de_vent"]:
		h.loadout.add(id)
	h.loadout.technique = &"taillade_montante"
	var mine: RewardPedestal = null
	for p: RewardPedestal in peds:
		if p.owner_slot == 1:
			mine = p
	if mine != null:
		h.global_position = mine.global_position
		await _frames(5)
		h.intent.aim = Vector2(0, 1)
		await _frames(2)
		h.intent.aim = Vector2.ZERO
		await _frames(10)
	await _capture("02_emplacements_pleins_choix_et_confirmation")
	arena.queue_free()
	await _frames(3)


func _synergies() -> void:
	var arena := await _arena(&"grunts", true)
	for n: Node in arena.actors.get_children():
		if n is Grunt:
			n.queue_free()
	await _frames(3)
	var sab := arena.hero
	var mage := arena.hero_for_slot(2)
	var g := _grunt(arena, 420)
	var g2 := _grunt(arena, 480)
	await _frames(3)
	g._rest = 1.0e9
	g2._rest = 1.0e9
	mage.global_position = Vector2(360, 320)
	mage.facing = 1
	sab.global_position = Vector2(600, 320)
	sab.facing = -1
	mage.intent.zone_pressed = true
	await _frames(22)
	await _capture("03_marque_posee_par_le_mage")
	sab.global_position = Vector2(398, 320)
	sab.facing = 1
	await _frames(2)
	sab.intent.attack_pressed = true
	await _frames(5)
	await _capture("04_detonation_par_le_sabreur")
	await _frames(60)
	sab.global_position = Vector2(400, 320)
	sab.zone_cd.remaining = 0.0
	sab.intent.zone_pressed = true
	await _frames(4)
	sab.global_position = Vector2(600, 320)
	mage.global_position = Vector2(240, 320)
	mage.facing = 1
	await _frames(2)
	mage.intent.attack_pressed = true
	await _frames(28)
	await _capture("05_eclats_entaille_par_le_mage")
	arena.queue_free()
	await _frames(3)


func _frost_on_chief() -> void:
	var arena := await _arena(&"chef_cretes", false)
	var b := arena.tier_boss
	b._gap = 1.0e9
	var h := arena.hero
	h.swap_data(preload("res://data/heroes/mage.tres"))
	h.loadout.technique = &"prison_givre"
	h.loadout.add(&"grimoire_reactions")
	h.loadout.add(&"sceau_cooperation")
	h.global_position = Vector2(b.global_position.x - MageKit.ZONE_OFFSET, 320)
	h.facing = 1
	await _frames(5)
	h.intent.zone_pressed = true
	await _frames(20)
	await _capture("06_prison_de_givre_sur_chef_gel_court")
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
