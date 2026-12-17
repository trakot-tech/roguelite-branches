extends RefCounted
## P04 · B03 : essai des enchaînements de la Faucheuse (interrupteur FaucheuseKit.pilot_p04),
## et contrôle du Mage : tenir l'attaque donne des tirs ordinaires, jamais un coup final caché.

const FAUCHEUSE: HeroData = preload("res://data/heroes/faucheuse.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const DRIVER := preload("res://tests/p04_combat_driver.gd")


func run(t: Node) -> void:
	await _test_faucheuse(t)
	await _test_mage_hold(t)


func _test_faucheuse(t: Node) -> void:
	var before: bool = FaucheuseKit.pilot_p04
	FaucheuseKit.pilot_p04 = false
	var native: Array = await _hits(t, "CCCC")
	t.check(native.size() == 4 and _finishers(native) == 1,
		"B03 · Faucheuse, interrupteur coupé : le combo actuel a quatre contacts %s" % [_amounts(native)])
	FaucheuseKit.pilot_p04 = true
	var cccc: Array = await _hits(t, "CCCC")
	t.check(cccc.size() == 4 and _finishers(cccc) == 1 and cccc.back()[3] == "finisher"
		and int(cccc[3][1]) > int(cccc[2][1]),
		"B03 · Faucheuse CCCC : 4 touches, coup final une seule fois et plus fort %s" % [_amounts(cccc)])
	var ctt: Array = await _hits(t, "CTT")
	t.check(ctt.size() == 3 and ctt[1][2] == "faucheuse_guillotine" and ctt[2][2] == "faucheuse_guillotine"
		and int(ctt[2][1]) >= int(ctt[1][1]),
		"B03 · Faucheuse CTT : deux Guillotines, la 2e au moins aussi forte (H3 à 2,0) %s" % [_amounts(ctt)])
	var ctc: Array = await _hits(t, "CTC")
	t.check(ctc.size() == 3 and _finishers(ctc) == 1,
		"B03 · Faucheuse CTC : le retour lié au coup final est conservé %s" % [_amounts(ctc)])
	var charged: Array = await _hits(t, "H")
	t.check(charged.size() >= 1 and charged[0][2] == "faucheuse_guillotine_chargee",
		"B03 · Faucheuse : la Guillotine chargée reste celle du jeu")
	FaucheuseKit.pilot_p04 = before


## B03-01 : maintenir l'attaque du Mage = tirs ordinaires (mage_bolt), aucun coup final.
func _test_mage_hold(t: Node) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, MAGE)
	await t._frames(5)
	hero.facing = 1
	var shots: Array[String] = []
	var seen: Dictionary = {}
	for frame: int in 60:
		hero.intent.attack_held = true
		hero.intent.attack_pressed = frame == 0
		await t.get_tree().physics_frame
		for child: Node in world.get_children():
			if child is Projectile and not seen.has(child.get_instance_id()):
				seen[child.get_instance_id()] = true
				shots.append("%s/%s" % [(child as Projectile).info.ability_id, (child as Projectile).info.tag])
	t.check(shots.size() >= 3 and shots.all(func(s: String) -> bool: return s.begins_with("mage_bolt/") and not s.ends_with("finisher")),
		"B03-01 · Mage : tenir l'attaque donne des tirs ordinaires, sans coup final caché (%d tirs)" % shots.size())
	await t._cleanup(world)


func _hits(t: Node, sequence: String) -> Array:
	var trace: Dictionary = await DRIVER.play(t, FAUCHEUSE, sequence)
	print("B03TRACE faucheuse ", sequence, " pilote=", FaucheuseKit.pilot_p04, " ", JSON.stringify(trace["hits"]))
	return trace["hits"]


func _amounts(hits: Array) -> Array:
	return hits.map(func(h: Array) -> int: return int(h[1]))


func _finishers(hits: Array) -> int:
	return hits.filter(func(h: Array) -> bool: return h[3] == "finisher").size()
