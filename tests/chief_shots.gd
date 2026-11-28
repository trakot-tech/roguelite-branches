extends Node
## Captures des chefs de faction J5-a (pas headless) :
## godot --path . --fixed-fps 60 res://tests/chief_shots.tscn -- --out=<dossier>
## Chaque attaque est déclenchée volontairement pour montrer son télégraphe.

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const UPSCALE: int = 2

var _out_dir: String = "user://captures_j5a"


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(_out_dir)
	await _puits()
	await _cretes()
	await _lair_retreat()
	get_tree().quit()


func _arena(sector: StringName) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = sector
	arena.auto_respawn = false
	arena.get_node("Hero").use_device_input = false
	add_child(arena)
	await _frames(5)
	if arena.hud.is_help_visible():
		arena.hud.toggle_help()
	return arena


func _attack(b: TierBoss, spec: AttackSpec, wait: int) -> void:
	b.target = b._find_target()
	b.start_attack(spec)
	await _frames(wait)


func _puits() -> void:
	var arena := await _arena(&"chef_puits")
	var b := arena.tier_boss as BossPuits
	b._gap = 1.0e9
	arena.hero.global_position = Vector2(400, 320)
	b.facing = -1
	await _frames(30)
	await _attack(b, b.slam, 30)
	await _capture("01_puits_martelement_telegraphe")
	await _frames(25)
	await _capture("02_puits_onde_au_sol")
	await _frames(60)
	arena.hero.global_position = Vector2(320, 214)
	await _frames(20)
	await _attack(b, b.stones, 30)
	await _capture("03_puits_pierres_sur_heros_perche")
	await _frames(90)
	arena.hero.global_position = Vector2(560, 214)
	b.global_position = Vector2(290, 320)
	b.facing = -1
	await _frames(5)
	await _attack(b, b.ram, 35)
	await _capture("04_puits_charge_vers_pilier")
	await _frames(40)
	await _capture("05_puits_pilier_brise")
	arena.queue_free()
	await _frames(3)


func _cretes() -> void:
	var arena := await _arena(&"chef_cretes")
	var b := arena.tier_boss as BossCretes
	b._gap = 1.0e9
	arena.hero.global_position = Vector2(115, 262)
	await _frames(30)
	await _attack(b, b.leap, 30)
	await _capture("06_cretes_bond_marque_sur_plateforme")
	await _frames(90)
	arena.hero.global_position = Vector2(470, 320)
	b.global_position = Vector2(600, 320)
	await _frames(10)
	await _attack(b, b.trail, 30)
	await _capture("07_cretes_trainee_telegraphe")
	await _frames(55)
	await _capture("08_cretes_braises_qui_couvent")
	await _frames(40)
	await _capture("09_cretes_sol_brulant")
	await _frames(240)
	arena.hero.global_position = Vector2(330, 320)
	b.global_position = Vector2(440, 320)
	await _frames(5)
	await _attack(b, b.lance, 30)
	await _capture("10_cretes_lance_bloquee_par_pilier")
	arena.queue_free()
	await _frames(3)


## Vraie expédition : sans intervention au carrefour -> chef du Puits au repaire, puis retraite.
func _lair_retreat() -> void:
	var arena := await _arena(SectorDefs.START)
	arena.load_sector(&"a1")
	arena.load_sector(SectorDefs.CONVERGENCE, "from_a")
	arena.load_sector(SectorDefs.LAIR)
	await _frames(40)
	await _capture("11_repaire_chef_du_puits")
	arena.tier_boss.health.hp = 1
	arena.tier_boss.receive_hit(DamageInfo.from_player(1, 5, &"t"), null)
	await _frames(30)
	await _capture("12_chef_bat_en_retraite_palier_franchi")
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
