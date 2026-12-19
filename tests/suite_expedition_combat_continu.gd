extends RefCounted
## Une visite indépendante par héros. Contrôles réels au Refuge, à la lisière et dans la cabane.
## Refuge, labyrinthe complet, lisière et cabane, sans replacer le héros.
const ARENA := preload("res://scenes/arena/test_arena.tscn")

func run(t: Node) -> void:
	for hero_id: StringName in [&"sabreur", &"mage", &"faucheuse"]:
		await _run_hero(t, hero_id)


func _run_hero(t: Node, hero_id: StringName) -> void:
	var a: TestArena = ARENA.instantiate()
	a.start_encounter = SectorDefs.START
	a.biome_mode = true
	a.refuge_bourg = true
	a.biome_rooms_enabled = true
	a.auto_respawn = false
	a.cloisons_route = TestArena.ROUTE_CLOISONS
	var save := "user://test_expedition_continu_%d.sav" % Time.get_ticks_usec()
	a.net_config = {"net_test": true, "hero": hero_id, "test_cloche_path": save}
	if hero_id == &"faucheuse":
		# La Faucheuse n'est sélectionnable que sur un profil qui l'a déjà débloquée.
		var quest := ReaperQuest.new()
		for biome: StringName in ReaperQuest.MINIBOSS_BY_BIOME:
			quest.record_miniboss(biome, ReaperQuest.MINIBOSS_BY_BIOME.get(biome, &""))
		quest.record_secret_boss()
		a.net_config["test_profile"] = {"reaper_quest": quest.to_dict()}
	a.expedition_cloche_essai = true
	a.get_node("Hero").use_device_input = false
	t.add_child(a)
	var h := a.local_hero()
	t.check(h.data.hero_id == hero_id, "Profil réel sélectionné : %s" % hero_id)
	if h.data.hero_id != hero_id:
		await t._cleanup(a)
		return
	var jump_from_well := false
	var held_jump := 0
	for _frame in 900:
		await t._frames(1)
		if a.encounter == PuitsCloisons.ID:
			break
		h.intent.move = 1.0 if h.global_position.x < RefugeBourg.WELL_X - 4.0 else 0.0
		if not jump_from_well and h.global_position.x >= RefugeBourg.WELL_X - 73.0 and h.is_on_floor():
			h.intent.jump_pressed = true
			jump_from_well = true
			held_jump = 17
		h.intent.jump_held = held_jump > 0
		held_jump = maxi(0, held_jump - 1)
	t.check(a.encounter == PuitsCloisons.ID and jump_from_well,
		"Depuis le point de départ du Refuge : marche et vrai saut dans le puits (%s)" % h.global_position)
	if a.encounter != PuitsCloisons.ID:
		await t._cleanup(a)
		return
	h = a.local_hero()
	h.intent.move = 0.0
	h.intent.jump_held = false
	for _frame in 160:
		await t._frames(1)
		if h.is_on_floor():
			break
	t.check(h.is_on_floor() and absf(h.global_position.y - PuitsCloisons.ENTRY_EAU.y) <= 2.0,
		"Chute physique jusqu'à l'eau au bas du puits (%s)" % h.global_position)
	# Rayons réels : le plafond a disparu, la galerie latérale n'est plus pénétrable.
	var preview := a.level.get_node_or_null("LisiereFissure") as Node2D
	t.check(is_instance_valid(preview) and bool(preview.get("puits_preview"))
		and preview.global_position == Vector2(2231,196)
		and preview.has_node("PlansForetNuit"), "Le même fond de Forêt est monté avant le transfert")
	var space := a.get_world_2d().direct_space_state
	var upward := PhysicsRayQueryParameters2D.create(Vector2(PuitsCloisons.ROPE_X, 180),
		Vector2(PuitsCloisons.ROPE_X, 1), Combat.WORLD_MASK)
	var lateral := PhysicsRayQueryParameters2D.create(Vector2(PuitsCloisons.ROPE_X, 154),
		Vector2(2330, 154), Combat.WORLD_MASK)
	t.check(space.intersect_ray(upward).is_empty(), "Cheminée ouverte à la verticale, sans collision de plafond")
	var rock: Dictionary = space.intersect_ray(lateral)
	t.check(not rock.is_empty() and (rock.get("position", Vector2.INF) as Vector2).x < 2270,
		"Roche collidable immédiatement à droite du haut de la corde")
	var grip_before := int(Sfx.played.get(&"expedition_rope_grip", 0))
	var land_before := int(Sfx.played.get(&"expedition_rope_land", 0))
	var traversed := await _traverse_well(t, h)
	t.check(traversed, "Puits : du bassin au fond puis à la corde par les galeries, sans déplacer le héros (%s)" % h.global_position)
	if not traversed:
		await t._cleanup(a)
		return
	h.intent.move = 0.0
	h.intent.aim = Vector2.UP
	var climbed := false
	var last_pixel := h.get_global_transform_with_canvas().origin
	for i: int in 220:
		await t._frames(1)
		climbed = climbed or (a.encounter == PuitsCloisons.ID and h.on_rope and h.global_position.y < 240.0)
		if a.encounter == BiomeLayout.FORET_ENTRY:
			break
		last_pixel = h.get_global_transform_with_canvas().origin
	t.check(climbed and a.encounter == BiomeLayout.FORET_ENTRY and h.on_rope
		and h.global_position.distance_to(Vector2(116, 318)) < 6.0 and h.velocity.y < 0.0,
		"Maintenir Haut transfère du Puits à la Forêt sans lâcher la corde (%s)" % h.global_position)
	var splice_delta := last_pixel.distance_to(h.get_global_transform_with_canvas().origin)
	t.check(splice_delta <= 4.0, "Raccord caméra : au plus 4 px entre les deux cartes (%.2f)" % splice_delta)
	var released := false
	var floor_right := false
	for i: int in 90:
		await t._frames(1)
		released = released or h._rope_exit_time > 0.0
		if released and h.is_on_floor() and h.global_position.x > 126.0:
			floor_right = true
			break
	h.intent.aim = Vector2.ZERO
	t.check(floor_right and not h.on_rope, "Haut donne l’impulsion native et un vrai atterrissage à droite (%s)" % h.global_position)
	h.intent.move = 0.0
	t.check(a.encounter == BiomeLayout.FORET_ENTRY and is_instance_valid(a._cabane),
		"La réception à droite de la corde déclenche l’arrivée en Forêt, sans entrée horizontale")
	if a.encounter != BiomeLayout.FORET_ENTRY or not is_instance_valid(a._cabane):
		await t._cleanup(a)
		return
	h = a.local_hero()
	h.intent.aim = Vector2.ZERO
	for i: int in 15:
		if int(Sfx.played.get(&"expedition_rope_land", 0)) > land_before:
			break
		await t._frames(1)
	t.check(int(Sfx.played.get(&"expedition_rope_grip", 0)) == grip_before + 1
		and int(Sfx.played.get(&"expedition_rope_land", 0)) == land_before + 1,
		"Un seul son à la prise et au pied posé, aucun doublon au transfert")
	var c := a._cabane
	var p := c.foe as CabanePredateur
	var landed_ripostes: Array[StringName] = []
	p.health.damaged.connect(func(info: DamageInfo, _hp: int) -> void:
		if info.source_slot == h.player_slot:
			landed_ripostes.append(info.ability_id)
	)
	var dodged := false
	var jumped := false
	var jump_hold := 0
	var last_phase := -1
	for frame: int in 2600:
		await t._frames(1)
		if c.phase == ExpeditionCloche.Phase.CLOCHE or h.is_dead():
			break
		h.intent.move = 0.0
		h.intent.attack_held = false
		h.intent.jump_held = jump_hold > 0
		jump_hold = maxi(0, jump_hold - 1)
		var dx := p.global_position.x - h.global_position.x
		if not c.interior:
			var door := c.to_global(Vector2(ExpeditionCloche.DOOR_WEST_X, ExpeditionCloche.FLOOR_Y)).x
			var to_door := door - h.global_position.x
			h.intent.move = signf(to_door) if absf(to_door) > 8.0 else 0.0
			h.intent.interact_held = absf(to_door) <= 16.0 and frame % 10 == 0
			h.intent.attack_pressed = frame % 14 == 0 and absf(to_door) > 22.0
			continue
		h.intent.interact_held = false
		if p.phase != last_phase:
			jumped = false
			dodged = false
			last_phase = p.phase
		if p.phase == Enemy.Phase.WINDUP:
			if p.current == p.bond and not jumped and p.phase_time < 0.15:
				h.intent.jump_pressed = true
				h.intent.jump_held = true
				jump_hold = 22
				jumped = true
			elif p.current == p.balayage and not dodged and p.phase_time < 0.14:
				h.intent.move = -signf(dx)
				h.intent.dodge_pressed = true
				dodged = true
			continue
		if p.phase == Enemy.Phase.ACTIVE:
			continue
		if absf(dx) > 24:
			h.intent.move = signf(dx)
		if p.phase == Enemy.Phase.RECOVERY and h.is_on_floor() and absf(dx) <= 35:
			h.intent.move = signf(dx) if absf(dx) > 11 else 0.0
			h.facing = -1 if dx < 0.0 else 1
			h.intent.aim = Vector2(float(h.facing), 0.0)
			h.intent.shoot = HeroIntent.encode_aim(h.intent.aim)
			h.intent.attack_pressed = frame % 9 == 0 and not is_zero_approx(dx)
			h.intent.attack_held = h.intent.attack_pressed
	t.check(c.phase == ExpeditionCloche.Phase.CLOCHE and not h.is_dead() and not landed_ripostes.is_empty(),
		"Victoire naturelle %s (PV héros %d, Charognard %d, %d vrais contacts)" % [hero_id, h.health.hp, p.health.hp, landed_ripostes.size()])
	if c.phase != ExpeditionCloche.Phase.CLOCHE or h.is_dead():
		await t._cleanup(a)
		return
	for _frame: int in 230:
		await t._frames(1)
		var delta := c.to_global(Vector2(ExpeditionCloche.BELL_X, ExpeditionCloche.FLOOR_Y)).x - h.global_position.x
		h.intent.move = signf(delta) if absf(delta) > 12.0 else 0.0
		h.intent.interact_held = false
		if c.bell_halo_visible():
			break
	t.check(c.bell_halo_visible() and c.rang == 0, "À pied jusqu'à la cloche ; le halo ne sonne pas à notre place")
	h.intent.interact_held = true
	await t._frames(3)
	h.intent.interact_held = false
	t.check(c.rang == 1 and not c.bell_halo_visible(), "Une vraie entrée déclenche l'aube et éteint le halo")
	for _frame: int in 250:
		await t._frames(1)
		if a.encounter == SectorDefs.START:
			break
		h.intent.move = -1.0
	t.check(a.encounter == SectorDefs.START and a._cloche_jour and not ExpeditionCloche.read_day(save).is_empty(),
		"Marche vers la gauche, racines franchies, retour de jour et sonnerie sauvegardée")
	await t._cleanup(a)
	for path: String in [save, save + ".bak"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _traverse_well(t: Node, h: Hero) -> bool:
	if not await _walk(t, h, 337, 528, 95) or not await _walk(t, h, 295, -1, 150, true):
		return false
	for _i: int in 200:
		h.intent.move = 0.0 if h.global_position.y < 547.0 or h.global_position.x < 239.0 else -1.0
		h.intent.jump_held = false
		await t._frames(1)
		if h.is_on_floor() and h.global_position.y >= 1028:
			break
	if h.global_position.y < 1028:
		return false
	# Rester en galerie basse pour rencontrer le rat puis remonter par les marches.
	return await _walk(t, h, 1491, 866, 850) \
		and await _walk(t, h, 1560, 821, 160, true) \
		and await _walk(t, h, 1980, 686, 500) \
		and await _walk(t, h, 2047, 645, 175, true) \
		and await _walk(t, h, 2231, 585, 500)


func _walk(t: Node, h: Hero, x: float, y: float, budget: int, first_jump: bool = false) -> bool:
	var held_jump := 0
	for i: int in budget:
		if h.is_dead():
			return false
		var dx := x - h.global_position.x
		if absf(dx) < 3.0 and (y < 0.0 or (absf(h.global_position.y - y) < 3.0 and h.is_on_floor())):
			h.intent.move = 0.0
			return true
		h.intent.move = signf(dx) if absf(dx) >= 1.5 else 0.0
		h.intent.jump_held = held_jump > 0
		held_jump = maxi(0, held_jump - 1)
		if h.is_on_floor() and ((i == 0 and first_jump) or (absf(dx) >= 3.0 and absf(h.velocity.x) < 4.0 and i > 5)):
			h.intent.jump_pressed = true
			h.intent.jump_held = true
			held_jump = 18
		h.intent.attack_pressed = absf(dx) > 40.0 and x == 1491 and i % 14 == 0 \
			and h.global_position.x > 1120.0 and h.global_position.x < 1290.0
		await t._frames(1)
	return false

