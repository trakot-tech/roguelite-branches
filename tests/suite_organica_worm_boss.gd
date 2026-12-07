extends RefCounted
## Lot 11, 2e tranche : le Ver originel en combat (récit H-12).

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")


func run(t: Node) -> void:
	await _test_fight(t)


func _fighting_worm(hearts: int) -> OrganicaWorm:
	for run_seed: int in range(1, 100):
		if OrganicaWorm.is_present(run_seed):
			var worm := OrganicaWorm.create(run_seed, hearts)
			worm.wake(true)
			worm.engage()
			return worm
	return null


func _hit(boss: OrganicaWormBoss, amount: int, from: Node2D) -> void:
	boss.health.invulnerable_time = 0.0
	boss.phase = Enemy.Phase.IDLE
	boss.receive_hit(DamageInfo.make(amount, &"test"), from)


func _test_fight(t: Node) -> void:
	var world: Node2D = t._make_world()
	var refused := OrganicaWormBoss.new()
	t.check(not refused.configure_worm(null) and not refused.configure_worm(OrganicaWorm.create(1, 3)),
		"VER-03 · refus d'un Ver qui n'est pas en combat")
	refused.free()
	var state := _fighting_worm(3)
	state.hp = 1200  # blessé lors d'une rencontre précédente
	var boss := OrganicaWormBoss.new()
	t.check(boss.configure_worm(state), "VER-03 · Ver en combat prêt")
	boss.position = Vector2(320, 320)
	world.add_child(boss)
	boss.set_physics_process(false)
	var hero: Hero = t._spawn_hero(world, SABREUR, 340.0)
	hero.player_slot = 1
	boss.setup_team(2)
	await t._frames(3)
	boss.target = hero
	boss.facing = 1
	t.check(boss.health.max_hp == OrganicaWorm.MAX_HP and boss.health.hp == 1200
		and boss.boss_title() == "Ver originel" and NetSync.ENTITY_REGISTRY.has(&"organica_worm"),
		"VER-03 · PV repris de l'état (1 200 sur 1 500), même à deux joueurs")
	# Attaques choisies selon la distance, et toujours annoncées.
	t.check(boss.choose_attack() == boss.bite, "VER-03 · morsure au contact")
	boss.start_attack(boss.bite)
	var announced: bool = boss.phase == Enemy.Phase.WINDUP and not boss.telegraph_rects().is_empty()
	boss.current = null
	boss.phase = Enemy.Phase.IDLE
	boss._zones.clear()
	hero.global_position.x = 390.0
	await t._frames(2)
	var sweep_pick: bool = boss.choose_attack() == boss.sweep
	hero.global_position.x = 560.0
	await t._frames(2)
	t.check(announced and sweep_pick and boss.choose_attack() == boss.shoots,
		"VER-03 · morsure, balayage puis éruption selon la distance, chacune annoncée")
	# La partie touchée dépend d'où vient le coup.
	var probe := Node2D.new()
	world.add_child(probe)
	var parts: Array[StringName] = []
	for point: Vector2 in [Vector2(320, 260), Vector2(350, 290), Vector2(350, 315), Vector2(290, 310), Vector2(318, 310)]:
		parts.append(boss.part_hit_from(point))
	t.check(str(parts) == str([&"pointes", &"yeux", &"machoire", &"queue", &"carapace"]),
		"VER-04 · partie touchée selon la position du coup (%s)" % [parts])
	# Mâchoire détruite : la morsure perd 30 %.
	probe.global_position = Vector2(350, 315)
	var bite_before: int = boss.bite.damage
	_hit(boss, OrganicaWorm.part_max_hp(), probe)
	t.check(state.part_broken(&"machoire") and boss.bite.damage == int(round(bite_before * 0.7))
		and boss.health.hp == state.hp and state.materials.has(&"croc_ancestral"),
		"VER-04 · mâchoire détruite : morsure à 70 %%, matériau donné, PV du nœud = PV de l'état")
	# Queue détruite : balayage à 60 % de portée.
	probe.global_position = Vector2(290, 310)
	_hit(boss, OrganicaWorm.part_max_hp(), probe)
	var band: Array[Rect2] = boss._zones_for(boss.sweep)
	t.check(state.part_broken(&"queue") and band.size() > 0
		and band[0].size.x <= BossEsprit.SWEEP_REACH * 0.6 * 2.0 + 1.0,
		"VER-04 · queue détruite : balayage plus court (%.0f px)" % (band[0].size.x if band.size() > 0 else -1.0))
	# Retraite au seuil : le Ver disparaît, rien ne reste actif.
	var outcomes: Array[StringName] = []
	boss.fight_over.connect(func(outcome: StringName) -> void: outcomes.append(outcome))
	probe.global_position = Vector2(318, 310)
	while outcomes.is_empty() and state.hp > 0:
		_hit(boss, 60, probe)
	t.check(outcomes.size() == 1 and outcomes[0] == &"retraite" and not boss.visible and boss.telegraph_rects().is_empty()
		and state.state == OrganicaWorm.AWAKE and state.hp <= 750,
		"VER-02 · à 50 %% des PV (3 cœurs), il se retire et n'attaque plus (%s, %d PV)" % [outcomes, state.hp])
	var hp_after: int = state.hp
	_hit(boss, 60, probe)
	t.check(state.hp == hp_after, "VER-02 · plus de dégâts une fois retiré")
	await t._cleanup(world)
