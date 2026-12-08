extends RefCounted
## Lot 16 d'Organica, 1re tranche : règles de la Chambre des Jumeaux (récit H-15).


func run(t: Node) -> void:
	_test_presence(t)
	_test_trials(t)
	_test_brothers(t)
	_test_disconnect(t)


func _present_seed() -> int:
	for run_seed: int in range(1, 200):
		if OrganicaTwins.is_present(run_seed, 2):
			return run_seed
	return -1


func _test_presence(t: Node) -> void:
	var present: int = 0
	var solo: int = 0
	for run_seed: int in range(1, 1001):
		if OrganicaTwins.is_present(run_seed, 2):
			present += 1
		if OrganicaTwins.is_present(run_seed, 1):
			solo += 1
	t.check(present >= 250 and present <= 350 and solo == 0,
		"COOP-03 · présente dans environ 30 %% des parties à 2 (%d sur 1 000), jamais en solo" % present)
	var sizes: Dictionary = {}
	var duplicates: bool = false
	for run_seed: int in range(1, 400):
		var chamber := OrganicaTwins.create(run_seed, 2)
		if chamber == null:
			continue
		sizes[chamber.room_count] = true
		var seen: Array[StringName] = []
		for trial: StringName in chamber.trials:
			duplicates = duplicates or seen.has(trial)
			seen.append(trial)
		duplicates = duplicates or chamber.trials.size() != chamber.room_count - 1
	t.check(sizes.has(3) and sizes.has(4) and sizes.has(5) and sizes.size() == 3 and not duplicates,
		"COOP-03 · 3 à 5 salles, une épreuve différente par salle avant les Frères")


func _test_trials(t: Node) -> void:
	t.check(OrganicaTwins.together(10.0, 10.4, 1, 2) and not OrganicaTwins.together(10.0, 10.6, 1, 2)
		and not OrganicaTwins.together(10.0, 10.0, 1, 1),
		"COOP-03 · deux leviers « en même temps » : deux joueurs, moins de 0,5 s d'écart")
	var chamber := OrganicaTwins.create(_present_seed(), 2)
	var closed_before: bool = not chamber.brothers_open() and not chamber.brother_falls(OrganicaTwins.MELEE)
	while chamber.clear_trial():
		pass
	t.check(closed_before and chamber.brothers_open() and chamber.cleared_trials == chamber.trials.size(),
		"COOP-03 · les Frères attendent que toutes les épreuves soient réussies")


func _test_brothers(t: Node) -> void:
	var chamber := OrganicaTwins.create(_present_seed(), 2)
	while chamber.clear_trial():
		pass
	var revived: Array[StringName] = []
	chamber.brother_revived.connect(func(which: StringName) -> void: revived.append(which))
	chamber.brother_falls(OrganicaTwins.MELEE)
	chamber.tick(OrganicaTwins.BROTHER_WINDOW + 0.1)
	var too_slow: bool = revived.size() == 1 and revived[0] == OrganicaTwins.MELEE and not chamber.defeated
	chamber.brother_falls(OrganicaTwins.RANGED)
	chamber.tick(2.0)
	var same_twice: bool = not chamber.brother_falls(OrganicaTwins.RANGED)
	var won: bool = chamber.brother_falls(OrganicaTwins.MELEE)
	var claimed: int = chamber.claim_chests()
	t.check(claimed == 2 and chamber.claim_chests() == 0 and chamber.reward_chests() == 2,
		"JUM-02 · BUG-14 · les 2 coffres ne sont donnés qu'une fois")
	t.check(too_slow and same_twice and won and chamber.defeated and chamber.reward_chests() == 2,
		"COOP-03 · un frère tombé trop tôt se relève ; les deux dans les 5 s : victoire et 2 coffres")


func _test_disconnect(t: Node) -> void:
	var chamber := OrganicaTwins.create(_present_seed(), 2)
	var opened: Array[bool] = []
	chamber.emergency_exit_opened.connect(func() -> void: opened.append(true))
	chamber.clear_trial()
	t.check(chamber.partner_lost() and opened.size() == 1 and not chamber.clear_trial()
		and not chamber.brothers_open() and not chamber.partner_lost() and chamber.reward_chests() == 0,
		"COOP-03 · déconnexion : sortie de secours, Chambre fermée, jamais un joueur seul face aux épreuves")
