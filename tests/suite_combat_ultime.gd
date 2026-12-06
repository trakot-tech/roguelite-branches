extends RefCounted

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const FAUCHEUSE: HeroData = preload("res://data/heroes/faucheuse.tres")


class RefusingKit extends SabreurKit:
	func ultimate(_hero: Hero) -> bool:
		return false


func run(t: Node) -> void:
	await _check_equipment(t)
	await _check_activation(t)
	await _check_emitted_stars(t)


func _check_equipment(t: Node) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, SABREUR)
	var defaults: Array[HeroData] = [SABREUR, MAGE, FAUCHEUSE]
	var expected: Array[StringName] = [&"tempete_de_lames", &"pluie_d_etoiles", &"legion_spectrale"]
	for i: int in defaults.size():
		var old_data: HeroData = defaults[i].duplicate() as HeroData
		old_data.ultimate_id = &""
		hero.apply_data(old_data)
		t.check(hero.ultimate_id == expected[i] and defaults[i].ultimate_id == expected[i],
			"Ultime : anciennes données et ressource actuelle équipent %s" % expected[i])
		old_data.ultimate_id = expected[(i + 1) % expected.size()]
		hero.apply_data(old_data)
		t.check(hero.ultimate_id == expected[i], "Ultime : identifiant d'un autre héros rejeté")
		hero.ultimate_id = &"inconnu"
		t.check(hero.ultimate_id == expected[i], "Ultime : identifiant inconnu rejeté")
	await t._cleanup(world)


func _check_activation(t: Node) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, SABREUR)
	var dummy: TrainingDummy = t._spawn_dummy(world, 125.0)
	var events: Array[StringName] = []
	hero.progress_stat.connect(func(id: StringName) -> void: events.append(id))
	await t._frames(5)

	# Décision [V] du 06/12 : environ 6 fantassins (60 PV) remplissent la jauge ; 6 donnent 96/100.
	for i: int in 6:
		hero.credit_ultimate_charge(60, true)
	t.check(is_equal_approx(hero.ultimate_charge, 96.0) and not hero.try_ultimate() and hero.ultimate_cd.is_ready(),
		"Ultime : six fantassins ne suffisent pas, même avec la recharge prête (%.1f)" % hero.ultimate_charge)
	hero.credit_ultimate_charge(60, true)
	hero.ultimate_cd.start(1.0)
	t.check(not hero.try_ultimate() and hero.ultimate_charge == Hero.ULTIMATE_CHARGE_MAX,
		"Ultime : jauge pleine conservée tant que la recharge court")
	hero.ultimate_cd.reset()

	hero.kit = RefusingKit.new()
	t.check(not hero.try_ultimate() and hero.ultimate_ready() and events.is_empty(),
		"Ultime : le refus du kit conserve la jauge et la recharge")
	hero.kit = SabreurKit.new()
	var clone: Hero = t._spawn_hero(world, SABREUR, 400.0)
	clone.predicted = true
	clone.progress_stat.connect(func(id: StringName) -> void: events.append(id))
	var auth: Array = hero.movement_state()
	var old_auth: Array = auth.slice(0, 33)
	clone.set_movement_state(old_auth)
	t.check(not clone.ultimate_ready(), "Ultime : ancien instantané sans seuil lu comme une jauge vide")
	clone.set_movement_state(auth)
	clone.predicting = true
	clone.replaying = true
	t.check(clone.try_ultimate() and clone.act == Hero.Act.ULTIMATE and not clone.ultimate_ready()
		and hero.ultimate_ready() and events.is_empty() and not clone.health.is_invulnerable(),
		"Ultime : le rejeu simule le verrou, sans toucher la jauge de l'hôte ni accorder d'effet ou de défi")
	clone.free()

	hero.intent.ultimate_pressed = true
	await t._frames(3)
	t.check(hero.act == Hero.Act.ULTIMATE and hero.ultimate_charge == 0.0
		and hero.ultimate_cd.remaining > 19.9 and events.count(&"ultimates") == 1,
		"Ultime : l'appui accepté dépense la jauge, déclenche 20 s et crédite un seul défi")
	hero.cancel_act()
	await t._frames(60)
	t.check(dummy.total_damage == 0 and hero.ultimate_charge == 0.0
		and not hero.ultimate_cd.is_ready() and events.count(&"ultimates") == 1,
		"Ultime : annuler avant la première lame supprime les coups sans remboursement")
	await t._cleanup(world)


func _check_emitted_stars(t: Node) -> void:
	var world: Node2D = t._make_world()
	var mage: Hero = t._spawn_hero(world, MAGE)
	var dummy: TrainingDummy = t._spawn_dummy(world, 100.0 + MageKit.MUZZLE.x + MageKit.STAR_REACH)
	var events: Array[StringName] = []
	mage.progress_stat.connect(func(id: StringName) -> void: events.append(id))
	await t._frames(5)
	mage.ultimate_charge = Hero.ULTIMATE_CHARGE_MAX
	mage.intent.ultimate_pressed = true
	await t._frames(3)
	t.check(dummy.total_damage == 0 and mage.ultimate_charge == 0.0, "Ultime : étoiles programmées dès l'appui")
	mage.intent.dodge_pressed = true
	await t._frames(2)
	t.check(mage.is_dodging(), "Ultime : l'esquive interrompt le verrou du Mage")
	await t._frames(80)
	t.check(dummy.total_damage == MageKit.STAR_DAMAGE * MageKit.STAR_OFFSETS.size()
		and events.count(&"ultimates") == 1,
		"Ultime : les étoiles déjà programmées touchent malgré l'esquive et gardent un seul crédit")
	await t._cleanup(world)
