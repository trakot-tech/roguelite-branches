extends RefCounted
## Lot 13 d'Organica, 1re tranche : combat à trois et sorties A, B, C (récit H-13).


func run(t: Node) -> void:
	_test_alone(t)
	_test_boss_kills_boss(t)
	_test_players_first(t)
	_test_together(t)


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
	var after_worm_wins: bool = fight.hybrid == OrganicaShowdown.WORM_PRIMORDIAL and not fight.is_over()
	t.check(after_worm_wins and fight.fall(OrganicaShowdown.WORM, OrganicaShowdown.PLAYERS) == OrganicaShowdown.EXIT_B,
		"BOS-03 · le Ver tue le Cœur : Ver primordial, puis sortie B")
	var other := OrganicaShowdown.begin(_worm(OrganicaWorm.FIGHTING))
	other.fall(OrganicaShowdown.WORM, OrganicaShowdown.HEART)
	t.check(other.hybrid == OrganicaShowdown.HEART_PARASITE
		and other.fall(OrganicaShowdown.HEART, OrganicaShowdown.PLAYERS) == OrganicaShowdown.EXIT_A,
		"BOS-03 · le Cœur tue le Ver : Cœur parasitaire, puis sortie A")
	t.check(OrganicaShowdown.hybrid_scale() == Vector2(1.35, 1.20), "BOS-03 · absorption : +35 % de PV, +20 % de dégâts")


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
