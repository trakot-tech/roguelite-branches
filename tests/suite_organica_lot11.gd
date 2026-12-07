extends RefCounted
## Lot 11 d'Organica, 1re tranche : règles du Ver originel (récit H-12).


func run(t: Node) -> void:
	_test_presence(t)
	_test_wake(t)
	_test_fights(t)
	_test_parts(t)
	_test_save(t)


func _test_presence(t: Node) -> void:
	var present: int = 0
	for run_seed: int in range(1, 1001):
		if OrganicaWorm.is_present(run_seed):
			present += 1
	t.check(present >= 450 and present <= 550, "VER-01 · présent environ une fois sur deux (%d sur 1 000)" % present)
	t.check(OrganicaWorm.create(1, 2) == null and OrganicaWorm.create(1, 6) == null,
		"VER-01 · refus d'un nombre de cœurs hors 3 à 5")


func _present_worm(hearts: int) -> OrganicaWorm:
	for run_seed: int in range(1, 100):
		if OrganicaWorm.is_present(run_seed):
			return OrganicaWorm.create(run_seed, hearts)
	return null


func _test_wake(t: Node) -> void:
	var absent: OrganicaWorm
	for run_seed: int in range(1, 100):
		if not OrganicaWorm.is_present(run_seed):
			absent = OrganicaWorm.create(run_seed, 3)
			break
	t.check(absent != null and absent.state == OrganicaWorm.ABSENT and not absent.wake(true),
		"VER-01 · un Ver absent ne se réveille jamais")
	var worm := _present_worm(3)
	t.check(worm.state == OrganicaWorm.DORMANT and not worm.engage() and not worm.wake(false)
		and worm.take_damage(50) == &"" and worm.hp == OrganicaWorm.MAX_HP,
		"VER-01 · endormi : rien ne le réveille sauf un coup volontaire, et il ne prend aucun dégât")
	t.check(worm.wake(true) and worm.state == OrganicaWorm.AWAKE and not worm.wake(true),
		"VER-01 · un coup volontaire le réveille, une seule fois")


func _test_fights(t: Node) -> void:
	for hearts: int in [3, 4, 5]:
		var worm := _present_worm(hearts)
		worm.wake(true)
		var outcomes: Array[StringName] = []
		var hp_after: Array[int] = []
		while worm.engage():
			var outcome: StringName = &""
			while outcome == &"":
				outcome = worm.take_damage(40)
			outcomes.append(outcome)
			hp_after.append(worm.hp)
		var expected_fights: int = hearts - 1
		var retreats: int = outcomes.count(&"retraite")
		t.check(outcomes.size() == expected_fights and retreats == expected_fights - 1 and outcomes.back() == &"fuite"
			and worm.breach_open and worm.state == OrganicaWorm.FLED and not worm.engage(),
			"VER-02 · %d cœurs : %d combats, retraites puis fuite et brèche B, sans retour (%s)" % [hearts, expected_fights, outcomes])
		var dropping: bool = true
		for index: int in range(1, hp_after.size()):
			dropping = dropping and hp_after[index] < hp_after[index - 1]
		t.check(dropping, "VER-02 · %d cœurs : ses PV ne remontent jamais entre deux combats (%s)" % [hearts, hp_after])
	var last := _present_worm(3)
	last.wake(true)
	last.engage()
	last.hp = 10
	last.fights_done = 1
	t.check(last.take_damage(20, &"", true) == &"mort" and not last.breach_open,
		"VER-02 · vaincu après l'arrivée du Cœur primordial : il meurt au lieu de fuir")


func _test_parts(t: Node) -> void:
	var worm := _present_worm(5)
	worm.wake(true)
	worm.engage()
	var part_hp: int = OrganicaWorm.part_max_hp()
	worm.take_damage(part_hp - 1, &"machoire")
	var intact: bool = not worm.part_broken(&"machoire") and worm.materials.is_empty()
	worm.take_damage(5, &"machoire")
	t.check(intact and worm.part_broken(&"machoire") and worm.materials.size() == 1 and worm.materials[0] == &"croc_ancestral"
		and worm.hp == OrganicaWorm.MAX_HP - part_hp - 4,
		"VER-04 · la mâchoire cède à ses propres PV, donne son matériau une fois, et blesse aussi le Ver")
	worm.take_damage(30, &"machoire")
	t.check(worm.materials.size() == 1, "VER-04 · pas de second matériau pour une partie déjà détruite")


func _test_save(t: Node) -> void:
	var worm := _present_worm(4)
	worm.wake(true)
	worm.engage()
	worm.take_damage(OrganicaWorm.part_max_hp(), &"queue")
	var copy := OrganicaWorm.from_dict(worm.to_dict())
	t.check(copy != null and copy.to_dict() == worm.to_dict(), "VER-02 · sauvegarde relue à l'identique (blessures comprises)")
	var forged: Dictionary = worm.to_dict()
	forged["breach"] = true
	var sleeping := OrganicaWorm.create(2, 3).to_dict()
	sleeping["hp"] = 100
	var twice: Dictionary = worm.to_dict()
	twice["materials"] = [&"vertebre_titanesque", &"vertebre_titanesque"]
	t.check(OrganicaWorm.from_dict(forged) == null and OrganicaWorm.from_dict(sleeping) == null
		and OrganicaWorm.from_dict(twice) == null and OrganicaWorm.from_dict({}) == null,
		"VER-02 · refus d'une sauvegarde impossible (brèche sans fuite, Ver endormi blessé, matériau en double)")
