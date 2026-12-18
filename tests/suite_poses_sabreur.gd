extends RefCounted

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")


func run(t: Node) -> void:
	_check_atlas(t)
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, SABREUR)
	var kit := hero.kit as SabreurKit
	var previous_effects: int = GameSettings.effects_mode
	GameSettings.effects_mode = 1
	await t._frames(5)

	hero.intent.aim = Vector2.UP
	hero.intent.attack_pressed = true
	await t._frames(2)
	t.check(hero.art.pick(hero) == &"slash_up", "Sabreur : léger vers le haut en effets réduits")
	var replica := SabreurKit.new()
	replica.apply_net_state(kit.net_state())
	t.check(replica.locked_pose == &"slash_up", "Sabreur : pose répliquée")
	replica.apply_net_state({"fx": [], "attack_pose": 1})
	t.check(replica.locked_pose == &"", "Sabreur : pose réseau mal typée ignorée")
	replica.restore_links(kit.link_state())
	t.check(replica.locked_pose == &"slash_up", "Sabreur : pose restaurée pour le rejeu")
	replica.restore_links({})
	t.check(replica.locked_pose == &"", "Sabreur : état de mouvement ancien accepté")
	await t._frames(25)
	t.check(hero.art.pick(hero) == &"idle", "Sabreur : retour au repos après le léger")
	# La fenêtre de combo (CTT : T juste après C = projection) doit être expirée : ici le lourd est libre.
	await t._frames(20)

	hero.intent.aim = Vector2.DOWN
	hero.intent.heavy_pressed = true
	hero.intent.heavy_held = true
	await t._frames(12)
	t.check(hero.art.pick(hero) == &"attack_3", "Sabreur : préparation du lourd conservée")
	hero.intent.aim = Vector2.ZERO
	hero.intent.heavy_held = false
	await t._frames(2)
	t.check(hero.art.pick(hero) == &"slash_down", "Sabreur : lourd vers le bas selon la visée mémorisée")
	await t._frames(30)

	hero.intent.dodge_pressed = true
	await t._frames(14)
	hero.intent.attack_pressed = true
	await t._frames(2)
	t.check(hero.art.pick(hero) == &"dash_exit", "Sabreur : pose distincte à la sortie d'esquive")
	await t._frames(30)

	GameSettings.effects_mode = 2
	kit.launch_ultimate(hero, SabreurKit.PRECISION_ID)
	t.check(hero.art.pick(hero) == &"precision_cut", "Sabreur : Coupe lisible sans effets")
	await t._frames(30)
	t.check(kit.locked_pose == &"" and hero.art.pick(hero) == &"idle",
		"Sabreur : la Coupe libère la pose à la fin du verrou")
	GameSettings.effects_mode = previous_effects
	await t._cleanup(world)


func _check_atlas(t: Node) -> void:
	var sheet: Dictionary = SpriteCatalog.SHEETS[&"sabreur"]
	var frame: Vector2i = sheet["frame"]
	var pivot: Vector2i = sheet["pivot"]
	t.check(frame == Vector2i(96, 64) and pivot == Vector2i(48, 56), "Sabreur : cadre et pivot communs")
	var texture := load(sheet["tex"]) as Texture2D
	var flash := load(sheet["mask"]) as Texture2D
	var regions := SpriteArt.region_mask(&"sabreur")
	if texture == null or flash == null or regions == null:
		t.check(false, "Sabreur : planche et deux masques chargeables")
		return
	var pixels := texture.get_image()
	t.check(pixels.get_size() == Vector2i(576, 1280) and flash.get_size() == texture.get_size()
		and regions.get_size() == texture.get_size(), "Sabreur : planche et masques alignés")
	var animations: Dictionary = sheet["anims"]
	for pose: StringName in SabreurKit.ATTACK_POSES:
		if pose == &"reprise_salto":
			# Pose virtuelle : le salto tourne l'image de l'attaque aérienne autour du torse (hero_art.gd).
			t.check(animations.has(&"air_attack"), "Sabreur : le salto s'appuie sur l'attaque aérienne")
			continue
		var info: Dictionary = animations.get(pose, {})
		if info.is_empty():
			t.check(false, "Sabreur : animation présente (%s)" % pose)
			continue
		if _single_cell(t, pixels, frame, info, "Sabreur", pose):
			continue
		var frame_count: int = info["frames"]
		t.check(frame_count == 2 and not bool(info["loop"]), "Sabreur : deux images sans boucle (%s)" % pose)
		var row: int = info["row"]
		for column: int in frame_count:
			var rect := Rect2i(Vector2i(column, row) * frame, frame)
			var bounds := pixels.get_region(rect).get_used_rect()
			t.check(bounds.has_area() and bounds.end.y == pivot.y
				and bounds.position.x <= pivot.x and bounds.end.x > pivot.x,
				"Sabreur : appui et taille utile de %s, image %d" % [pose, column])


## Pose unique des combos (GPT de Bobby, 17/12) : une case libre de l'atlas (colonne « col »), non bouclée, non vide.
## Les poses aériennes (salto, tornade) ne posent pas les pieds au pivot : leur appui est vérifié par les suites CB-17.
func _single_cell(t: Node, pixels: Image, frame: Vector2i, info: Dictionary, hero: String, pose: StringName) -> bool:
	if int(info.get("frames", 0)) != 1:
		return false
	var cell := Vector2i(int(info.get("col", 0)), int(info["row"]))
	var bounds := pixels.get_region(Rect2i(cell * frame, frame)).get_used_rect()
	t.check(not bool(info["loop"]) and bounds.has_area(), "%s : pose unique non vide (%s)" % [hero, pose])
	return true
