extends RefCounted

const ARENA := preload("res://scenes/arena/test_arena.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const FAUCHEUSE: HeroData = preload("res://data/heroes/faucheuse.tres")


func run(t: Node) -> void:
	var sounds := Sfx.played.duplicate()
	var corpses := Servant.corpses.duplicate()
	await _combat(t)
	await _series(t)
	await _steps(t)
	await _escape_for_each_hero(t)
	await _forest_recovery(t)
	Sfx.played = sounds
	Servant.corpses.assign(corpses)


func _fixture(t: Node, first_x: float, second_x: float, data: HeroData = SABREUR) -> BossEsprit:
	var world: Node2D = t._make_world()
	var spirit := BossEsprit.new()
	spirit.position = Vector2(320, 320)
	world.add_child(spirit)
	spirit.set_physics_process(false)
	var first: Hero = t._spawn_hero(world, data, first_x)
	first.player_slot = 1
	var second: Hero = t._spawn_hero(world, SABREUR, second_x)
	second.player_slot = 2
	spirit.setup_team(2)
	await t._frames(3)
	spirit.target = first
	return spirit


func _combat(t: Node) -> void:
	var spirit := await _fixture(t, 309.0, 333.0)
	var first: Hero = spirit.target
	var second: Hero = spirit.alive_heroes()[1]
	var first_hp: int = first.health.hp
	var second_hp: int = second.health.hp
	t.check(spirit.health.max_hp == 1120 and spirit.choose_attack() == spirit.sweep,
		"Esprit : PV duo et balayage choisi près du tronc")
	spirit.step(0.1)
	t.check(first.health.hp == first_hp and second.health.hp == second_hp and spirit.get_threats().is_empty(),
		"Esprit : rien ne blesse avant le coup")
	spirit.start_attack(spirit.sweep)
	var band: Array[Rect2] = spirit.telegraph_rects().duplicate()
	t.check(band == [Rect2(232, 296, 176, 24)] and is_equal_approx(spirit.phase_time, 1.0)
		and spirit.get_threats().size() == band.size(), "Esprit : contour, hauteur et annonce du balayage")
	spirit._enter_active()
	first.health.invulnerable_time = 0.0
	second.health.invulnerable_time = 0.0
	spirit._active_process(0.0)
	t.check(first_hp - first.health.hp == 12 and second_hp - second.health.hp == 12,
		"Esprit : un balayage touche chaque héros une seule fois")
	spirit.health.hp = 561
	spirit.receive_hit(DamageInfo.make(2, &"test"), null)
	t.check(spirit.boss_phase == 1 and spirit.telegraph_rects() == band, "Esprit : le coup engagé finit avant la transition")
	spirit._enter_recovery()
	spirit.step(spirit.sweep.recovery + 0.01)
	t.check(spirit.boss_phase == 2 and spirit.current == null and spirit.get_threats().is_empty()
		and is_equal_approx(spirit._phase_pose_until - spirit._clock, BossEsprit.PHASE_PAUSE),
		"Esprit : retrait des racines et pause à mi-vie")
	var replica := BossEsprit.new()
	spirit.get_parent().add_child(replica)
	replica.set_physics_process(false)
	replica.apply_net_state(spirit.net_state())
	t.check(replica.boss_phase == 2 and is_equal_approx(replica._phase_pose_until - replica._clock, 0.8),
		"Esprit : pause de phase répliquée")
	await t._cleanup(spirit.get_parent())


func _series(t: Node) -> void:
	for blocked: bool in [false, true]:
		var spirit := await _fixture(t, 495.0, 280.0)
		var world := spirit.get_parent()
		var second: Hero = spirit.alive_heroes()[1]
		spirit.boss_phase = 2
		if blocked:
			# Le second reste en sécurité au sol, dans un refuge que le balayage couvrirait.
			_hazard(world, Rect2(228, 284, 36, 36))
			_hazard(world, Rect2(296, 284, 115, 36))
			_hazard(world, Rect2(264, 242, 32, 42))
			t.check(not spirit._heroes_can_escape(spirit._zones_for(spirit.sweep), spirit.sweep),
				"Esprit : le contrôle du balayage tient compte du refuge du second")
			spirit.start_attack(spirit.sweep)
			t.check(spirit.phase == Enemy.Phase.IDLE, "Esprit : aucun avertissement quand le balayage ferme le refuge")
		t.check(spirit.choose_attack() == spirit.shoots, "Esprit : pousses choisies loin du tronc")
		spirit.start_attack(spirit.shoots)
		var zones: Array[Rect2] = spirit.telegraph_rects().duplicate()
		t.check(zones.size() == 2 and is_equal_approx(spirit.phase_time, 1.15),
			"Esprit : deux pousses fixes et une annonce de 1,15 s")
		if zones.size() == 2:
			t.check(is_equal_approx(zones[0].position.x - zones[1].end.x, 56.0),
				"Esprit : passage entre les deux pousses")
		var net := NetSync.new()
		var replica := net._create_entity(&"boss_esprit") as BossEsprit
		net.free()
		t.check(is_instance_valid(replica), "Esprit : le registre réseau crée le boss dédié")
		if not is_instance_valid(replica):
			await t._cleanup(world)
			continue
		world.add_child(replica)
		replica.set_physics_process(false)
		var state := spirit.net_state()
		replica.apply_net_state(state)
		t.check(replica.telegraph_rects() == zones and replica.current == replica.shoots
			and replica.get_threats().size() == 2, "Esprit : mêmes annonces et menaces chez l'invité")
		state.erase("ez")
		state.erase("ep")
		replica.apply_net_state(state)
		t.check(replica.telegraph_rects().is_empty(), "Esprit : les champs réseau sont facultatifs")
		state["ez"] = [Rect2(0, 0, 9000, 9000), "invalide"]
		state["ep"] = 9000
		replica.apply_net_state(state)
		t.check(replica.telegraph_rects().is_empty() and is_equal_approx(replica._phase_pose_until - replica._clock, 0.8),
			"Esprit : les champs réseau sont bornés")
		replica.free()
		if spirit.phase != Enemy.Phase.WINDUP:
			await t._cleanup(world)
			continue
		var second_hp: int = second.health.hp
		var first_hp: int = spirit.target.health.hp
		spirit._enter_active()
		spirit.target.health.invulnerable_time = 0.0
		spirit._active_process(0.0)
		t.check(spirit.telegraph_rects() == zones and first_hp - spirit.target.health.hp == 10
			and second.health.hp == second_hp, "Esprit : une touche dans les pousses et aucun dégât dans le passage sûr")
		spirit._enter_recovery()
		if not blocked:
			t.check(spirit.phase == Enemy.Phase.WINDUP and spirit.current == spirit.sweep
				and is_equal_approx(spirit.phase_time, 1.0) and spirit.telegraph_rects() != zones,
				"Esprit : annonce séparée du balayage après disparition des pousses")
			if spirit.phase == Enemy.Phase.WINDUP:
				spirit._enter_active()
				spirit._enter_recovery()
		t.check(spirit.phase == Enemy.Phase.RECOVERY and is_equal_approx(spirit.phase_time, 1.6)
			and spirit.get_threats().is_empty(), "Esprit : cœur exposé après la série ou après les pousses seules")
		await t._cleanup(world)


func _steps(t: Node) -> void:
	var spirit := await _fixture(t, 496.0, 280.0)
	var world := spirit.get_parent()
	# Un gradin raccordé au sol coupe la pousse en deux marques contiguës.
	var step := StaticBody2D.new()
	step.position = Vector2(540, 312)
	var collision := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(88, 16)
	collision.shape = shape
	step.add_child(collision)
	world.add_child(step)
	await t._frames(2)
	# Le gradin peut pousser le héros de quelques pixels : la cible est replacée avant la mesure.
	spirit.target.global_position.x = 496.0
	var zones: Array[Rect2] = spirit._zones_for(spirit.shoots)
	var fits: bool = zones.size() == 3 and zones[0].is_equal_approx(Rect2(480, 232, 16, 88)) \
		and zones[1].is_equal_approx(Rect2(496, 216, 16, 88))
	if not fits:
		print("  détail gradin : ", zones)
	t.check(fits, "Esprit : les marques épousent le gradin")
	await t._cleanup(world)


func _escape_for_each_hero(t: Node) -> void:
	for data: HeroData in [SABREUR, MAGE, FAUCHEUSE]:
		var spirit := await _fixture(t, 320.0, 495.0, data)
		var band: Array[Rect2] = spirit._zones_for(spirit.sweep)
		t.check(spirit._can_jump_out(spirit.target, band, []),
			"Esprit : %s peut sauter par-dessus le balayage" % data.display_name)
		spirit.target = spirit.alive_heroes()[1]
		var zones: Array[Rect2] = spirit._zones_for(spirit.shoots)
		spirit.target = spirit.alive_heroes()[0]
		spirit.target.global_position.x = 495.0
		await t._frames(2)
		t.check(spirit._can_walk_out(spirit.target, zones, [], spirit.shoots.windup),
			"Esprit : %s peut sortir des pousses à pied" % data.display_name)
		await t._cleanup(spirit.get_parent())


func _hazard(world: Node, area: Rect2) -> void:
	var hazard := Hazard.new()
	hazard.setup(area, true, Hazard.FIRE, 10.0, 5.0)
	world.add_child(hazard)


func _forest_recovery(t: Node) -> void:
	var dir := "user://test_esprit_lot1_%d" % Time.get_ticks_usec()
	var error := SaveStore.last_error
	var warning := SaveStore.last_warning
	var auto_quit: bool = t.get_tree().auto_accept_quit
	t.check(SaveStore.write(SaveStore.world_path(dir), "monde", {"world": {"world_seed": 2}}),
		"Esprit : graine de reprise enregistrée")
	var arena := _open(t, dir)
	var ready: bool = _cross(arena, &"exit_c", BiomeLayout.FORET_ENTRY) \
		and _cross(arena, BiomeLayout.FORET_ROOTS, BiomeLayout.FORET_ROOTS) \
		and _cross(arena, BiomeLayout.FORET_PASSAGE, BiomeLayout.FORET_PASSAGE) \
		and _cross(arena, BiomeLayout.FORET_BOSS, BiomeLayout.FORET_BOSS)
	t.check(ready and is_instance_valid(arena.tier_boss) and arena.tier_boss is BossEsprit,
		"Esprit : combat dédié installé au grand arbre")
	if ready and is_instance_valid(arena.tier_boss) and arena.tier_boss is BossEsprit:
		var spirit := arena.tier_boss as BossEsprit
		spirit.health.hp = 399
		spirit._retract_roots()
		await t._cleanup(arena)
		arena = _open(t, dir)
		spirit = arena.tier_boss as BossEsprit
		var gate := arena.gate_by_id(BiomeLayout.FORET_EXIT)
		t.check(arena.encounter == BiomeLayout.FORET_BOSS and not arena.recovered_from.is_empty()
			and is_instance_valid(spirit) and spirit.health.hp == 800 and spirit.boss_phase == 1
			and is_instance_valid(gate) and not gate.is_open,
			"Esprit : reprise au seuil d'entrée, combat inachevé rejoué depuis le début")
		if is_instance_valid(spirit):
			spirit.receive_hit(DamageInfo.make(800, &"test"), null)
			var offers: int = 0
			for node: Node in arena.actors.get_children():
				var pedestal := node as RewardPedestal
				if is_instance_valid(pedestal) and pedestal.offer_id == &"racine_de_l_esprit":
					offers += 1
			t.check(is_instance_valid(gate) and gate.is_open and offers == 1 and spirit.get_threats().is_empty()
				and arena.run.get("biome_boss_defeated", "") == "boss_esprit",
				"Esprit : la victoire ouvre le seuil et donne une Racine")
			if _cross(arena, BiomeLayout.FORET_EXIT, BiomeLayout.FORET_EXIT):
				await t._cleanup(arena)
				arena = _open(t, dir)
				t.check(arena.encounter == BiomeLayout.FORET_EXIT and not arena.recovered_from.is_empty()
					and arena.run.get("biome_boss_defeated", "") == "boss_esprit",
					"Esprit : reprise de la victoire après le seuil de sortie")
				t.check(_cross(arena, BiomeLayout.FORET_BOSS, BiomeLayout.FORET_BOSS)
					and not is_instance_valid(arena.tier_boss) and not is_instance_valid(arena.boss),
					"Esprit : le boss vaincu reste absent au retour dans la salle")
	await t._cleanup(arena)
	var classic := _open(t, "", &"boss")
	t.check(is_instance_valid(classic.boss) and classic.boss.net_type() == &"boss"
		and classic.boss.attack_by_id(&"boss_volley") == classic.boss.volley
		and not is_instance_valid(classic.tier_boss), "Esprit : BossDraft et sa salve restent en usage historique")
	await t._cleanup(classic)
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
	SaveStore.last_error = error
	SaveStore.last_warning = warning
	t.get_tree().auto_accept_quit = auto_quit


func _open(t: Node, dir: String, encounter: StringName = SectorDefs.START) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = encounter
	arena.biome_mode = encounter == SectorDefs.START
	arena.biome_rooms_enabled = arena.biome_mode
	arena.net_config = {"save_dir": dir, "hero": &"sabreur", "recovery": "resume", "net_test": true}
	var hero := arena.get_node("Hero") as Hero
	hero.use_device_input = false
	t.add_child(arena)
	return arena


func _cross(arena: TestArena, id: StringName, destination: StringName) -> bool:
	var version: int = arena.sector_version
	var gate := arena.gate_by_id(id)
	if not is_instance_valid(gate) or not gate.is_open:
		return false
	arena.hero.global_position = RunGraph.gate_foot(gate.data)
	arena._process_gates(SectorGate.HOLD_TIME)
	return arena.encounter == destination and arena.sector_version == version + 1
