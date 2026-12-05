extends RefCounted

const HERO_SCENE: PackedScene = preload("res://scenes/heroes/hero.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")


func run(t: Node) -> void:
	var was_large := GameSettings.large_text
	for large: bool in [false, true]:
		GameSettings.large_text = large
		_check_hud(t, large)
	GameSettings.large_text = was_large
	_check_faction_flash(t)
	_check_background(t)


func _add_hero(parent: Node, data: HeroData, slot: int) -> Hero:
	var h: Hero = HERO_SCENE.instantiate()
	h.data = data
	h.player_slot = slot
	h.use_device_input = false
	h.process_mode = Node.PROCESS_MODE_DISABLED
	parent.add_child(h)
	return h


func _check_hud(t: Node, large: bool) -> void:
	var world := Node2D.new()
	t.add_child(world)
	var local := _add_hero(world, SABREUR, 2)
	var host := _add_hero(world, MAGE, 1)
	var partner := _add_hero(world, MAGE, 1)
	host.health.hp = 42
	host.zone_cd.remaining = 2.5
	host.dodge_cd.remaining = 1.5
	partner.apply_net_state(host.net_state(), func(_id: StringName) -> HeroData: return MAGE)

	var hud := Hud.new()
	hud.hero = local
	hud.partner = partner
	world.add_child(hud)
	hud._process(0.0)
	t.check(hud._coop.visible and hud._partner_hp.visible and hud._partner_hp.value == 42
		and hud._partner_hp.max_value == host.health.max_hp, "HUD coop : jauge du partenaire répliquée")
	t.check("Zone : 2.5 s" in hud._coop.text and "Esquive : 1.5 s" in hud._coop.text,
		"HUD invité : délais Zone et Esquive du partenaire répliqués")
	var size := GameSettings.FONT_ENLARGED if large else GameSettings.FONT_NATIVE
	t.check(hud._status.get_theme_font_size("font_size") == size
		and hud._coop.get_theme_font_size("font_size") == size, "HUD statut et coop : police %d px" % size)
	t.check(hud._status.get_rect().end.y <= hud._hero_hp.position.y
		and hud._hero_hp.get_rect().end.y <= hud._coop.position.y
		and hud._coop.get_rect().end.y <= hud._partner_hp.position.y
		and hud._partner_hp.get_rect().end.y < 180.0, "HUD coop : bloc compact et lignes sans recouvrement (bas du bloc %.0f px)" % hud._partner_hp.get_rect().end.y)

	hud.encounter_name = "Repaire"
	hud.run_info = {"route": "A"}
	hud.banner = "Rencontre"
	local.mastery_active = true
	local.mastery.restore([6, 6, 2], false)
	hud._process(0.0)
	t.check(not hud._mastery_notice.visible, "HUD maîtrise : aucun avis au premier affichage")
	local.record_mastery(Hero.RunMastery.Track.ZONE)
	hud._process(0.0)
	t.check("Zone : prête [2/3]" in hud._status.text and "Esquive : prête [1/3]" in hud._status.text
		and "Attaque [1/3]" in hud._status.text, "HUD maîtrise Sabreur : les trois paliers figurent dans le statut")
	t.check(hud._mastery_notice.visible and hud._mastery_notice.text == "Zone maîtrisée · palier 2"
		and hud._mastery_notice.get_theme_font_size("font_size") == size
		and hud._status.get_rect().end.x < hud._mastery_notice.position.x
		and hud._run.get_rect().end.y <= hud._mastery_notice.position.y
		and hud._banner.visible and hud._mastery_notice.get_rect().end.y <= hud._banner.position.y
		and hud._partner_hp.get_rect().end.y <= hud._banner.position.y,
		"HUD coop : avis de maîtrise agrandi et bannière de rencontre sans recouvrement")
	hud.hero = host
	host.mastery_active = true
	host.mastery.restore([10, 0, 0], true)
	hud._process(0.0)
	t.check("Tir [1/3]" in hud._status.text and not hud._mastery_notice.visible,
		"HUD maîtrise Mage : piste Tir et avis réinitialisé au changement de héros")
	hud.hero = local
	local.mastery_active = false
	hud.partner = null
	hud._process(0.0)
	t.check(not hud._coop.visible and not hud._partner_hp.visible and hud._hero_hp.visible,
		"HUD solo : bloc partenaire masqué, jauge locale visible")

	var equipped: Array[StringName] = [&"echo_frappe", &"fer_leste", &"braise_captive", &"sang_froid", &"pas_de_vent"]
	for id: StringName in equipped:
		local.loadout.add(id)
	var pedestal := RewardPedestal.new()
	pedestal.setup(local.player_slot, &"relic", &"sceau_cooperation")
	pedestal.selecting = true
	pedestal.selection = 0
	pedestal.active = false
	world.add_child(pedestal)
	hud._process(0.0)
	var offer := "Relique : %s\n%s" % [pedestal.offer_name(), pedestal.offer_desc()]
	var old := "Relique à détruire : %s\n%s" % [
		RelicDefs.display_name(equipped[0]), RelicDefs.ALL[equipped[0]]["desc"]]
	t.check(hud._reward.visible and offer in hud._reward.text and old in hud._reward.text
		and "confirmer" in hud._reward.text, "HUD remplacement : offre et propriétés avant confirmation")
	t.check(hud._reward.get_rect().end.y <= 350.0, "HUD remplacement : confirmation dans le cadre")
	pedestal.selection = 1
	hud._process(0.0)
	t.check(RelicDefs.ALL[equipped[1]]["desc"] in hud._reward.text and old not in hud._reward.text
		and local.loadout.relics == equipped, "HUD remplacement : aperçu actualisé sans destruction")
	world.free()


func _check_faction_flash(t: Node) -> void:
	var was_mode := GameSettings.effects_mode
	var unit := FactionUnit.new()
	unit.phase = Enemy.Phase.STAGGER
	unit._flash = Enemy.FLASH_TIME
	GameSettings.effects_mode = 0
	var normal := unit._body_tint()
	GameSettings.effects_mode = 1
	var reduced := unit._body_tint()
	GameSettings.effects_mode = 2
	t.check(normal.r > reduced.r and reduced.r > 1.0 and unit._body_tint() == Color.WHITE,
		"Sprite de faction : flash atténué en réduit et neutralisé en désactivé")
	unit.free()
	GameSettings.effects_mode = was_mode


func _check_background(t: Node) -> void:
	var flat := ["gravure", "racines", "coulure", "suintement", "lichen", "releve_grave"]
	var checked := 0
	for sector: StringName in SectorDecor.SECTOR_PLACE:
		if not SiteDug.has_site(sector):
			continue
		for item: Dictionary in DecorDresser.plan(sector, SiteDug.def(sector)):
			if item["anchor"] != "fond":
				continue
			checked += 1
			var tint: Color = item["tint"]
			t.check(item["id"] in flat and tint.r < 0.66 and tint.a < 0.78,
				"Décor %s/%s : motif mural plat et discret" % [sector, item["id"]])
	t.check(checked > 0, "Décor : des placements de fond ont été vérifiés")
