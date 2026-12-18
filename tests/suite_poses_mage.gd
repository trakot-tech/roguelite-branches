extends RefCounted

const MAGE: HeroData = preload("res://data/heroes/mage.tres")


func run(t: Node) -> void:
	_check_atlas(t)
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, MAGE)
	var kit := hero.kit as MageKit
	var previous_effects: int = GameSettings.effects_mode
	GameSettings.effects_mode = 1
	await t._frames(8)

	hero.intent.aim = Vector2.UP
	hero.intent.attack_pressed = true
	await t._frames(2)
	t.check(hero.art.pick(hero) == &"shot_up", "Mage : trait vers le haut en effets réduits")
	await t._frames(16)
	t.check(hero.art.pick(hero) == &"idle" and kit.locked_pose == &"", "Mage : retour au repos après le trait")

	# CB-20261217-02 : T juste après C ouvre la nova (CTT) ; la fenêtre doit être expirée. Le Triangle seul
	# n'existe plus qu'en version chargée (≥ 0,6 s), dont la pose est celle du tir orienté (beam_*).
	await t._frames(25)
	hero.intent.heavy_pressed = true
	hero.intent.heavy_held = true
	await t._frames(40)
	hero.intent.aim = Vector2.DOWN
	hero.intent.heavy_held = false
	await t._frames(2)
	t.check(hero.art.pick(hero) == &"beam_down", "Mage : lourd chargé selon la visée basse au relâchement")
	await t._frames(20)

	hero.intent.aim = Vector2.ZERO
	hero.intent.dodge_pressed = true
	await t._frames(14)
	hero.intent.aim = Vector2.UP
	hero.intent.attack_pressed = true
	await t._frames(2)
	t.check(hero.art.pick(hero) == &"shot_dash_exit", "Mage : silhouette distincte de sortie d’esquive")
	await t._frames(16)

	GameSettings.effects_mode = 2
	hero.intent.aim = Vector2.ZERO
	for direction: Vector2 in [Vector2.RIGHT, Vector2(-1, -1), Vector2(1, 1)]:
		hero.intent.shoot = HeroIntent.encode_aim(direction)
		kit.launch_ultimate(hero, MageKit.BEAM_ID)
		var expected: StringName = &"beam_cast"
		if direction.y < 0.0:
			expected = &"beam_up"
		elif direction.y > 0.0:
			expected = &"beam_down"
		t.check(hero.art.pick(hero) == expected, "Mage : Rayon orienté sans effets (%s)" % expected)
		_check_received(t, kit, expected, direction, hero.facing)
		await t._frames(24)
		t.check(kit.locked_pose == &"" and hero.art.pick(hero) == &"idle",
			"Mage : le Rayon libère la pose à la fin du verrou")
	GameSettings.effects_mode = previous_effects
	await t._cleanup(world)


func _check_received(t: Node, kit: MageKit, expected: StringName, direction: Vector2, facing: int) -> void:
	var replica := MageKit.new()
	replica.apply_net_state(kit.net_state())
	var expected_facing: int = int(signf(direction.x))
	t.check(replica.locked_pose == expected and replica.locked_pose_facing(facing) == expected_facing
		and facing == 1, "Mage : la pose et son miroir sont répliqués sans changer l’orientation du héros")
	replica.apply_net_state({"attack_pose": 1})
	t.check(replica.locked_pose == &"", "Mage : pose réseau mal typée ignorée")
	replica.restore_links(kit.link_state())
	t.check(replica.locked_pose == expected and replica.locked_pose_facing(facing) == expected_facing,
		"Mage : état de pose restauré pour le rejeu")
	replica.restore_links({})
	t.check(replica.locked_pose == &"" and replica.locked_pose_facing(facing) == facing,
		"Mage : état de mouvement ancien accepté")


func _check_atlas(t: Node) -> void:
	var sheet: Dictionary = SpriteCatalog.SHEETS[&"mage"]
	var frame: Vector2i = sheet["frame"]
	var pivot: Vector2i = sheet["pivot"]
	t.check(frame == Vector2i(96, 64) and pivot == Vector2i(48, 56), "Mage : cadre et pivot communs")
	var texture := load(sheet["tex"]) as Texture2D
	var flash := load(sheet["mask"]) as Texture2D
	var regions := SpriteArt.region_mask(&"mage")
	if texture == null or flash == null or regions == null:
		t.check(false, "Mage : planche et deux masques chargeables")
		return
	var pixels := texture.get_image()
	t.check(pixels.get_size() == Vector2i(576, 1152) and flash.get_size() == texture.get_size()
		and regions.get_size() == texture.get_size(), "Mage : planche et masques alignés")
	var animations: Dictionary = sheet["anims"]
	for pose: StringName in MageKit.ATTACK_POSES:
		var info: Dictionary = animations.get(pose, {})
		if info.is_empty():
			t.check(false, "Mage : animation présente (%s)" % pose)
			continue
		var frame_count: int = info["frames"]
		var key_pose: bool = String(pose).begins_with("mage_cast_")
		var first_col: int = int(info.get("col", 0))
		t.check(frame_count == (1 if key_pose else 2) and not bool(info["loop"]),
			"Mage : nombre de cellules par pose sans boucle (%s)" % pose)
		var row: int = info["row"]
		for column: int in frame_count:
			var rect := Rect2i(Vector2i(first_col + column, row) * frame, frame)
			var bounds := pixels.get_region(rect).get_used_rect()
			t.check(bounds.has_area() and bounds.end.y == pivot.y
				and bounds.position.x <= pivot.x and bounds.end.x > pivot.x,
				"Mage : appui et taille utile de %s, image %d" % [pose, column])
