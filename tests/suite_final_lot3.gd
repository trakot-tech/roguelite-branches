extends RefCounted

const MESURE := preload("res://tests/mesure_veilleur.gd")


func run(t: Node) -> void:
	var sounds := Sfx.played.duplicate()
	var corpses := Servant.corpses.duplicate()
	await _thresholds(t)
	await _skip_after_impact(t)
	for refused: bool in [false, true]:
		await _roots(t, refused)
		await _drain(t, refused)
	Sfx.played = sounds
	Servant.corpses.assign(corpses)


func _fixture(t: Node) -> TestArena:
	var arena: TestArena = MESURE.make_arena(&"sabreur", 1)
	t.add_child(arena)
	MESURE.open_retenue(arena)
	var boss := arena.tier_boss as BossVeilleur
	t.check(is_instance_valid(boss), "Final 3 : Veilleur monté dans la Retenue")
	if is_instance_valid(boss):
		boss.set_physics_process(false)
	await t._frames(3)
	return arena


func _place(hero: Hero, x: float, y: float = 280.0) -> void:
	hero.global_position = Vector2(x, y)
	hero.velocity = Vector2.ZERO


func _thresholds(t: Node) -> void:
	var arena: TestArena = await _fixture(t)
	var boss := arena.tier_boss as BossVeilleur
	if is_instance_valid(boss):
		for next_phase: int in [2, 3]:
			var threshold: int = 792 if next_phase == 2 else 396
			boss.health.hp = threshold + 1
			boss._gap = 1.0
			boss.step(0.01)
			t.check(boss.boss_phase == next_phase - 1, "Final 3 : au-dessus du seuil %d" % threshold)
			boss.receive_hit(DamageInfo.make(1, &"test"), null)
			boss.step(0.01)
			t.check(boss.health.hp == threshold and boss.boss_phase == next_phase
				and boss.phase == Enemy.Phase.RECOVERY and boss.current == null
				and is_equal_approx(boss.phase_time, 0.80),
				"Final 3 : pause de changement au seuil exact %d" % threshold)
			boss.step(0.79)
			t.check(boss.phase == Enemy.Phase.RECOVERY and boss.get_threats().is_empty(),
				"Final 3 : aucune annonce pendant la pause")
			boss.step(0.02)
	await t._cleanup(arena)


func _skip_after_impact(t: Node) -> void:
	var arena: TestArena = await _fixture(t)
	var boss := arena.tier_boss as BossVeilleur
	if not is_instance_valid(boss):
		await t._cleanup(arena)
		return
	var transitions: Array[int] = []
	boss.phase_changed.connect(func(value: int) -> void: transitions.append(value))
	boss.target = arena.hero
	boss.start_attack(boss.valve)
	var zones: Array[Rect2] = boss.telegraph_rects().duplicate()
	if boss.phase == Enemy.Phase.WINDUP:
		boss.step(1.11)
		boss.receive_hit(DamageInfo.make(805, &"test"), null)
		t.check(boss.health.hp == 395 and transitions.is_empty() and not zones.is_empty()
			and boss.phase == Enemy.Phase.ACTIVE and boss.telegraph_rects() == zones,
			"Final 3 : gros dégâts sans verrou pendant le danger de la vanne")
		boss.step(0.13)
		t.check(boss.phase == Enemy.Phase.RECOVERY and boss.get_threats().is_empty(),
			"Final 3 : la colonne disparaît et la riposte reste disponible")
		boss.step(1.21)
		t.check(transitions == [3] and boss.current == null and boss.phase == Enemy.Phase.RECOVERY
			and is_equal_approx(boss.phase_time, 0.80), "Final 3 : saut direct à la phase 3 après la vanne")
		_check_snapshot(t, boss)
	else:
		t.check(false, "Final 3 : la vanne doit pouvoir s'engager avant le saut de phase")
	await t._cleanup(arena)


func _roots(t: Node, refused: bool) -> void:
	var arena: TestArena = await _fixture(t)
	var boss := arena.tier_boss as BossVeilleur
	if not is_instance_valid(boss):
		await t._cleanup(arena)
		return
	var host: Hero = arena.hero
	var guest: Hero = arena.spawn_guest(&"mage")
	guest.use_device_input = false
	boss.setup_team(2)
	boss.boss_phase = 2
	boss.health.hp = 1000
	_place(host, 250.0)
	_place(guest, 294.0)
	await t._frames(3)
	boss.target = host
	boss.start_attack(boss.valve)
	t.check(boss.phase == Enemy.Phase.WINDUP, "Final 3 : la vanne précède les racines")
	if boss.phase != Enemy.Phase.WINDUP:
		await t._cleanup(arena)
		return
	_place(host, 300.0)
	await t._frames(3)
	boss.step(1.11)
	# Avec une cible à 250, la seconde racine couvre 318–358.
	_place(host, 250.0)
	_place(guest, 338.0 if refused else 294.0)
	if refused:
		var slow := guest.data.duplicate() as HeroData
		slow.run_speed = 1.0
		guest.data = slow
	boss.attacks_on[guest.player_slot] = 2
	await t._frames(3)
	boss.step(0.13)
	var zones: Array[Rect2] = boss.telegraph_rects().duplicate()
	var first := Rect2(230, 32, 40, 248)
	var second := Rect2(318, 32, 40, 248)
	var expected: Array[Rect2] = [first]
	if not refused:
		expected.append(second)
	t.check(boss.current == boss.roots and boss.phase == Enemy.Phase.WINDUP
		and is_equal_approx(boss.phase_time, 1.20) and zones == expected
		and boss.get_threats().size() == expected.size(),
		"Final 3 : racines séparées par 48 px ou seconde marque retirée (refus=%s)" % refused)
	if boss.current == boss.roots:
		_check_snapshot(t, boss)
		var hp: int = host.health.hp
		var guest_hp: int = guest.health.hp
		boss.step(1.21)
		boss.step(0.06)
		t.check(host.health.hp == hp - 10 and guest.health.hp == guest_hp and boss.telegraph_rects() == zones,
			"Final 3 : une touche de 10 et invité en sécurité")
		boss.step(0.07)
		t.check(boss.phase == Enemy.Phase.RECOVERY and is_equal_approx(boss.phase_time, 1.40)
			and boss.get_threats().is_empty(), "Final 3 : 1,40 s sans pression après les racines")
	await t._cleanup(arena)


func _drain(t: Node, refused: bool) -> void:
	var arena: TestArena = await _fixture(t)
	var boss := arena.tier_boss as BossVeilleur
	if not is_instance_valid(boss):
		await t._cleanup(arena)
		return
	var hero: Hero = arena.hero
	boss.boss_phase = 3
	boss.health.hp = 395
	_place(hero, 250.0)
	await t._frames(3)
	boss.target = hero
	boss.start_attack(boss.choose_attack())
	t.check(boss.current == boss.valve and boss.facing == -1, "Final 3 : la vidange commence par la vanne")
	if boss.phase != Enemy.Phase.WINDUP:
		await t._cleanup(arena)
		return
	_place(hero, 360.0)
	await t._frames(3)
	boss.step(1.11)
	t.check(boss.phase == Enemy.Phase.ACTIVE and boss.telegraph_rects() == [Rect2(224, 32, 52, 248)],
		"Final 3 : la vanne reste le seul danger pendant son impact")
	if refused:
		# Le héros reste au sol dans le balai, avec trop peu de temps pour sortir.
		var slow := hero.data.duplicate() as HeroData
		slow.run_speed = 1.0
		slow.jump_velocity = 1.0
		hero.data = slow
	boss.step(0.13)
	if refused:
		t.check(boss.current == boss.valve and boss.phase == Enemy.Phase.RECOVERY,
			"Final 3 : second coup refusé faute de fuite")
	else:
		var band: Array[Rect2] = boss.telegraph_rects().duplicate()
		t.check(boss.phase == Enemy.Phase.WINDUP and boss.current == boss.drain_sweep
			and boss.facing == 1 and band == [Rect2(320, 256, 112, 24), Rect2(432, 240, 8, 24)]
			and is_equal_approx(boss.phase_time, 1.20),
			"Final 3 : le balai remplace la colonne et prend la nouvelle direction")
		if boss.current == boss.drain_sweep:
			_check_snapshot(t, boss)
			var hp: int = hero.health.hp
			boss.step(1.21)
			t.check(hero.health.hp == hp - 14, "Final 3 : le balai de vidange inflige 14 dégâts")
			boss.step(0.13)
	t.check(boss.phase == Enemy.Phase.RECOVERY and is_equal_approx(boss.phase_time, 1.80)
		and boss.get_threats().is_empty(), "Final 3 : crible exposé 1,80 s dans les deux cas")
	_check_snapshot(t, boss)
	boss.receive_hit(DamageInfo.make(140, &"test"), null)
	boss.step(1.79)
	t.check(boss.phase == Enemy.Phase.RECOVERY, "Final 3 : la rupture d'équilibre conserve l'ouverture")
	boss.step(0.02)
	boss.step(0.49)
	t.check(boss.phase == Enemy.Phase.IDLE and boss.get_threats().is_empty(),
		"Final 3 : au moins 0,5 s de répit après la vidange")
	await t._cleanup(arena)


func _check_snapshot(t: Node, boss: BossVeilleur) -> void:
	var replica := BossVeilleur.new()
	boss.get_parent().add_child(replica)
	replica.set_physics_process(false)
	var snapshot: Dictionary = boss.net_state()
	replica.apply_net_state(snapshot)
	t.check(replica.boss_phase == boss.boss_phase and replica.phase == boss.phase
		and replica.facing == boss.facing and is_equal_approx(replica.phase_time, boss.phase_time)
		and replica.telegraph_rects() == boss.telegraph_rects(),
		"Final 3 : même phase, même pose et mêmes dangers chez l'invité")
	snapshot.erase("bp")
	replica.apply_net_state(snapshot)
	t.check(replica.boss_phase == 1, "Final 3 : charge un ancien instantané sans phase")
	snapshot["bp"] = 99
	replica.apply_net_state(snapshot)
	t.check(replica.boss_phase == 3, "Final 3 : borne la phase reçue")
	replica.free()
