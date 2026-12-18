extends RefCounted

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")


func run(t: Node) -> void:
	var cfg: Dictionary = SpriteCatalog.SHEETS[&"sabreur"]
	var sheet: Texture2D = load(cfg["tex"])
	var white: Texture2D = load(cfg["mask"])
	var regions: Texture2D = SpriteArt.region_mask(&"sabreur")
	t.check(cfg["frame"] == Vector2i(96, 64) and cfg["pivot"] == Vector2i(48, 56),
		"CB17-07 · grille et pivot Sabreur inchangés")
	t.check(sheet.get_size() == Vector2(576, 1280) and white.get_size() == sheet.get_size()
		and regions != null and regions.get_size() == sheet.get_size(), "CB17-07 · atlas, masque et régions superposables")
	var src := sheet.get_image()
	var distinct := {}
	var nonempty := true
	for name: StringName in cfg["anims"]:
		if not String(name).begins_with("sab_"):
			continue
		var cell: Rect2 = SpriteArt.frame_source(&"sabreur", name, 0.0)
		var irect := Rect2i(cell)
		nonempty = nonempty and Rect2i(Vector2i.ZERO, src.get_size()).encloses(irect)
		nonempty = nonempty and src.get_region(irect).get_used_rect().has_area()
		distinct[irect.position] = true
	t.check(nonempty and distinct.size() == 23, "CB17-07 · 23 poses nouvelles valides et distinctes")
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, SABREUR)
	var dummy: TrainingDummy = t._spawn_dummy(world, 130.0)
	var impact_poses: Array[StringName] = []
	dummy.health.damaged.connect(func(info: DamageInfo, _hp: int) -> void:
		if info.ability_id == &"sabreur_slash":
			impact_poses.append(hero.kit.locked_pose))
	await t._frames(5)
	for _c: int in range(4):
		hero.intent.attack_pressed = true
		await t._frames(20)
	t.check(impact_poses == [&"sab_c1", &"sab_c2", &"sab_c3", &"sab_c4", &"sab_c5", &"sab_c6", &"sab_c7"],
		"CB17-07 · quatre appuis, les sept poses suivent les vrais contacts")
	await t._cleanup(world)
