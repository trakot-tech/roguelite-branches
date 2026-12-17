extends RefCounted
## P04 · B02 : essai des enchaînements du Sabreur de base (interrupteur SabreurKit.pilot_p04).
## Appuis réels image par image (60 images/s) sur un mannequin ; on compte les touches reçues.
## Recette B02-01, 02, 03 (charge neutre), 04 (CTC), 05 (CCCT), 06 (reprise après pause), et repli : interrupteur coupé = jeu actuel.

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const DRIVER := preload("res://tests/p04_combat_driver.gd")


func run(t: Node) -> void:
	var before: bool = SabreurKit.pilot_p04
	SabreurKit.pilot_p04 = false
	var poses: Array = [1, 2, 3, 0].map(func(s: int) -> StringName: return HeroArt._combo_anim(s, true, 3))
	var native_poses: Array = [1, 2, 0].map(func(s: int) -> StringName: return HeroArt._combo_anim(s, false, 3))
	t.check(poses == [&"attack_1", &"attack_2", &"attack_1", &"attack_3"] and native_poses == [&"attack_1", &"attack_2", &"attack_3"],
		"B02 · poses du combo : en essai, le 4e coup montre la pose du coup final (avant : celle du 1er) %s" % [poses])
	var native: Array = await _play(t, "CCCC")
	t.check(_amounts(native) == [8, 9, 5, 5, 5, 5, 6] and _finishers(native) == 1,
		"B02 · interrupteur coupé : le combo actuel a 7 contacts en 1+1+2+3 %s" % [_amounts(native)])
	SabreurKit.pilot_p04 = true
	var cccc: Array = await _play(t, "CCCC")
	t.check(_amounts(cccc) == [8, 9, 10, 16] and _finishers(cccc) == 1 and _last_tag(cccc) == "finisher",
		"B02-01 · CCCC : 4 touches distinctes (8, 9, 10, 16), coup final une seule fois %s" % [_amounts(cccc)])
	var ctt: Array = await _play(t, "CTT")
	t.check(_amounts(ctt) == [8, 20, 20] and _ids(ctt) == ["sabreur_slash", "sabreur_heavy", "sabreur_heavy"],
		"B02-02 · CTT : 3 touches, deux lourdes, aucune en double %s" % [_amounts(ctt)])
	t.check(_gap(ctt, 1, 2) >= _gap(cccc, 1, 2),
		"B02-02 · CTT : H3 prend plus de temps que le 3e léger (%d contre %d images)" % [_gap(ctt, 1, 2), _gap(cccc, 1, 2)])
	var neutral: Array = await _play(t, "T")
	var charged: Array = await _play(t, "H")
	t.check(_amounts(neutral) == [20] and _amounts(charged) == [38] and _ids(charged) == ["sabreur_charged"],
		"B02-03 · T seul : lourde normale (20) ; T maintenu : charge du jeu conservée (38)")
	var ch: Array = await _play(t, "CH")
	t.check(_amounts(ch) == [8, 38],
		"B02-03 · C puis T maintenu : la charge liée reste possible %s" % [_amounts(ch)])
	var ctc: Array = await _play(t, "CTC")
	t.check(_amounts(ctc) == [8, 20, 16] and _finishers(ctc) == 1,
		"B02-04 · CTC : le retour lié au coup final est conservé %s" % [_amounts(ctc)])
	var ccct: Array = await _play(t, "CCCTC")
	t.check(_amounts(ccct) == [8, 9, 10, 20, 8],
		"B02-05 · CCCT : lourde libre, puis C repart du 1er coup (pas de coup final) %s" % [_amounts(ccct)])
	var paused: Array = await _play(t, "CC_C")
	t.check(_amounts(paused) == [8, 9, 8],
		"B02-06 · après une pause, le combo repart du 1er coup %s" % [_amounts(paused)])
	await _test_windup(t)
	SabreurKit.pilot_p04 = before


## [D] 10/12 (Conseil) : essai séparé pilot_windup — préparation courte avant l'impact du coup léger.
func _test_windup(t: Node) -> void:
	var before: bool = SabreurKit.pilot_windup
	SabreurKit.pilot_windup = false
	var quick: Array = await _play(t, "C")
	SabreurKit.pilot_windup = true
	var slow: Array = await _play(t, "C")
	var cccc: Array = await _play(t, "CCC")
	t.check(quick.size() == 1 and slow.size() == 1 and int(slow[0][0]) - int(quick[0][0]) == 2,
		"Préparation : le 1er coup touche 2 images plus tard (%s contre %s)" % [slow, quick])
	t.check(_amounts(cccc) == [8, 9, 10],
		"Préparation : les dégâts du combo ne changent pas %s" % [_amounts(cccc)])
	# Esquive pendant la préparation : pas de dégâts.
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, SABREUR)
	var dummy: TrainingDummy = t._spawn_dummy(world, hero.position.x + 34.0)
	await t._frames(5)
	hero.facing = 1
	var hits: Array = []
	dummy.health.damaged.connect(func(info: DamageInfo, _hp: int) -> void: hits.append(info.amount))
	await t.get_tree().physics_frame
	hero.intent.attack_pressed = true
	await t.get_tree().physics_frame
	hero.intent.dodge_pressed = true
	await t._frames(20)
	t.check(hits.is_empty() and hero.dodge_cd.remaining > 0.0,
		"Préparation : une esquive avant l'impact annule le coup, sans dégâts")
	await t._cleanup(world)
	SabreurKit.pilot_windup = before


## Joue une séquence et renvoie les touches : [image, dégâts, attaque, étiquette].
func _play(t: Node, sequence: String) -> Array:
	var trace: Dictionary = await DRIVER.play(t, SABREUR, sequence)
	print("B02TRACE ", sequence, " pilote=", SabreurKit.pilot_p04, " ", JSON.stringify(trace))
	return trace["hits"]


func _amounts(hits: Array) -> Array:
	return hits.map(func(h: Array) -> int: return int(h[1]))


func _ids(hits: Array) -> Array:
	return hits.map(func(h: Array) -> String: return h[2])


func _finishers(hits: Array) -> int:
	return hits.filter(func(h: Array) -> bool: return h[3] == "finisher").size()


func _last_tag(hits: Array) -> String:
	return hits.back()[3] if not hits.is_empty() else ""


func _gap(hits: Array, a: int, b: int) -> int:
	return int(hits[b][0]) - int(hits[a][0]) if hits.size() > maxi(a, b) else -1
