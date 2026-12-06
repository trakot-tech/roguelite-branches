extends RefCounted

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")


func run(t: Node) -> void:
	var sounds := Sfx.played.duplicate()
	var corpses := Servant.corpses.duplicate()
	var auto_quit: bool = t.get_tree().auto_accept_quit
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = true
	arena.net_config = {"net_test": true}
	t.add_child(arena)
	arena._take_gate(arena.gate_by_id(&"exit_a"))
	arena.run["biome"] = String(WorldGraph.FINAL_ID)
	arena.run["boss_id"] = String(WorldGraph.FINAL_ID)
	arena.run[WorldGraph.FINAL_ACCESS] = true
	arena.run["completed_biomes"] = [String(BiomeLayout.PUITS), String(BiomeLayout.CRETES), String(BiomeLayout.FORET)]
	arena.load_sector(BiomeLayout.FINAL_ROOM, "arrival")

	var boss := arena.tier_boss as BossVeilleur
	var gate := arena.gate_by_id(BiomeLayout.FINAL_EXIT)
	var ready: bool = is_instance_valid(boss) and is_instance_valid(gate)
	t.check(ready and boss.boss_title() == "Le Veilleur" and boss.health.hp == 1200 and not gate.is_open,
		"Veilleur : boss dédié, 1 200 PV et sortie verrouillée")
	if ready:
		await _check_fight(t, arena, boss, gate)
	await t._cleanup(arena)
	t.get_tree().auto_accept_quit = auto_quit
	Sfx.played = sounds
	Servant.corpses.assign(corpses)


func _place(hero: Hero, x: float, y: float = 280.0) -> void:
	hero.global_position = Vector2(x, y)
	hero.velocity = Vector2.ZERO


func _check_fight(t: Node, arena: TestArena, boss: BossVeilleur, gate: SectorGate) -> void:
	boss.set_physics_process(false)
	var host := arena.local_hero()
	host.use_device_input = false
	var mage := arena.spawn_guest(&"mage")
	boss.setup_team(2)
	t.check(boss.health.hp == 1680, "Veilleur : PV duo de TierBoss")
	_place(host, 320.0)
	_place(mage, 36.0)
	await t._frames(3)
	var host_hp: int = host.health.hp
	var mage_hp: int = mage.health.hp
	boss.step(0.02)
	t.check(host.health.hp == host_hp and boss.get_threats().is_empty(), "Veilleur : aucun dégât au contact")

	for point: Vector2 in [Vector2(36, 280), Vector2(157, 280), Vector2(184, 264),
			Vector2(452, 264), Vector2(483, 280), Vector2(602, 280)]:
		_place(mage, point.x, point.y)
		mage.facing = 1 if point.x < boss.global_position.x else -1
		await t._frames(3)
		boss.target = mage
		var candidate: Array[Rect2] = boss._zones_for(boss.valve)
		t.check(BossVeilleur.ROOM.encloses(candidate[0]) and boss._heroes_can_escape(candidate, boss.valve),
			"Veilleur : refuge accessible au pied ou au bord du gradin %s" % str(point))
		t.check(MageKit._clear_shot(mage, boss), "Veilleur : ligne de tir du Mage %s" % str(point))

	_place(mage, 320.0, 170.0)
	await t._frames(2)
	boss.target = host
	boss.start_attack(boss.valve)
	t.check(boss.phase == Enemy.Phase.IDLE and boss.telegraph_rects().is_empty(),
		"Veilleur : attend si le second héros est sans appui")
	_place(mage, 327.0)
	await t._frames(3)
	boss.start_attack(boss.valve)
	var zones: Array[Rect2] = boss.telegraph_rects().duplicate()
	var threats: Array[Dictionary] = boss.get_threats()
	t.check(boss.phase == Enemy.Phase.WINDUP and is_equal_approx(boss.phase_time, 1.10)
		and zones.size() == 1 and zones[0].size.x == 52.0 and threats.size() == 1
		and threats[0].get("rect", Rect2()) == zones[0], "Veilleur : annonce de vanne et menace du robot")
	_check_replica(t, arena, boss)

	_place(mage, 410.0)
	await t._frames(2)
	boss.step(1.09)
	t.check(boss.phase == Enemy.Phase.WINDUP and boss.telegraph_rects() == zones
		and host.health.hp == host_hp and mage.health.hp == mage_hp,
		"Veilleur : contour figé et aucun dégât pendant l'annonce")
	_place(mage, 327.0)
	await t._frames(2)
	boss.step(0.02)
	t.check(boss.phase == Enemy.Phase.ACTIVE and boss.telegraph_rects() == zones
		and host.health.hp == host_hp - 12 and mage.health.hp == mage_hp - 12,
		"Veilleur : impact de la vanne dans la colonne, une touche par héros")
	host.health.tick(1.0)
	mage.health.tick(1.0)
	boss.step(0.06)
	t.check(host.health.hp == host_hp - 12 and mage.health.hp == mage_hp - 12,
		"Veilleur : aucune touche répétée pendant la pose d'impact")
	boss.step(0.07)
	t.check(boss.phase == Enemy.Phase.RECOVERY and is_equal_approx(boss.phase_time, 1.20)
		and boss.get_threats().is_empty(), "Veilleur : ouverture de 1,20 s après la vanne")
	boss.receive_hit(DamageInfo.make(250, &"test"), null)
	t.check(boss.phase == Enemy.Phase.RECOVERY and is_equal_approx(boss.phase_time, 1.20)
		and boss.boss_phase == 1 and boss.health.hp == 1430,
		"Veilleur : la rupture d’équilibre conserve la riposte de phase 1")
	boss.step(1.19)
	t.check(boss.phase == Enemy.Phase.RECOVERY, "Veilleur : l'ouverture va jusqu'au bout")
	boss.step(0.02)
	boss.step(0.49)
	t.check(boss.phase == Enemy.Phase.IDLE, "Veilleur : au moins 0,5 s de répit après l'ouverture")

	_place(host, 250.0)
	_place(mage, 202.0, 264.0)
	await t._frames(5)
	boss.target = host
	boss.start_attack(boss.sweep)
	var band: Array[Rect2] = boss.telegraph_rects().duplicate()
	t.check(boss.phase == Enemy.Phase.WINDUP and is_equal_approx(boss.phase_time, 1.0)
		and boss.facing == -1 and band.size() == 2
		and band[0] == Rect2(200, 240, 8, 24) and band[1] == Rect2(208, 256, 112, 24),
		"Veilleur : le balayage de 120 px suit le gradin et annonce son sens")
	_place(host, 350.0)
	await t._frames(3)
	var before_mage: int = mage.health.hp
	var before_host: int = host.health.hp
	boss.step(1.01)
	t.check(boss.telegraph_rects() == band and boss.facing == -1
		and host.health.hp == before_host and mage.health.hp == before_mage - 12,
		"Veilleur : le balayage touche sur l'épaule et laisse libre l'arrière")
	boss.step(0.13)
	t.check(boss.phase == Enemy.Phase.RECOVERY and is_equal_approx(boss.phase_time, 1.20),
		"Veilleur : même fenêtre de riposte après le balayage")
	boss.receive_hit(DamageInfo.make(2000, &"test"), null)
	t.check(boss.phase == Enemy.Phase.DEAD and boss.get_threats().is_empty() and not gate.is_open,
		"Veilleur : le coup fatal efface les menaces avant la confirmation")
	arena._step_final_victory(0.02)
	t.check(boss.phase == Enemy.Phase.DEAD and boss.get_threats().is_empty() and gate.is_open
		and arena._final_confirmed(arena.run),
		"Veilleur : la victoire efface les menaces et ouvre la sortie")


func _check_replica(t: Node, arena: TestArena, boss: BossVeilleur) -> void:
	var replica := arena.net._create_entity(boss.net_type()) as BossVeilleur
	t.check(is_instance_valid(replica), "Veilleur : type enregistré pour l'invité")
	if not is_instance_valid(replica):
		return
	replica.process_mode = Node.PROCESS_MODE_DISABLED
	arena.actors.add_child(replica)
	var snapshot: Dictionary = boss.net_state()
	replica.apply_net_state(snapshot)
	t.check(replica.telegraph_rects() == boss.telegraph_rects() and replica.facing == boss.facing
		and is_equal_approx(replica.phase_time, boss.phase_time), "Veilleur : l'invité reçoit la même annonce")
	snapshot.erase("vz")
	replica.apply_net_state(snapshot)
	t.check(replica.telegraph_rects().is_empty(), "Veilleur : zones facultatives dans l'instantané")
	snapshot["vz"] = [Rect2(-10000, 0, 500, 300)]
	snapshot["pt"] = INF
	snapshot["f"] = -42
	replica.apply_net_state(snapshot)
	t.check(replica.telegraph_rects().is_empty() and replica.phase_time == 0.0 and replica.facing == -1,
		"Veilleur : zones hors salle rejetées, durée et sens bornés")
	replica.free()
