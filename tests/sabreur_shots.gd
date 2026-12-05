extends Node2D
## Captures des coups du Sabreur (V2.2), avec le HUD, puis de l'aide et de « Comment jouer ». Rendu réel, dossier --out=.

var out: String = "user://captures_sabreur"


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	GameSettings.path_override = "user://test_sabreur_shots.cfg"
	var body := StaticBody2D.new()
	var col := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(2000, 40)
	col.shape = shape
	body.add_child(col)
	body.position = Vector2(320, 280)
	body.collision_layer = Combat.WORLD_MASK
	add_child(body)
	for c: Array in [["charge", &"heavy", 25], ["charge_prete", &"heavy", 48], ["garde", &"guard", 4], ["percee", &"tech", 6], ["ultime", &"ultimate", 12], ["plongeon", &"heavy", 5]]:
		var h: Hero = (load("res://scenes/heroes/hero.tscn") as PackedScene).instantiate()
		h.data = load("res://data/heroes/sabreur.tres")
		h.use_device_input = false
		h.position = Vector2(300, 260)
		add_child(h)
		var hud := Hud.new()
		hud.hero = h
		add_child(hud)
		await _frames(20)
		if c[0] == "plongeon":
			h.intent.jump_pressed = true
			h.intent.jump_held = true
			await _frames(16)
		h.ultimate_charge = Hero.ULTIMATE_CHARGE_MAX
		h.intent.heavy_held = true
		h.intent.set(String(c[1]) + "_pressed", true)
		await _frames(c[2])
		await _shot(c[0])
		if c[0] == "garde":
			hud.toggle_help()
			if not hud.is_help_visible():
				hud.toggle_help()
			await _frames(3)
			await _shot("aide")
		hud.queue_free()
		h.queue_free()
		await _frames(3)
	for large: bool in [false, true]:
		GameSettings.large_text = large
		var menu: Node = (load("res://scenes/ui/main_menu.tscn") as PackedScene).instantiate()
		add_child(menu)
		await _frames(20)
		menu.show_screen(&"howto")
		await _frames(10)
		await _shot("comment_jouer_%s" % ("grand" if large else "normal"))
		menu.queue_free()
		await _frames(3)
	get_tree().quit()


func _shot(shot_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(shot_name + ".png"))


func _frames(n: int) -> void:
	for i: int in n:
		await get_tree().physics_frame
