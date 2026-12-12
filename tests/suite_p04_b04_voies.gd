extends RefCounted
## P04 · B04 (essai, interrupteurs SabreurKit.pilot_p04 + pilot_b04) : T juste après CCC devient le finisseur
## F4 (lourde du jeu, préparée en 12 images, qui clôt le combo), mais seulement si une voie du Sabreur
## est active. Sans voie, ou avec la voie d'un autre héros, T reste une lourde libre (jeu de l'essai B02).

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const FAUCHEUSE: HeroData = preload("res://data/heroes/faucheuse.tres")
const DRIVER := preload("res://tests/p04_combat_driver.gd")


func run(t: Node) -> void:
	var p04: bool = SabreurKit.pilot_p04
	var b04: bool = SabreurKit.pilot_b04
	SabreurKit.pilot_p04 = true
	SabreurKit.pilot_b04 = false
	var off: Dictionary = await _play(t, "CCCT", &"duelliste")
	SabreurKit.pilot_b04 = true
	var none: Dictionary = await _play(t, "CCCT", &"")
	var other: Dictionary = await _play(t, "CCCT", &"pyromancien")
	var f4: Dictionary = await _play(t, "CCCT", &"duelliste")
	var ccc_c: Dictionary = await _play(t, "CCCC", &"duelliste")
	var ctt: Dictionary = await _play(t, "CTT", &"duelliste")
	SabreurKit.pilot_p04 = p04
	SabreurKit.pilot_b04 = b04

	var free_delay: int = _delay(off)
	t.check(_ids(off) == ["sabreur_slash", "sabreur_slash", "sabreur_slash", "sabreur_heavy"] and _delay(none) == free_delay
		and _delay(other) == free_delay,
		"B04 · sans l'interrupteur, sans voie ou avec la voie d'un autre héros : T après CCC reste la lourde libre (%d images)" % free_delay)
	t.check(_ids(f4) == _ids(off) and _amounts(f4) == _amounts(off),
		"B04 · F4 : mêmes coups et mêmes dégâts que la lourde du jeu, aucun effet ajouté %s" % [_amounts(f4)])
	t.check(_delay(f4) >= 12 and _delay(f4) <= 13,
		"B04 · F4 : le coup part 12 images après l'appui (±1) (%d, lourde libre : %d)" % [_delay(f4), free_delay])
	t.check(_amounts(ccc_c) == [8, 9, 10, 16] and _amounts(ctt) == [8, 20, 20],
		"B04 · avec une voie, CCCC et CTT restent ceux de l'essai B02 %s %s" % [_amounts(ccc_c), _amounts(ctt)])
	await _faucheuse(t)


## Même règle pour la Faucheuse : la voie « moissonneuse » du jeu (« moissonneuse_ecarlate » dans le pack).
func _faucheuse(t: Node) -> void:
	var p04: bool = FaucheuseKit.pilot_p04
	var b04: bool = FaucheuseKit.pilot_b04
	FaucheuseKit.pilot_p04 = true
	FaucheuseKit.pilot_b04 = false
	var off: Dictionary = await _play(t, "CCCT", &"moissonneuse", FAUCHEUSE)
	FaucheuseKit.pilot_b04 = true
	var none: Dictionary = await _play(t, "CCCT", &"", FAUCHEUSE)
	var other: Dictionary = await _play(t, "CCCT", &"duelliste", FAUCHEUSE)
	var f4: Dictionary = await _play(t, "CCCT", &"moissonneuse", FAUCHEUSE)
	FaucheuseKit.pilot_p04 = p04
	FaucheuseKit.pilot_b04 = b04
	var free_delay: int = _delay(off)
	t.check(_ids(off).size() == 4 and _ids(off)[3] == "faucheuse_guillotine" and _delay(none) == free_delay and _delay(other) == free_delay,
		"B04 · Faucheuse sans l'interrupteur, sans voie ou avec la voie d'un autre héros : Guillotine libre (%d images)" % free_delay)
	t.check(_ids(f4) == _ids(off) and _amounts(f4) == _amounts(off),
		"B04 · Faucheuse F4 : mêmes coups et mêmes dégâts que la Guillotine du jeu %s" % [_amounts(f4)])
	t.check(_delay(f4) >= 12 and _delay(f4) <= 13,
		"B04 · Faucheuse F4 : le coup part 12 images après l'appui (±1) (%d, libre : %d)" % [_delay(f4), free_delay])


func _play(t: Node, sequence: String, path: StringName, data: HeroData = SABREUR) -> Dictionary:
	var trace: Dictionary = await DRIVER.play(t, data, sequence, func(h: Hero) -> void:
		if path != &"":
			h.progress_summary["path"] = path)
	print("B04TRACE ", data.hero_id, " ", sequence, " voie=", path, " ", JSON.stringify(trace["hits"]))
	return trace


## Images entre le dernier appui et la dernière touche.
func _delay(trace: Dictionary) -> int:
	var hits: Array = trace["hits"]
	var presses: Array = trace["presses"]
	if hits.is_empty() or presses.is_empty():
		return -1
	return int(hits.back()[0]) - int(presses.back()[0])


func _ids(trace: Dictionary) -> Array:
	return (trace["hits"] as Array).map(func(h: Array) -> String: return String(h[2]))


func _amounts(trace: Dictionary) -> Array:
	return (trace["hits"] as Array).map(func(h: Array) -> int: return int(h[1]))
