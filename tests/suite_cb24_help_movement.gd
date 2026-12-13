extends RefCounted
## HUD d’entrée : vrai pas du Sabreur et rendu accéléré (--fixed-fps 240).
const ARENA := preload("res://scenes/arena/test_arena.tscn")


func run(t: Node) -> void:
	var help_at_start := GameSettings.help_at_start
	GameSettings.help_at_start = true
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.auto_respawn = false
	arena.net_config = {"guide": false, "save_dir": ""}
	t.add_child(arena)
	var hero := arena.local_hero()
	var hud := arena.hud
	await t._frames(8)
	var initial: Vector2 = hero.global_position
	t.check(hero.is_on_floor() and hud._intro_help and hud.is_help_visible(),
		"CB24 aide : héros en appui et consigne visible")

	Input.action_press(&"jump")
	await t._frames(6)
	Input.action_release(&"jump")
	t.check(hero.global_position.y < initial.y - 2.0 and absf(hero.global_position.x - initial.x) < 0.01
		and hud._intro_help and hud.is_help_visible(), "CB24 aide : le vrai saut vertical ne masque pas la consigne")
	await t._frames(68)
	t.check(hero.is_on_floor() and hud._intro_help and hud.is_help_visible(),
		"CB24 aide : consigne encore visible après l’atterrissage")

	hero.set_physics_process(false)
	hero.intent.move = 1.0
	await t._frames(8)
	t.check(absf(hero.global_position.x - initial.x) < 0.01 and hud._intro_help and hud.is_help_visible(),
		"CB24 aide : une direction sans déplacement n’est pas une marche")
	hero.intent.move = 0.0
	hero.set_physics_process(true)

	var frame := Engine.get_process_frames()
	var physics := Engine.get_physics_frames()
	Input.action_press(&"move_right")
	await t._frames(12)
	Input.action_release(&"move_right")
	var rendered := Engine.get_process_frames() - frame
	var stepped := Engine.get_physics_frames() - physics
	if OS.get_cmdline_user_args().has("--expect-high-render"):
		t.check(stepped >= 10 and rendered >= stepped * 2,
			"CB24 aide : libération testée à cadence de rendu élevée (%d rendus / %d pas)" % [rendered, stepped])
	t.check(hero.global_position.x - initial.x >= 8.0 and not hud._intro_help and not hud.is_help_visible(),
		"CB24 aide : vraie marche au sol masque la consigne (%d rendus / %d pas)" % [rendered, stepped])

	hud.show_commands_help()
	await t._frames(3)
	t.check(not hud._intro_help and hud.is_help_visible(), "CB24 aide : la réouverture manuelle reste disponible")
	GameSettings.help_at_start = help_at_start
	await t._cleanup(arena)
