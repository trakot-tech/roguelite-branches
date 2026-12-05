extends RefCounted

const FAUCHEUSE: HeroData = preload("res://data/heroes/faucheuse.tres")


func run(t: Node) -> void:
	_check_atlas(t)
	var previous_effects: int = GameSettings.effects_mode
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, FAUCHEUSE)
	var kit := hero.kit as FaucheuseKit
	await t._frames(8)
	for awake: bool in [false, true]:
		GameSettings.effects_mode = 2 if awake else 1
		if awake:
			kit.gauge.add(100.0)
		var prefix: String = "awake_" if awake else ""
		var idle := StringName(prefix + "idle")
		for index: int in 3:
			await t._frames(40)
			hero.intent.dodge_pressed = true
			await t._frames(17)
			hero.intent.aim = [Vector2.UP, Vector2.DOWN, Vector2.RIGHT][index]
			hero.intent.attack_pressed = true
			await t._frames(2)
			var pose: StringName = FaucheuseKit.ATTACK_POSES[index]
			t.check(hero.art.pick(hero) == StringName(prefix + String(pose)),
				"Faucheuse : Pas spectral, pose %s (Éveil %s)" % [pose, awake])
			_check_received(t, kit, pose)
			await t._frames(20)
			t.check(hero.art.pick(hero) == idle and kit.locked_pose == &"",
				"Faucheuse : retour au repos après la sortie")
		kit.launch_ultimate(hero, FaucheuseKit.SWEEP_ID)
		t.check(hero.art.pick(hero) == StringName(prefix + "scythe_sweep"),
			"Faucheuse : Balayage de faux avec effets réduits ou désactivés")
		_check_received(t, kit, &"scythe_sweep")
		await t._frames(26)
		t.check(hero.art.pick(hero) == idle and kit.locked_pose == &"",
			"Faucheuse : retour au repos après le Balayage")
	GameSettings.effects_mode = previous_effects
	await t._cleanup(world)


func _check_received(t: Node, kit: FaucheuseKit, pose: StringName) -> void:
	var replica := FaucheuseKit.new()
	replica.apply_net_state(kit.net_state())
	t.check(replica.locked_pose == pose and replica.gauge.awakened == kit.gauge.awakened,
		"Faucheuse coop : pose et Éveil reçus")
	replica.apply_net_state({"attack_pose": 1})
	t.check(replica.locked_pose == &"", "Faucheuse coop : pose mal typée ignorée")
	replica.restore_links(kit.link_state())
	t.check(replica.locked_pose == pose, "Faucheuse coop : pose restaurée pour le rejeu")
	replica.restore_links({})
	t.check(replica.locked_pose == &"", "Faucheuse coop : ancien état de mouvement accepté")


func _check_atlas(t: Node) -> void:
	var sheet: Dictionary = SpriteCatalog.SHEETS[&"faucheuse"]
	var frame: Vector2i = sheet["frame"]
	var pivot: Vector2i = sheet["pivot"]
	t.check(frame == Vector2i(96, 64) and pivot == Vector2i(48, 56), "Faucheuse : cadre et pivot communs")
	var texture := load(sheet["tex"]) as Texture2D
	var flash := load(sheet["mask"]) as Texture2D
	var voie := SpriteArt.voie_mask()
	if texture == null or flash == null or voie == null:
		t.check(false, "Faucheuse : planche et deux masques chargeables")
		return
	var pixels := texture.get_image()
	t.check(pixels.get_size() == Vector2i(576, 1728) and flash.get_size() == texture.get_size()
		and voie.get_size() == texture.get_size(), "Faucheuse : planche et masques alignés")
	var animations: Dictionary = sheet["anims"]
	for prefix: String in ["", "awake_"]:
		for pose: StringName in FaucheuseKit.ATTACK_POSES:
			var key := StringName(prefix + String(pose))
			var info: Dictionary = animations.get(key, {})
			if info.is_empty():
				t.check(false, "Faucheuse : animation présente (%s)" % key)
				continue
			var count: int = info["frames"]
			t.check(count == 2 and not bool(info["loop"]), "Faucheuse : deux images sans boucle (%s)" % key)
			var row: int = info["row"]
			for column: int in count:
				var rect := Rect2i(Vector2i(column, row) * frame, frame)
				var bounds := pixels.get_region(rect).get_used_rect()
				t.check(bounds.has_area() and bounds.end.y == pivot.y
					and bounds.position.x <= pivot.x and bounds.end.x > pivot.x,
					"Faucheuse : appui et taille utile de %s, image %d" % [key, column])
