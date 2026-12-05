extends RefCounted

const ARENA := preload("res://scenes/arena/test_arena.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const FAUCHEUSE: HeroData = preload("res://data/heroes/faucheuse.tres")
const BOSS_KEY: StringName = &"clef_du_geolier"
const FIGHT_LIMIT: float = 145.0


func run(t: Node) -> void:
	var sounds := Sfx.played.duplicate()
	var corpses := Servant.corpses.duplicate()
	_check_poses(t)
	await _check_access(t)
	_check_leave_team(t)
	await _check_edges(t, &"geolier_verrou", Rect2(200, 284, 60, 36), 0.85, 10, 1.35)
	await _check_edges(t, &"geolier_grille", Rect2(206, 0, 48, 320), 1.05, 12, 1.35)
	await _check_edges(t, &"geolier_grille_retardee", Rect2(212, 0, 36, 320), 1.65, 8, 1.65)
	await _check_chains(t)
	await _check_opening(t)
	await _check_partner_escape(t)
	await _check_delayed_escape(t, MAGE)
	await _check_delayed_escape(t, FAUCHEUSE)
	await _check_escape(t, false, false)
	await _check_escape(t, false, true)
	await _check_escape(t, true, false)
	await _check_escape(t, true, true)
	await _check_edges(t, &"geolier_traine", Rect2(200, 284, 120, 36), 1.10, 14, 1.85)
	await _check_transition(t)
	await _check_double_impact(t)
	await _check_escape(t, false, true, true)
	await _check_room_limits(t)
	await _check_starter_victory(t, SABREUR)
	await _check_starter_victory(t, MAGE)
	await _check_starter_victory(t, FAUCHEUSE)
	Sfx.played = sounds
	Servant.corpses.assign(corpses)


func _check_poses(t: Node) -> void:
	var boss := Geolier.new()
	var id: StringName = boss.art_id()
	var poses: Dictionary = {
		&"idle": 4, &"walk": 4,
		&"verrou_windup": 3, &"verrou_active": 1, &"verrou_recovery": 1,
		&"grille_windup": 3, &"grille_active": 1, &"grille_recovery": 1,
		&"grille_retardee_windup": 3, &"grille_retardee_active": 1, &"grille_retardee_recovery": 1,
		&"double_grille_windup": 3, &"double_grille_active": 1, &"double_grille_recovery": 1,
		&"traine_windup": 2, &"traine_active": 1, &"traine_recovery": 1,
		&"phase_change": 2, &"dead": 1, &"rise": 1, &"retreat": 2,
	}
	boss.free()
	if not SpriteArt.has_sheet(id):
		t.check(false, "Geôlier : planche importée")
		return
	var sheet: Dictionary = SpriteCatalog.SHEETS[id]
	var texture := load(sheet["tex"]) as Texture2D
	var mask_texture := load(sheet["mask"]) as Texture2D
	var image: Image = texture.get_image()
	var mask: Image = mask_texture.get_image() if mask_texture != null else null
	var size := Vector2i(4 * 64, 64 * poses.size())
	t.check(image.get_size() == size and mask != null and mask.get_size() == size
		and sheet["frame"] == Vector2i(64, 64) and sheet["pivot"] == Vector2i(32, 64),
		"Geôlier : dimensions des planches, cases et pivot")
	if image.get_size() != size or mask == null or mask.get_size() != size:
		return
	var row: int = 0
	for pose: StringName in poses:
		var info: Dictionary = SpriteArt.anim_info(id, pose)
		var frames: int = poses[pose]
		t.check(SpriteArt.has_anim(id, pose) and info["frames"] == frames,
			"Geôlier : nombre d’images de %s" % pose)
		for frame: int in frames:
			var expected := Rect2i(frame * 64, row * 64, 64, 64)
			var src := Rect2i(SpriteArt.frame_source(id, pose, float(frame) / float(info["fps"])))
			t.check(src == expected and not image.get_region(expected).is_invisible()
				and not mask.get_region(expected).is_invisible(),
				"Geôlier : image %d de %s présente en 64 × 64" % [frame, pose])
		row += 1


func _check_leave_team(t: Node) -> void:
	var boss := Geolier.new()
	t.add_child(boss)
	boss.setup_team(2)
	var coop_hp: int = boss.health.max_hp
	boss.health.hp = coop_hp / 2
	boss.leave_team()
	t.check(coop_hp == int(round(Geolier.SOLO_HP * TierBoss.COOP_HP_MULT)) and not boss.coop and boss.health.max_hp == Geolier.SOLO_HP
		and boss.health.hp == Geolier.SOLO_HP / 2, "Geôlier : départ de l'invité, réglages solo et même part de vie (%d / %d)" % [boss.health.hp, boss.health.max_hp])
	boss.faction = WorldState.PUITS
	boss.show_banner = true
	var state: Dictionary = boss.net_state()
	state.erase("gz")
	state.erase("pu")
	var copy := Geolier.new()
	t.add_child(copy)
	copy.apply_net_state(state)
	t.check(copy.show_banner and copy.faction == WorldState.PUITS,
		"Geôlier : l’étendard des Puits est répliqué")
	state.erase("gb")
	copy.apply_net_state(state)
	t.check(copy.telegraph_rects().is_empty() and not copy.show_banner and copy.net_type() == &"geolier",
		"Geôlier : un ancien message sans zones ni étendard reste lisible")
	boss.free()
	copy.free()


func _check_access(t: Node) -> void:
	var arena: TestArena = ARENA.instantiate()
	arena.net_config = {"net_test": true}
	t.add_child(arena)
	var version: int = arena.sector_version
	arena.load_sector(SectorDefs.GEOLIER_TEST)
	t.check(arena.encounter == &"training" and arena.sector_version == version,
		"Geôlier : accès refusé sans mode développeur")
	arena.dev_mode = true
	arena.net_config["mode"] = "host"
	arena.load_sector(SectorDefs.GEOLIER_TEST)
	# Lot 5 : l'hôte en mode développeur ouvre la salle (essai à deux).
	t.check(arena.encounter == SectorDefs.GEOLIER_TEST and arena.tier_boss is Geolier,
		"Geôlier : accès accordé à l'hôte en mode développeur (essai à deux)")
	await t._cleanup(arena)


func _check_edges(t: Node, attack_id: StringName, expected: Rect2, windup: float, damage: int,
		recovery: float) -> void:
	var world: Node2D = t._make_world()
	var boss := Geolier.new()
	boss.position = Vector2(200, 320)
	world.add_child(boss)
	boss._gap = 100.0
	var anchor: Hero = _probe(t, world, Vector2(230, 320))
	var inside: Array[Hero] = [anchor]
	var outside: Array[Hero] = []
	# Le corps du Sabreur mesure 12 × 28. Chaque sonde chevauche ou manque le bord de 2 px.
	inside.append(_probe(t, world, Vector2(expected.position.x - 4.0, 320)))
	outside.append(_probe(t, world, Vector2(expected.position.x - 8.0, 320)))
	inside.append(_probe(t, world, Vector2(expected.end.x + 4.0, 320)))
	outside.append(_probe(t, world, Vector2(expected.end.x + 8.0, 320)))
	inside.append(_probe(t, world, Vector2(230, expected.position.y + 2.0)))
	outside.append(_probe(t, world, Vector2(230, expected.position.y - 2.0)))
	inside.append(_probe(t, world, Vector2(230, expected.end.y + 26.0)))
	outside.append(_probe(t, world, Vector2(230, expected.end.y + 30.0)))
	await t._frames(3)
	# Le même lancer travaille dans une seule arène, avec plusieurs corps indépendants.
	boss.target = anchor
	boss.facing = 1
	var spec: AttackSpec = boss.attack_by_id(attack_id)
	boss.start_attack(spec)
	t.check(is_equal_approx(boss.phase_time, windup) and _matches_threat(boss, expected, true),
		"Geôlier %s : durée et dimensions de l’annonce" % spec.id)
	var stable: bool = true
	var active_frames: int = 0
	var warning_frames: int = 0
	for frame: int in ceili((windup + spec.active) * Engine.physics_ticks_per_second) + 5:
		await t._frames(1)
		if boss.phase == Enemy.Phase.RECOVERY:
			break
		if boss.phase == Enemy.Phase.WINDUP:
			warning_frames += 1
			stable = stable and _matches_threat(boss, expected, true)
			for warned: Hero in inside:
				stable = stable and warned.hits_taken == 0
		elif boss.phase == Enemy.Phase.ACTIVE:
			active_frames += 1
			stable = stable and _matches_threat(boss, expected, false)
			# Retirer les i-frames pour éprouver le registre du coup sur les images suivantes.
			for exposed: Hero in inside:
				exposed.health.invulnerable_time = 0.0
	t.check(stable and warning_frames > 1 and active_frames > 1
		and boss.phase == Enemy.Phase.RECOVERY and boss.get_threats().is_empty()
		and is_equal_approx(boss.phase_time, recovery),
		"Geôlier %s : annonce stable et inoffensive, impact puis récupération" % spec.id)
	for struck: Hero in inside:
		t.check(struck.hits_taken == 1 and struck.health.max_hp - struck.health.hp == damage,
			"Geôlier %s : une touche pour le corps dans la zone à %s" % [spec.id, struck.position])
	for safe: Hero in outside:
		t.check(safe.hits_taken == 0 and safe.health.hp == safe.health.max_hp,
			"Geôlier %s : corps hors contour à %s épargné" % [spec.id, safe.position])
	await t._cleanup(world)


func _probe(t: Node, world: Node2D, feet: Vector2) -> Hero:
	var hero: Hero = t._spawn_hero(world, SABREUR, feet.x)
	hero.position = feet
	hero.set_physics_process(false)
	return hero


func _matches_threat(boss: Geolier, expected: Rect2, windup: bool) -> bool:
	var threats: Array[Dictionary] = boss.get_threats()
	if threats.size() != 1:
		return false
	var rect: Variant = threats[0].get("rect", Rect2())
	var time: Variant = threats[0].get("time_to_hit", -1.0)
	return rect is Rect2 and expected.is_equal_approx(rect) and time is float \
		and (time > 0.0 if windup else is_zero_approx(time))


func _check_escape(t: Node, grid: bool, jump: bool, drag: bool = false) -> void:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.GEOLIER_TEST
	arena.net_config = {"mode": "solo", "dev": true, "net_test": true}
	var hero: Hero = arena.get_node("Hero") as Hero
	hero.use_device_input = false
	t.add_child(arena)
	var boss := arena.tier_boss as Geolier
	var room := SiteDug.def(SectorDefs.LAIR)
	var def: Dictionary = arena.sector_def()
	t.check(arena.encounter == SectorDefs.GEOLIER_TEST and boss != null and boss.health.hp == Geolier.SOLO_HP
		and not SectorDefs.is_run_sector(arena.encounter) and arena.gates.is_empty(),
		"Geôlier : le secteur développeur instancie le prototype hors expédition")
	if boss == null:
		await t._cleanup(arena)
		return
	var solid: Variant = def.get("solid", [])
	var obstacles: Variant = def.get("fragile", [])
	t.check(solid is Array and solid == room["solid"] and obstacles is Array and obstacles == room["fragile"]
		and hero.position.is_equal_approx(Vector2(60, 264)) and boss.position.is_equal_approx(Vector2(470, 320)),
		"Geôlier : voûte, gradins, obstacles et placements repris de l’antre")
	if not grid:
		hero.position = Vector2(440, 320)
	await t._frames(5)
	var origin: Vector2 = hero.position
	var spec: AttackSpec = boss.falling_grid if grid else boss.lock_strike
	if drag:
		boss.boss_phase = 2
		spec = boss.counterweight_drag
	boss.target = hero
	boss.facing = -1
	boss.start_attack(spec)
	var zone: Rect2 = boss.telegraph_rects()[0]
	t.check(hero.is_on_floor() and zone.intersects(hero._body_rect()),
		"Geôlier %s : le Sabreur démarre pris dans la zone" % spec.id)
	if not jump:
		hero.intent.move = 1.0
	var escaped_during_impact: bool = true
	var saw_impact: bool = false
	var stable: bool = true
	var jumped: bool = false
	var jump_at: float = 0.45 if grid else 0.30
	for frame: int in 85:
		await t._frames(1)
		if boss.phase == Enemy.Phase.RECOVERY:
			break
		if jump and not jumped and boss.phase == Enemy.Phase.WINDUP and boss.phase_time <= jump_at:
			jumped = true
			hero.intent.jump_pressed = true
			hero.intent.jump_held = true
			if grid:
				hero.intent.move = 1.0
		if not zone.intersects(hero._body_rect()):
			hero.intent.move = 0.0
		if boss.phase == Enemy.Phase.ACTIVE:
			saw_impact = true
			escaped_during_impact = escaped_during_impact and not zone.intersects(hero._body_rect())
		if boss.phase == Enemy.Phase.WINDUP or boss.phase == Enemy.Phase.ACTIVE:
			stable = stable and _matches_threat(boss, zone, boss.phase == Enemy.Phase.WINDUP)
	t.check(saw_impact and escaped_during_impact and stable and hero.hits_taken == 0
		and boss.phase == Enemy.Phase.RECOVERY and hero.health.hp == hero.health.max_hp,
		"Geôlier %s : sortie sûre %s avec zone fixe" % [spec.id, "en sautant" if jump else "à pied"])
	if jump:
		var travel: float = absf(hero.position.x - origin.x)
		t.check(jumped and not hero.is_on_floor() and (travel > 30.0 if grid else is_zero_approx(travel)),
			"Geôlier %s : déplacement en sautant hors de la zone" % spec.id)
	else:
		t.check(absf(hero.position.x - origin.x) > 25.0 and hero.is_on_floor(),
			"Geôlier %s : la marche dégage tout le corps" % spec.id)
	t.check(arena.get_tree().get_nodes_in_group(&"breakables").size() == 3,
		"Geôlier %s : les deux piliers et la caisse restent en place" % spec.id)
	await t._cleanup(arena)


func _check_transition(t: Node) -> void:
	var world: Node2D = t._make_world()
	var boss := Geolier.new()
	boss.position = Vector2(200, 320)
	world.add_child(boss)
	boss.set_physics_process(false)
	var hero: Hero = _probe(t, world, Vector2(340, 320))
	boss.target = hero
	boss.facing = 1
	var transitions: Array[int] = []
	boss.phase_changed.connect(func(value: int) -> void: transitions.append(value))
	await t._frames(3)
	var before: AttackSpec = boss.choose_attack()
	t.check(before == boss.falling_grid, "Geôlier : à distance, la phase 1 choisit une grille simple")
	boss.health.hp = Geolier.SOLO_HP / 2 + 1
	boss.step(0.01)
	t.check(boss.boss_phase == 1 and transitions.is_empty(), "Geôlier : aucun changement au-dessus de 50 %")
	boss.start_attack(boss.falling_grid)
	var mark := Rect2(316, 0, 48, 320)
	var crossed: bool = boss.receive_hit(DamageInfo.make(1, &"test_seuil"), null)
	t.check(crossed and boss.health.hp == Geolier.SOLO_HP / 2 and boss.boss_phase == 1
		and transitions.is_empty() and _matches_threat(boss, mark, true),
		"Geôlier : à 50 % pendant l’annonce, la grille engagée reste intacte")
	boss.step(1.05)
	t.check(boss.phase == Enemy.Phase.ACTIVE and boss.boss_phase == 1
		and _matches_threat(boss, mark, false) and hero.hits_taken == 1,
		"Geôlier : la grille de phase 1 frappe avant la libération")
	boss.step(0.10)
	t.check(boss.phase == Enemy.Phase.RECOVERY and boss.boss_phase == 1
		and is_equal_approx(boss.phase_time, 1.35),
		"Geôlier : la récupération normale précède la libération")
	boss.step(1.34)
	t.check(boss.phase == Enemy.Phase.RECOVERY and transitions.is_empty(),
		"Geôlier : le changement attend la fin de la récupération")
	boss.step(0.02)
	t.check(boss.phase == Enemy.Phase.IDLE and boss.boss_phase == 2 and transitions == [2]
		and boss.boss_title().contains("Contrepoids libéré") and boss.get_threats().is_empty()
		and hero.hits_taken == 1 and is_equal_approx(boss._gap, 0.50)
		and boss.art_anim() == &"phase_change",
		"Geôlier : une libération inoffensive puis une pause de 0,50 s")
	boss.step(0.49)
	t.check(boss.phase == Enemy.Phase.IDLE and boss.get_threats().is_empty(),
		"Geôlier : aucune nouvelle annonce avant la fin de la pause")
	boss.step(0.02)
	t.check(boss.phase == Enemy.Phase.WINDUP and boss.current == boss.double_grid
		and transitions == [2], "Geôlier : la grille suivante est double et le seuil reste acquis")
	await t._cleanup(world)


func _check_chains(t: Node) -> void:
	var world: Node2D = t._make_world()
	var boss := Geolier.new()
	boss.position = Vector2(200, 320)
	world.add_child(boss)
	boss.set_physics_process(false)
	var hero: Hero = _probe(t, world, Vector2(230, 320))
	boss.target = hero
	boss.facing = 1
	var replica := Geolier.new()
	world.add_child(replica)
	replica.set_physics_process(false)
	await t._frames(3)

	# Les requêtes d’impact lisent le corps dans le serveur physique.
	boss.start_attack(boss.lock_strike)
	hero.position.x = 275.0
	await t._frames(2)
	_finish_impact(boss)
	t.check(boss.phase == Enemy.Phase.RECOVERY and boss.get_threats().is_empty()
		and boss.boss_title().contains("Ouverture") and hero.hits_taken == 0
		and is_equal_approx(boss.phase_time, 1.35),
		"Geôlier : sortir du verrou laisse une fenêtre de riposte sans danger")
	boss.step(boss.lock_strike.recovery + 0.01)
	boss.step(0.49)
	t.check(boss.phase == Enemy.Phase.IDLE and boss.telegraph_rects().is_empty(),
		"Geôlier : aucune superposition et une pause après l'ouverture")
	boss.step(0.02)
	replica.apply_net_state(boss.net_state())
	var mark := Rect2(257, 0, 36, 320)
	t.check(boss.current == boss.delayed_grid and _matches_threat(boss, mark, true)
		and replica.current == replica.delayed_grid and _matches_threat(replica, mark, true)
		and replica.boss_title().contains("Grille retardée") and hero.hits_taken == 0,
		"Geôlier : verrou puis grille retardée sur la nouvelle position, répliquée à l'identique")

	boss.boss_phase = 2
	hero.position.x = 230.0
	boss.start_attack(boss.double_grid)
	replica.apply_net_state(boss.net_state())
	t.check(boss.telegraph_rects().size() == 2 and replica.telegraph_rects() == boss.telegraph_rects(),
		"Geôlier : l'invité reçoit les deux marques de la double chute")
	hero.position.x = 270.0
	await t._frames(2)
	_finish_impact(boss)
	boss.step(boss.double_grid.recovery + 0.01)
	boss.step(0.51)
	t.check(boss.current == boss.counterweight_drag
		and _matches_threat(boss, Rect2(200, 284, 120, 36), true) and hero.hits_taken == 0,
		"Geôlier : double chute puis annonce indépendante de la traîne")
	hero.position.x = 350.0
	await t._frames(2)
	_finish_impact(boss)
	t.check(boss.phase == Enemy.Phase.RECOVERY and is_equal_approx(boss.phase_time, 1.85)
		and boss.get_threats().is_empty() and hero.hits_taken == 0,
		"Geôlier : la traîne laisse une longue ouverture après le second dégagement")

	boss.start_attack(boss.double_grid)
	hero.position.x = 390.0
	await t._frames(2)
	_finish_impact(boss)
	boss.step(boss.double_grid.recovery + 0.01)
	boss.step(0.51)
	t.check(boss.current == boss.delayed_grid and _matches_threat(boss, Rect2(330, 0, 36, 320), true)
		and hero.hits_taken == 0 and is_equal_approx(boss.next_gap(), 0.50)
		and is_equal_approx(boss.phase_time, 1.65),
		"Geôlier : hors de portée, la grille étroite remplace la traîne et coupe l’approche")
	await t._cleanup(world)


func _finish_impact(boss: Geolier) -> void:
	boss.step(boss.current.windup + 0.01)
	boss.step(boss.current.active + 0.01)


func _check_opening(t: Node) -> void:
	var world: Node2D = t._make_world()
	var boss := Geolier.new()
	boss.position = Vector2(200, 320)
	world.add_child(boss)
	boss.set_physics_process(false)
	var hero: Hero = _probe(t, world, Vector2(340, 320))
	boss.target = hero
	await t._frames(3)
	var hit := DamageInfo.from_player(hero.player_slot, 20, &"test_ouverture")
	var hp: int = boss.health.hp
	boss.start_attack(boss.delayed_grid)
	boss.receive_hit(hit, hero)
	t.check(boss.health.hp == hp - 8 and hit.amount == 20
		and is_equal_approx(boss.next_gap(), 0.85),
		"Geôlier : la garde atténue les dégâts du joueur sans modifier le coup partagé")
	hero.position.x = 380.0
	await t._frames(2)
	_finish_impact(boss)
	boss.receive_hit(hit, hero)
	t.check(boss.health.hp == hp - 28 and boss.boss_title().contains("Ouverture")
		and boss.get_threats().is_empty() and hero.hits_taken == 0,
		"Geôlier : l'ouverture permet au même coup d'infliger tous ses dégâts")
	await t._cleanup(world)


func _check_partner_escape(t: Node) -> void:
	var world: Node2D = t._make_world()
	var boss := Geolier.new()
	boss.position = Vector2(200, 320)
	world.add_child(boss)
	boss.set_physics_process(false)
	var host: Hero = _probe(t, world, Vector2(280, 320))
	var guest: Hero = _probe(t, world, Vector2(360, 320))
	guest.player_slot = 2
	boss.target = host
	for x: float in [343.0, 368.0]:
		var block := Breakable.new()
		block.setup(Rect2(x, 272, 9, 48), 3)
		world.add_child(block)
	await t._frames(3)
	boss.start_attack(boss.double_grid)
	t.check(_matches_threat(boss, Rect2(256, 0, 48, 320), true)
		and guest.test_move(guest.global_transform, Vector2(-32, 0))
		and guest.test_move(guest.global_transform, Vector2(32, 0)),
		"Geôlier : la seconde marque est retirée quand l'invité pris dedans ne peut pas sortir")
	await t._cleanup(world)


func _check_delayed_escape(t: Node, data: HeroData) -> void:
	var world: Node2D = t._make_world()
	var boss := Geolier.new()
	boss.position = Vector2(200, 320)
	world.add_child(boss)
	boss.set_physics_process(false)
	var x: float = 275.0 if data == MAGE else 240.0
	var hero: Hero = t._spawn_hero(world, data, x)
	await t._frames(3)
	boss.target = hero
	boss.start_attack(boss.delayed_grid)
	var mark: Rect2 = boss.telegraph_rects()[0]
	var direction: float = 1.0 if data == MAGE else -1.0
	var delta: float = 1.0 / float(Engine.physics_ticks_per_second)
	for frame: int in ceili(1.9 / delta):
		# Laisser une seconde passer, puis sortir à la portée utile de chaque héros.
		if boss.phase_time < 0.65 and boss.phase == Enemy.Phase.WINDUP:
			hero.intent.move = direction if absf(hero.position.x - x) < 30.0 else 0.0
		await t._frames(1)
		boss.step(delta)
		if boss.phase == Enemy.Phase.RECOVERY:
			break
	t.check(boss.phase == Enemy.Phase.RECOVERY and hero.hits_taken == 0
		and not mark.intersects(hero._body_rect()) and hero.is_on_floor(),
		"Geôlier / %s : sortie à pied de la grille retardée sans technique" % data.display_name)
	await t._cleanup(world)


func _check_double_impact(t: Node) -> void:
	var world: Node2D = t._make_world()
	var boss := Geolier.new()
	boss.position = Vector2(200, 320)
	world.add_child(boss)
	boss.set_physics_process(false)
	boss.boss_phase = 2
	var first: Hero = _probe(t, world, Vector2(300, 264))
	var second: Hero = _probe(t, world, Vector2(380, 216))
	var gap: Hero = _probe(t, world, Vector2(340, 320))
	var outside: Hero = _probe(t, world, Vector2(412, 320))
	await t._frames(3)
	boss.target = first
	boss.start_attack(boss.double_grid)
	var expected: Array[Rect2] = [Rect2(276, 0, 48, 320), Rect2(356, 0, 48, 320)]
	t.check(boss.telegraph_rects() == expected and is_equal_approx(boss.phase_time, 1.20)
		and boss.get_threats().size() == 2,
		"Geôlier : deux colonnes de 48 px annoncées ensemble pendant 1,20 s")
	first.position.x = 308.0
	await t._frames(1)
	boss.step(1.19)
	t.check(boss.telegraph_rects() == expected and first.hits_taken == 0 and second.hits_taken == 0,
		"Geôlier : la cible déplacée ne déplace aucune marque et l’annonce ne blesse pas")
	boss.step(0.02)
	t.check(boss.phase == Enemy.Phase.ACTIVE and boss.telegraph_rects() == expected
		and first.health.max_hp - first.health.hp == 12 and second.health.max_hp - second.health.hp == 12,
		"Geôlier : les deux grilles frappent ensemble, jusque sur les gradins")
	# Traverser vers l'autre colonne pendant le même impact, sans protection d'i-frames.
	first.position.x = 380.0
	first.health.invulnerable_time = 0.0
	second.health.invulnerable_time = 0.0
	await t._frames(1)
	boss.step(0.05)
	boss.step(0.06)
	t.check(first.hits_taken == 1 and second.hits_taken == 1
		and gap.hits_taken == 0 and outside.hits_taken == 0
		and boss.phase == Enemy.Phase.RECOVERY and is_equal_approx(boss.phase_time, 1.25),
		"Geôlier : touche unique sur les deux colonnes, intervalle et extérieur sûrs, repos de 1,25 s")
	await t._cleanup(world)


func _check_room_limits(t: Node) -> void:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.GEOLIER_TEST
	arena.net_config = {"mode": "solo", "dev": true, "net_test": true}
	var hero: Hero = arena.get_node("Hero") as Hero
	hero.use_device_input = false
	t.add_child(arena)
	var boss := arena.tier_boss as Geolier
	t.check(boss != null, "Geôlier : la salle de test fournit le boss pour les limites")
	if boss == null:
		await t._cleanup(arena)
		return
	boss.boss_phase = 2
	boss.set_physics_process(false)
	var obstacles: Array[Node] = _get_obstacles(arena)
	# Chaque position a une seule issue testée : vers l'intérieur aux murs,
	# à gauche du pilier ou de la caisse aux trois postes au sol.
	await _check_grid_exit(t, boss, hero, Vector2(12, 216), 1.0, 1)
	await _check_grid_exit(t, boss, hero, Vector2(628, 216), -1.0, 1)
	await _check_grid_exit(t, boss, hero, Vector2(205, 320), -1.0, 2)
	await _check_grid_exit(t, boss, hero, Vector2(303, 320), -1.0, 2)
	await _check_grid_exit(t, boss, hero, Vector2(403, 320), -1.0, 2)
	var intact: bool = obstacles.size() == 3 and _get_obstacles(arena) == obstacles
	for node: Node in obstacles:
		var block := node as Breakable
		intact = intact and is_instance_valid(block) and not block.is_queued_for_deletion() \
			and block.collision_layer == Combat.WORLD_MASK
	t.check(intact, "Geôlier : les deux piliers et la caisse restent solides après les impacts")
	# Le nouveau bloc de test ferme aussi la fuite à gauche du second pilier.
	var barrier := Breakable.new()
	barrier.setup(Rect2(381, 272, 14, 48), 3)
	arena.add_child(barrier)
	hero.position = Vector2(403, 320)
	hero.velocity = Vector2.ZERO
	await t._frames(5)
	boss.target = hero
	t.check(hero.is_on_floor()
		and hero.test_move(hero.global_transform, Vector2(-32, 0))
		and hero.test_move(hero.global_transform, Vector2(32, 0))
		and boss.choose_attack() == boss.counterweight_drag,
		"Geôlier : entre deux obstacles, la traîne sautée remplace la grille sans issue")
	await t._cleanup(arena)


func _get_obstacles(arena: TestArena) -> Array[Node]:
	var blocks: Array[Node] = []
	for node: Node in arena.get_tree().get_nodes_in_group(&"breakables"):
		if arena.is_ancestor_of(node):
			blocks.append(node)
	return blocks


func _check_grid_exit(t: Node, boss: Geolier, hero: Hero, feet: Vector2, direction: float,
		mark_count: int) -> void:
	hero.position = feet
	hero.velocity = Vector2.ZERO
	boss.facing = -1
	await t._frames(5)
	boss.target = hero
	var opposite_motion := Vector2(-direction * 32.0, 0.0)
	var open_motion := -opposite_motion
	var picked: AttackSpec = boss.choose_attack()
	t.check(hero.is_on_floor() and hero.test_move(hero.global_transform, opposite_motion)
		and not hero.test_move(hero.global_transform, open_motion) and picked != null,
		"Geôlier à %s : l’obstacle ferme un côté, la marche reste possible de l’autre" % feet)
	boss.start_attack(boss.double_grid)
	var marks: Array[Rect2] = boss.telegraph_rects()
	t.check(marks.size() == mark_count and marks[0].intersects(hero._body_rect()),
		"Geôlier à %s : la double chute conserve %d marque(s)" % [feet, mark_count])
	var initial_hits: int = hero.hits_taken
	hero.intent.move = direction
	for frame: int in 24:
		await t._frames(1)
		if absf(hero.position.x - feet.x) >= 34.0:
			break
	hero.intent.move = 0.0
	boss.step(1.21)
	var escaped: bool = boss.phase == Enemy.Phase.ACTIVE and hero.hits_taken == initial_hits
	for mark: Rect2 in marks:
		escaped = escaped and not mark.intersects(hero._body_rect())
	t.check(escaped, "Geôlier à %s : le Sabreur peut dégager les marques à pied" % feet)
	boss.step(0.11)


func _check_starter_victory(t: Node, data: HeroData) -> void:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.GEOLIER_TEST
	arena.net_config = {"mode": "solo", "dev": true, "net_test": true, "hero": data.hero_id}
	var hero: Hero = arena.get_node("Hero") as Hero
	hero.use_device_input = false
	t.add_child(arena)
	var boss := arena.tier_boss as Geolier
	var label: String = "Geôlier / %s" % data.display_name
	t.check(boss != null and boss.health.hp == Geolier.SOLO_HP and hero.data == data
		and hero.loadout.relics.is_empty() and hero.loadout.technique == &""
		and hero.loadout.weapon_upgrades.is_empty() and hero.stat_relics.is_empty()
		and hero.run_upgrades.is_empty() and hero.weapon_stage() == 0,
		"%s : boss intact et équipement de départ" % label)
	if boss == null:
		await t._cleanup(arena)
		return
	t.check(_pedestals(arena).is_empty(), "%s : aucun socle avant la victoire" % label)
	hero.position = Vector2(440, 320)
	await t._frames(5)
	hero.set_physics_process(false)

	var impacts: Array[int] = []
	var dealt: DamageInfo
	var elapsed: float = 0.0
	var next_hit: float = 0.0
	var combo_until: float = 0.0
	var combo_window: float = FaucheuseKit.COMBO_WINDOW if data == FAUCHEUSE else SabreurKit.COMBO_WINDOW
	var combo: int = 0
	var last_phase: int = boss.phase
	var delta: float = 1.0 / float(Engine.physics_ticks_per_second)
	for frame: int in floori(FIGHT_LIMIT / delta):
		var warning: bool = boss.phase == Enemy.Phase.WINDUP
		var active: bool = boss.phase == Enemy.Phase.ACTIVE
		# Le placement représente la sortie du contour. Les tests précédents
		# vérifient son franchissement réel à pied et en sautant.
		if warning or active:
			hero.position.x = 505.0 if active or boss.phase_time <= 0.35 else 440.0
		else:
			hero.position.x = 440.0
		if active and last_phase != Enemy.Phase.ACTIVE and not impacts.has(boss.boss_phase):
			impacts.append(boss.boss_phase)
		last_phase = boss.phase

		# Simuler les impacts des attaques primaires avec les valeurs du kit.
		# La mêlée attend une ouverture. Le Mage tire aussi pendant l'annonce.
		if elapsed >= next_hit and not active and (not warning or data == MAGE) and hero.position.x == 440.0:
			if elapsed >= combo_until:
				combo = 0
			var hit: Dictionary = _starter_hit(data, combo)
			dealt = DamageInfo.from_player(hero.player_slot, hit["damage"], hit["ability"])
			boss.receive_hit(dealt, hero)
			next_hit = elapsed + float(hit["interval"])
			combo_until = next_hit + combo_window
			combo = (combo + 1) % 3
		if not boss.is_alive() or hero.is_dead():
			break
		await t._frames(1)
		elapsed += delta

	t.check(dealt != null and boss.health.hp == 0 and not boss.is_alive() and not hero.is_dead()
		and elapsed > 0.0 and elapsed < FIGHT_LIMIT,
		"%s : victoire en %.2f s simulées" % [label, elapsed])
	t.check(impacts.has(1) and impacts.has(2) and hero.hits_taken == 0,
		"%s : impacts traversés sans dégât dans les deux phases" % label)
	if dealt != null and not boss.is_alive():
		_check_key(t, arena, boss, hero, dealt, label)
	await t._cleanup(arena)


func _starter_hit(data: HeroData, combo: int) -> Dictionary:
	if data == MAGE:
		return {"damage": MageKit.PROJ_DAMAGE, "ability": &"mage_bolt",
			"interval": MageKit.PROJ_COOLDOWN}
	if data == FAUCHEUSE:
		var scythe: Dictionary = FaucheuseKit.COMBO[combo]
		return {"damage": roundi(FaucheuseKit.STD * float(scythe["pct"])), "ability": &"faucheuse_moisson",
			"interval": float(scythe["lock"]) / FaucheuseKit.ATTACK_SPEED}
	var blade: Dictionary = SabreurKit.COMBO[combo]
	return {"damage": blade["damage"], "ability": &"sabreur_slash", "interval": blade["lock"]}


func _pedestals(arena: TestArena) -> Array[RewardPedestal]:
	var offers: Array[RewardPedestal] = []
	for child: Node in arena.actors.get_children():
		var pedestal := child as RewardPedestal
		if pedestal != null and not pedestal.is_taken and not pedestal.is_queued_for_deletion():
			offers.append(pedestal)
	return offers


func _check_key(t: Node, arena: TestArena, boss: Geolier, hero: Hero, hit: DamageInfo,
		label: String) -> void:
	var repeated: bool = boss.receive_hit(hit, hero)
	var offers: Array[RewardPedestal] = _pedestals(arena)
	var outcome: Dictionary = arena.outcomes[0] if arena.outcomes.size() == 1 else {}
	var result: Variant = outcome.get("result", "")
	t.check(not repeated and result is String and result == "victory" and offers.size() == 1,
		"%s : un seul résultat de victoire et un seul socle malgré le coup répété" % label)
	if offers.size() != 1:
		return
	var pedestal: RewardPedestal = offers[0]
	t.check(pedestal.offer_id == BOSS_KEY and pedestal.offer_kind == &"bonus"
		and pedestal.owner_slot == hero.player_slot and hero.stat_relics.is_empty(),
		"%s : la Clef est proposée au vainqueur sur son socle personnel" % label)
	var claims: Array[StringName] = []
	pedestal.taken.connect(func(_slot: int, _kind: StringName, id: StringName, _destroyed: StringName) -> void:
		claims.append(id))
	hero.position = pedestal.position
	hero.intent.interact_held = true
	pedestal._physics_process(RewardPedestal.TAKE_TIME)
	pedestal._physics_process(RewardPedestal.TAKE_TIME)
	hero.intent.interact_held = false
	t.check(pedestal.is_taken and claims == [BOSS_KEY] and hero.stat_relics == [BOSS_KEY]
		and is_equal_approx(hero.cd_factor(), 0.94) and _pedestals(arena).is_empty(),
		"%s : la prise unique applique la réduction de recharge de 6 % et retire le socle" % label)
