extends RefCounted

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")


func run(t: Node) -> void:
	for data: HeroData in [SABREUR, MAGE]:
		_check_sheet(t, data.hero_id)
		await _check_poses(t, data)
	_check_icons(t)
	await _check_old_save_and_pedestal(t)


func _check_sheet(t: Node, id: StringName) -> void:
	var prefix := "res://art/heroes/%s/%s_sheet" % [id, id]
	var sheet := Image.load_from_file(prefix + ".png")
	var flash := Image.load_from_file(prefix + "_mask.png")
	var regions := Image.load_from_file(prefix + "_regions.png")
	var matching := (
		not sheet.is_empty() and sheet.get_size() == flash.get_size()
		and sheet.get_size() == regions.get_size()
	)
	t.check(matching, "%s : planche, masque blanc et masque de clan de même taille" % id)
	if not matching:
		return
	for pose: StringName in [&"land", &"get_up"]:
		var info := SpriteArt.anim_info(id, pose)
		var frames := 1 if pose == &"land" else 2
		var budget := HeroArt.LAND_TIME if pose == &"land" else HeroArt.GET_UP_TIME
		var valid := SpriteArt.has_anim(id, pose)
		if valid:
			valid = (
				int(info["frames"]) == frames and not bool(info["loop"])
				and frames / float(info["fps"]) <= budget
			)
			for i: int in frames:
				var rect := Rect2i(i * 96, int(info["row"]) * 64, 96, 64)
				var bounds := sheet.get_region(rect).get_used_rect()
				valid = (
					valid and bounds.has_area() and bounds.end.y == 56
					and flash.get_region(rect).get_used_rect() == bounds
					and regions.get_region(rect).get_used_rect().has_area()
				)
		t.check(valid, "%s %s : images ancrées, masquées et cadencées" % [id, pose])


func _check_poses(t: Node, data: HeroData) -> void:
	var world: Node2D = t._make_world()
	var host: Hero = t._spawn_hero(world, data)
	host.position.y -= 32.0
	for tick: int in 60:
		await t._frames(1)
		if host.is_on_floor():
			break
	t.check(host.is_on_floor() and host.art.pick(host) == &"land"
		and host.state == Hero.State.NORMAL and host.art.pose_snapshot() > 0,
		"%s : contact au sol sans verrou" % data.hero_id)

	var guest_view: Hero = t._spawn_hero(world, data)
	guest_view.process_mode = Node.PROCESS_MODE_DISABLED
	guest_view.apply_net_state(host.net_state(), TestArena.hero_data_by_id)
	t.check(guest_view.art.pick(guest_view) == &"land", "%s : atterrissage répliqué" % data.hero_id)
	host.state = Hero.State.DEAD
	var old_snapshot := host.net_state()
	old_snapshot.erase("pose")
	guest_view.apply_net_state(old_snapshot, TestArena.hero_data_by_id)
	host.revive_in_place()
	var revived := host.net_state()
	guest_view.apply_net_state(revived, TestArena.hero_data_by_id)
	t.check(host.art.pick(host) == &"get_up" and guest_view.art.pick(guest_view) == &"get_up"
		and guest_view.health.hp == host.health.hp and host.state == Hero.State.NORMAL,
		"%s : relevé de l'hôte répliqué sans verrou" % data.hero_id)
	guest_view.apply_net_state(old_snapshot, TestArena.hero_data_by_id)
	revived.erase("pose")
	guest_view.apply_net_state(revived, TestArena.hero_data_by_id)
	t.check(guest_view.art.pick(guest_view) == &"get_up", "%s : ancien pair lu sans champ de pose" % data.hero_id)
	host.intent.jump_pressed = true
	await t._frames(2)
	t.check(not host.is_on_floor() and host.art.pick(host) == &"jump",
		"%s : saut possible dès la relève" % data.hero_id)
	await t._frames(16)
	t.check(guest_view.art.pick(guest_view) == &"idle", "%s : retour au repos après la pose" % data.hero_id)
	await t._cleanup(world)


func _check_icons(t: Node) -> void:
	for catalog: Dictionary in [RelicDefs.ALL, TechniqueDefs.ALL]:
		for id: StringName in catalog:
			var texture := LoadoutIcons.texture(id)
			t.check(texture != null and texture.get_size() == Vector2(16, 16)
				and not LoadoutIcons.badge(id).is_empty(), "%s : icône native" % id)
	t.check(LoadoutIcons.badge(&"") == "" and LoadoutIcons.badge(&"unknown_item") == "",
		"Identifiants vides ou inconnus : repli textuel")


func _check_old_save_and_pedestal(t: Node) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, MAGE)
	var arena := TestArena.new()
	arena.profile = PlayerProfile.new()
	arena.apply_hero_snapshot(hero, {"hero": "mage", "hp": 42, "relics": ["fer_leste"], "tech": "prison_givre"})
	t.check(hero.health.hp == 42 and hero.loadout.has(&"fer_leste") and hero.loadout.technique == &"prison_givre",
		"Ancien instantané : équipement et PV relus sans métadonnées graphiques")
	arena.actors = Node2D.new()
	arena.add_child(arena.actors)
	arena.net = NetSync.new()
	arena.add_child(arena.net)
	arena.loot_rng.seed = 19231
	var first := arena.roll_offer(hero)
	var icon := LoadoutIcons.texture(first.get("id", &""))
	arena.loot_rng.seed = 19231
	var second := arena.roll_offer(hero)
	t.check(first == second and icon != null and icon == LoadoutIcons.texture(second.get("id", &"")),
		"Même graine d'offre : même objet et même icône")
	arena.free()

	var hud := Hud.new()
	hud.hero = hero
	world.add_child(hud)
	var host_offer := RewardPedestal.new()
	host_offer.setup(1, &"technique", TechniqueDefs.AMBER)
	var guest_offer := RewardPedestal.new()
	var old_offer := host_offer.net_state()
	old_offer.erase("rf")
	guest_offer.apply_net_state(old_offer)
	guest_offer.position = hero.position
	world.add_child(guest_offer)
	hud._process(0.0)
	t.check(not guest_offer.active and guest_offer.offer_id == host_offer.offer_id
		and LoadoutIcons.texture(guest_offer.offer_id) == LoadoutIcons.texture(host_offer.offer_id)
		and hud._reward.visible and "onde_de_conduite.png" in hud._reward.text
		and "prison_givre.png" in hud._reward.text
		and "fer_leste.png" in hud._loadout.text and "prison_givre.png" in hud._loadout.text,
		"Offre répliquée, équipement et technique remplacée : mêmes icônes et aperçu passif")
	host_offer.free()
	await t._cleanup(world)
