extends RefCounted
## P04 · B04 (essai, interrupteurs SabreurKit.pilot_p04 + pilot_b04) : T juste après CCC devient le finisseur
## F4 (lourde du jeu, préparée en 10 images, qui clôt le combo), mais seulement si une voie du Sabreur
## est active. Sans voie, ou avec la voie d'un autre héros, T reste une lourde libre (jeu de l'essai B02).

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const TIMING := preload("res://scripts/heroes/p04_heavy_timing.gd")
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
		"B04 · F4 : mêmes coups et mêmes dégâts que la lourde du jeu, aucun effet de combat ajouté %s" % [_amounts(f4)])
	t.check(_delay(f4) == free_delay,
		"B04 · F4 : la touche arrive à la même image que la lourde libre (%d, lourde libre : %d)" % [_delay(f4), free_delay])
	t.check(_amounts(ccc_c) == [8, 9, 10, 16] and _amounts(ctt) == [8, 20, 20],
		"B04 · avec une voie, CCCC et CTT restent ceux de l'essai B02 %s %s" % [_amounts(ccc_c), _amounts(ctt)])
	await _faucheuse(t)
	await _b1_timing(t)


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
	t.check(_delay(f4) == free_delay,
		"B04 · Faucheuse F4 : la touche arrive à la même image que la lourde libre (%d, libre : %d)" % [_delay(f4), free_delay])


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

## Temps de l'acte, mesurés dans les pas exécutés (la physique compte son
## premier pas à l'image 1). Le mannequin est à portée des trois kits.
func _b1_timing(t: Node) -> void:
	var elapsed := 0.0
	for i: int in 11:
		elapsed += 1.0 / 60.0
	t.check(TIMING.elapsed_frames(elapsed) == 11 and TIMING.elapsed_frames(elapsed + 1.0 / 60.0) == 12,
		"B1 · onze pas ne font pas douze, douze pas donnent bien douze")
	var previous := [SabreurKit.pilot_p04, SabreurKit.pilot_b04, MageKit.pilot_p04, MageKit.pilot_b04,
		FaucheuseKit.pilot_p04, FaucheuseKit.pilot_b04]
	SabreurKit.pilot_p04 = true
	SabreurKit.pilot_b04 = true
	MageKit.pilot_p04 = true
	MageKit.pilot_b04 = true
	FaucheuseKit.pilot_p04 = true
	FaucheuseKit.pilot_b04 = true
	for sample: Array in [[SABREUR, &"duelliste", &"precision_cut"], [MAGE, &"pyromancien", &"beam_cast"],
			[FAUCHEUSE, &"moissonneuse", &"scythe_sweep"]]:
		var data: HeroData = sample[0]
		var free := await _b1_heavy(t, data, sample[1], false)
		var f4 := await _b1_heavy(t, data, sample[1], true)
		print("CB18B1 ", data.hero_id, " libre=", free, " f4=", f4)
		t.check(free[4] == 10 and f4[4] == 10 and free[2] == 20 and f4[2] == 20,
			"B1 · %s : départ exact à 10, liberté exacte après 20 pour les deux" % data.hero_id)
		# Le Mage fabrique un projectile à l'image 10. À cette distance, il
		# touche le mannequin dès son premier pas physique (image 11).
		var contact: int = 11 if data == MAGE else 10
		t.check(free[0] == contact and f4[0] == contact,
			"B1 · %s : même contact physique (image %d) pour les deux" % [data.hero_id, contact])
		t.check(free[1] > 0 and free[1] == f4[1] and free[3] != sample[2] and f4[3] == sample[2],
			"B1 · %s : dégâts identiques ; seule la pose existante distingue F4 dans la trace" % data.hero_id)
	SabreurKit.pilot_p04 = previous[0]
	SabreurKit.pilot_b04 = previous[1]
	MageKit.pilot_p04 = previous[2]
	MageKit.pilot_b04 = previous[3]
	FaucheuseKit.pilot_p04 = previous[4]
	FaucheuseKit.pilot_b04 = previous[5]


func _b1_heavy(t: Node, data: HeroData, path: StringName, combo: bool) -> Array:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, data)
	hero.progress_summary["path"] = path
	hero.facing = 1
	var dummy: TrainingDummy = t._spawn_dummy(world, hero.position.x + 19.0)
	await t._frames(5)
	if combo:
		for i: int in 3:
			for wait_frame: int in 90:
				if hero.act == Hero.Act.NONE and hero.state == Hero.State.NORMAL and hero.primary_cd.remaining <= 0.0:
					break
				await t._frames(1)
			hero.intent.attack_pressed = true
			hero.intent.attack_held = true
			await t._frames(1)
			hero.intent.attack_held = false
	for wait_frame: int in 90:
		if hero.act == Hero.Act.NONE and hero.state == Hero.State.NORMAL:
			break
		await t._frames(1)
	var hit := [-1, -1]
	var strike := [-1, &""]
	var start := Engine.get_physics_frames()
	dummy.health.damaged.connect(func(info: DamageInfo, _hp: int) -> void:
		if String(info.ability_id).contains("heavy") or info.ability_id == &"faucheuse_guillotine":
			hit.assign([Engine.get_physics_frames(), info.amount]))
	hero.gesture.connect(func(kind: StringName) -> void:
		if kind == &"heavy":
			strike.assign([Engine.get_physics_frames(), hero.kit.locked_pose]))
	hero.intent.heavy_pressed = true
	hero.intent.heavy_held = true
	await t._frames(1)
	hero.intent.heavy_held = false
	var free_at := -1
	for tick: int in 90:
		if strike[0] >= 0 and hero.act == Hero.Act.NONE and hero.state == Hero.State.NORMAL:
			free_at = Engine.get_physics_frames() - 1
			break
		await t._frames(1)
	await t._cleanup(world)
	return [hit[0] - start + 1, hit[1], free_at - strike[0], strike[1], strike[0] - start + 1]
