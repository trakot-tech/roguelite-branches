extends RefCounted

const FAUCHEUSE: HeroData = preload("res://data/heroes/faucheuse.tres")


func run(t: Node) -> void:
	var cfg: Dictionary = SpriteCatalog.SHEETS[&"faucheuse"]
	var tex: Texture2D = load(cfg["tex"])
	var white: Texture2D = load(cfg["mask"])
	var voie: Texture2D = SpriteArt.voie_mask()
	t.check(cfg["frame"] == Vector2i(96, 64) and cfg["pivot"] == Vector2i(48, 56),
		"CB17-06 · cellule et pivot inchangés")
	t.check(tex.get_size() == Vector2(576, 1728) and white.get_size() == tex.get_size()
		and voie != null and voie.get_size() == tex.get_size(), "CB17-06 · les trois textures s'alignent")
	var image := tex.get_image()
	var all := true
	var cells := {}
	for name: StringName in cfg["anims"]:
		var info: Dictionary = cfg["anims"][name]
		for index: int in int(info["frames"]):
			var col: int = index + int(info.get("col", 0))
			var cell := Rect2i(col * 96, int(info["row"]) * 64, 96, 64)
			var box := image.get_region(cell).get_used_rect()
			all = all and box.has_area() and box.position.x > 0 and box.position.y > 0
			all = all and box.end.x < 96 and box.end.y < 64 and not cells.has(cell.position)
			cells[cell.position] = true
	t.check(all and cfg["anims"].size() == 35, "CB17-06 · 27 animations et 8 poses sans doublon ni débordement")
	var empty := image.get_region(Rect2i(SpriteArt.frame_source(&"faucheuse", &"fau_recall_empty", 0.0))).get_used_rect()
	var catch_box := image.get_region(Rect2i(SpriteArt.frame_source(&"faucheuse", &"fau_recall_catch", 0.0))).get_used_rect()
	t.check(empty.has_area() and catch_box.size.x > empty.size.x + 3,
		"CB17-06 · cels sans faux et rattrapage réellement distincts")
	await _recall_pose(t)


func _recall_pose(t: Node) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, FAUCHEUSE)
	var target: Grunt = preload("res://scenes/enemies/grunt.tscn").instantiate()
	target.position = Vector2(135, 320)
	target.max_hp = 200
	target.move_speed = 0.0
	target.poise = 0
	world.add_child(target)
	target._rest = 1.0e9
	await t._frames(5)
	for _c: int in range(3):
		hero.intent.attack_pressed = true
		await t._frames(19)
	hero.intent.heavy_pressed = true
	var seen_empty := false
	var seen_catch := false
	for _frame: int in range(42):
		await t._frames(1)
		seen_empty = seen_empty or (hero.position.x > 170.0 and hero.kit.locked_pose == &"fau_recall_empty")
		seen_catch = seen_catch or hero.kit.locked_pose == &"fau_recall_catch"
	t.check(seen_empty and seen_catch, "CB17-06 · vrai rappel, atlas désarmé après téléportation puis rattrapage")
	await t._cleanup(world)
