extends RefCounted
## Lot 13 d'Organica, 1re tranche : combat à trois et sorties A, B, C (récit H-13).


func run(t: Node) -> void:
	_test_alone(t)
	_test_boss_kills_boss(t)
	_test_players_first(t)
	_test_together(t)
	await _test_hybrids(t)


func _worm(state: StringName) -> OrganicaWorm:
	var worm := OrganicaWorm.new()
	worm.state = state
	return worm


func _test_alone(t: Node) -> void:
	for state: StringName in [OrganicaWorm.ABSENT, OrganicaWorm.DORMANT, OrganicaWorm.FLED, OrganicaWorm.DEAD]:
		var fight := OrganicaShowdown.begin(_worm(state))
		t.check(not fight.triangular and fight.fall(OrganicaShowdown.HEART, OrganicaShowdown.PLAYERS) == OrganicaShowdown.EXIT_A,
			"BOS-02 · Ver %s : combat seul contre le Cœur, sortie A" % state)
	var awake := OrganicaShowdown.begin(_worm(OrganicaWorm.AWAKE))
	t.check(awake.triangular and awake.worm_up, "BOS-02 · Ver éveillé à l'arrivée du Cœur : combat à trois")
	t.check(OrganicaShowdown.begin(null).fall(OrganicaShowdown.WORM, OrganicaShowdown.PLAYERS) == &"",
		"BOS-02 · un Ver absent ne peut pas tomber")


func _test_boss_kills_boss(t: Node) -> void:
	var fight := OrganicaShowdown.begin(_worm(OrganicaWorm.FIGHTING))
	fight.fall(OrganicaShowdown.HEART, OrganicaShowdown.WORM)
	fight.tick(0.0)
	var after_worm_wins: bool = fight.hybrid == OrganicaShowdown.WORM_PRIMORDIAL and not fight.is_over()
	t.check(after_worm_wins and fight.fall(OrganicaShowdown.WORM, OrganicaShowdown.PLAYERS) == OrganicaShowdown.EXIT_B,
		"BOS-03 · le Ver tue le Cœur : Ver primordial, puis sortie B")
	var other := OrganicaShowdown.begin(_worm(OrganicaWorm.FIGHTING))
	other.fall(OrganicaShowdown.WORM, OrganicaShowdown.HEART)
	other.tick(0.0)
	t.check(other.hybrid == OrganicaShowdown.HEART_PARASITE
		and other.fall(OrganicaShowdown.HEART, OrganicaShowdown.PLAYERS) == OrganicaShowdown.EXIT_A,
		"BOS-03 · le Cœur tue le Ver : Cœur parasitaire, puis sortie A")
	t.check(OrganicaShowdown.hybrid_scale() == Vector2(1.35, 1.20), "BOS-03 · absorption : +35 % de PV, +20 % de dégâts")
	# Relecture du 08/12 : les deux boss s'entretuent au même moment. Le résultat ne dépend pas
	# de l'ordre des annonces : sortie C, sans absorption, dans les deux ordres.
	var results: Array[String] = []
	for first: StringName in [OrganicaShowdown.HEART, OrganicaShowdown.WORM]:
		var second: StringName = OrganicaShowdown.WORM if first == OrganicaShowdown.HEART else OrganicaShowdown.HEART
		var both := OrganicaShowdown.begin(_worm(OrganicaWorm.FIGHTING))
		both.fall(first, second)
		both.fall(second, first)
		both.tick(0.0)
		results.append("%s/%s" % [both.exit, both.hybrid])
	t.check(results[0] == results[1] and results[0] == "C/",
		"BOS-03 · deux boss qui s'entretuent au même pas : sortie C dans les deux ordres (%s)" % [results])


func _test_players_first(t: Node) -> void:
	# Les joueurs tuent le Ver ; le Cœur tente l'absorption et la mène à bout.
	var fight := OrganicaShowdown.begin(_worm(OrganicaWorm.FIGHTING))
	fight.fall(OrganicaShowdown.WORM, OrganicaShowdown.PLAYERS)
	var started: bool = fight.absorbing == OrganicaShowdown.HEART and fight.hybrid == &""
	fight.hit_absorber(OrganicaShowdown.INTERRUPT_DAMAGE - 1)
	fight.tick(OrganicaShowdown.ABSORB_WINDOW + 0.1)
	t.check(started and fight.hybrid == OrganicaShowdown.HEART_PARASITE and fight.absorbing == &""
		and fight.fall(OrganicaShowdown.HEART, OrganicaShowdown.PLAYERS) == OrganicaShowdown.EXIT_A,
		"BOS-03 · absorption non interrompue en 3 s : Cœur parasitaire, puis sortie A")
	# Les joueurs interrompent l'absorption puis battent le survivant : sortie C.
	var stopped := OrganicaShowdown.begin(_worm(OrganicaWorm.FIGHTING))
	stopped.fall(OrganicaShowdown.HEART, OrganicaShowdown.PLAYERS)
	var interrupted: bool = stopped.hit_absorber(OrganicaShowdown.INTERRUPT_DAMAGE)
	stopped.tick(10.0)
	t.check(interrupted and stopped.hybrid == &""
		and stopped.fall(OrganicaShowdown.WORM, OrganicaShowdown.PLAYERS) == OrganicaShowdown.EXIT_C,
		"BOS-04 · absorption interrompue, les deux vaincus : sortie C")
	# Une sortie, une seule : rien ne change après la fin.
	var exits: Array[StringName] = []
	stopped.resolved.connect(func(value: StringName) -> void: exits.append(value))
	stopped.fall(OrganicaShowdown.HEART, OrganicaShowdown.PLAYERS)
	stopped.fall_together()
	t.check(exits.is_empty() and stopped.exit == OrganicaShowdown.EXIT_C, "BOS-04 · jamais deux sorties")
	# Le survivant meurt pendant sa tentative : pas d'absorption, sortie C.
	var dies := OrganicaShowdown.begin(_worm(OrganicaWorm.FIGHTING))
	dies.fall(OrganicaShowdown.WORM, OrganicaShowdown.PLAYERS)
	dies.tick(1.0)
	t.check(dies.fall(OrganicaShowdown.HEART, OrganicaShowdown.PLAYERS) == OrganicaShowdown.EXIT_C and dies.hybrid == &"",
		"BOS-04 · le survivant tombe pendant l'absorption : sortie C, pas d'hybride")


func _test_together(t: Node) -> void:
	var fight := OrganicaShowdown.begin(_worm(OrganicaWorm.FIGHTING))
	var exits: Array[StringName] = []
	fight.resolved.connect(func(value: StringName) -> void: exits.append(value))
	fight.fall_together()
	fight.fall_together()
	t.check(exits.size() == 1 and exits[0] == OrganicaShowdown.EXIT_C and fight.hybrid == &"",
		"BOS-04 · chute simultanée : sortie C, une seule fois")


func _list(values: Array) -> Array[StringName]:
	var result: Array[StringName] = []
	result.assign(values)
	return result


## Les deux formes absorbées : plus de PV (sans soin complet), plus de dégâts, une seule fois.
func _test_hybrids(t: Node) -> void:
	var world: Node2D = t._make_world()
	var heart := OrganicaPrimordial.new()
	heart.configure_primordial(_list([&"blinde"]), _list([]), OrganicaHostility.AGONIE)
	heart.position = Vector2(200, 320)
	world.add_child(heart)
	heart.set_physics_process(false)
	var worm_state := OrganicaWorm.create(1, 3)
	worm_state.state = OrganicaWorm.FIGHTING
	var worm := OrganicaWormBoss.new()
	worm.configure_worm(worm_state)
	worm.position = Vector2(440, 320)
	world.add_child(worm)
	worm.set_physics_process(false)
	await t._frames(2)
	heart.health.hp = 1000
	var heart_max: int = heart.health.max_hp
	var sweep_before: int = heart.sweep.damage
	var first: bool = heart.become_parasite()
	t.check(first and not heart.become_parasite() and heart.boss_title() == "Cœur parasitaire"
		and heart.health.max_hp == int(round(heart_max * 1.35))
		and heart.health.hp == mini(heart.health.max_hp, 1000 + heart.health.max_hp - heart_max)
		and heart.sweep.damage == int(round(sweep_before * 1.2)) and heart.net_state().get("px", false) == true,
		"BOS-03 · Cœur parasitaire : +35 %% de PV max (sans soin complet), +20 %% de dégâts, une seule fois")
	var max_once: int = heart.health.max_hp
	OrganicaShowdown.empower(heart, [heart.sweep, heart.shoots])
	t.check(heart.health.max_hp == max_once, "BOS-03 · BUG-12 · une absorption annoncée deux fois ne renforce qu'une fois")
	worm.health.hp = 900
	worm_state.hp = 900
	var bite_before: int = worm.bite.damage
	t.check(worm.become_primordial() and not worm.become_primordial() and worm.boss_title() == "Ver primordial"
		and worm.bite.damage == int(round(bite_before * 1.2)) and worm.health.max_hp > OrganicaWorm.MAX_HP,
		"BOS-03 · Ver primordial : plus fort, une seule fois")
	# BUG-11 : sous sa forme primordiale, sa carapace détruite le rend toujours plus vulnérable.
	worm_state.part_hp[&"carapace"] = 0
	worm_state.materials.append(&"os_primordial")
	worm.health.invulnerable_time = 0.0
	var shell_before: int = worm.health.hp
	worm.receive_hit(DamageInfo.make(100, &"test"), null)
	t.check(shell_before - worm.health.hp == 120,
		"BOS-03 · BUG-11 · Ver primordial : la carapace détruite compte encore (+20 %%, %d PV perdus)" % (shell_before - worm.health.hp))
	# Combat final : sa mort termine le combat, sans fuite.
	var outcomes: Array[StringName] = []
	worm.fight_over.connect(func(outcome: StringName) -> void: outcomes.append(outcome))
	worm.health.hp = 5
	worm.health.invulnerable_time = 0.0
	worm.phase = Enemy.Phase.IDLE
	worm.receive_hit(DamageInfo.make(50, &"test"), null)
	t.check(outcomes.size() == 1 and outcomes[0] == &"mort", "BOS-03 · le Ver primordial vaincu meurt (pas de fuite) (%s)" % [outcomes])
	t.check(worm.phase == Enemy.Phase.DEAD and worm_state.state == OrganicaWorm.DEAD,
		"BOS-03 · le Ver primordial vaincu est mort pour de bon, dans le combat et dans l'expédition")
	# BUG-10 : un coup qui vide la barre du Ver pendant un combat intermédiaire le fait seulement se retirer.
	var fresh := OrganicaWorm.create(1, 3)
	fresh.state = OrganicaWorm.FIGHTING
	var middle := OrganicaWormBoss.new()
	middle.configure_worm(fresh)
	middle.position = Vector2(440, 320)
	world.add_child(middle)
	middle.set_physics_process(false)
	await t._frames(2)
	var ends: Array[StringName] = []
	middle.fight_over.connect(func(outcome: StringName) -> void: ends.append(outcome))
	middle.receive_hit(DamageInfo.make(5000, &"test"), null)
	t.check(ends.size() == 1 and ends[0] == &"retraite" and middle.phase != Enemy.Phase.DEAD
		and fresh.hp == 750 and middle.health.hp == 750 and fresh.state == OrganicaWorm.AWAKE,
		"VER-02 · BUG-10 · un coup énorme au 1er combat : retraite à 750 PV, le Ver ne meurt pas (%s, %d PV)" % [ends, fresh.hp])
	await t._cleanup(world)
