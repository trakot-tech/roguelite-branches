extends RefCounted

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const FAUCHEUSE: HeroData = preload("res://data/heroes/faucheuse.tres")


func run(t: Node) -> void:
	var world: Node2D = t._make_world()
	var first: Hero = t._spawn_hero(world, SABREUR)
	var second: Hero = t._spawn_hero(world, MAGE, 140.0)
	second.player_slot = 2
	var boss := Geolier.new()
	world.add_child(boss)
	boss.set_physics_process(false)

	var shot := Projectile.new()
	world.add_child(shot)
	var bolt := DamageInfo.from_player(2, 20, &"mage_bolt")
	var hp_before: int = boss.health.hp
	second.ultimate_cd.start(20.0)
	t.check(boss.receive_hit(bolt, shot) and hp_before - boss.health.hp == 12
		and first.ultimate_charge == 0 and second.ultimate_charge == 12.0 * Hero.ULTIMATE_CHARGE_PER_HP,
		"Jauge : le projectile crédite sa place pour les PV retirés après la garde, même en recharge")
	shot.free()

	var foe: Enemy = _spawn_target(world, 7)
	var slash := DamageInfo.from_player(1, 200, &"sabreur_slash")
	foe.health.grant_invulnerability(1.0)
	t.check(not foe.receive_hit(slash, first) and first.ultimate_charge == 0 and foe.health.hp == 7,
		"Jauge : une cible invulnérable refuse le coup et le crédit")
	foe.health.tick(1.0)
	t.check(foe.receive_hit(slash, first) and first.ultimate_charge == 7.0 * Hero.ULTIMATE_CHARGE_PER_HP + Hero.ULTIMATE_KILL_BONUS,
		"Jauge : le coup fatal rapporte les PV restants et la prime d'élimination")
	t.check(not foe.receive_hit(slash, first) and first.ultimate_charge == 7.0 * Hero.ULTIMATE_CHARGE_PER_HP + Hero.ULTIMATE_KILL_BONUS,
		"Jauge : une seconde tentative sur la même victime ne rapporte rien")

	var large_foe: Enemy = _spawn_target(world, 900)
	slash.amount = 900
	t.check(large_foe.receive_hit(slash, first) and first.ultimate_charge == Hero.ULTIMATE_CHARGE_MAX,
		"Jauge : les gains sont plafonnés")
	second.predicted = true
	var proxy_target: Enemy = _spawn_target(world, 10)
	t.check(proxy_target.receive_hit(bolt, null) and second.ultimate_charge == 12.0 * Hero.ULTIMATE_CHARGE_PER_HP,
		"Jauge : un héros prédit ne reçoit pas de crédit")
	await t._cleanup(world)
	await _excluded_hits(t)


func _excluded_hits(t: Node) -> void:
	var world: Node2D = t._make_world()
	var first: Hero = t._spawn_hero(world, SABREUR)
	var second: Hero = t._spawn_hero(world, MAGE, 140.0)
	second.player_slot = 2

	var burn := DamageInfo.from_player(1, 5, &"brulure")
	burn.derived = true
	var excluded: Array[DamageInfo] = [
		DamageInfo.make(5, &"hazard"),
		DamageInfo.from_player(1, 5, &"sabreur_ultimate"),
		DamageInfo.from_player(2, 5, &"mage_star"),
		DamageInfo.from_player(2, 5, &"mage_deflect"),
		DamageInfo.from_player(1, 5, &"esquive_offensive"),
		burn,
	]
	for hit: DamageInfo in excluded:
		var foe: Enemy = _spawn_target(world, 5)
		t.check(foe.receive_hit(hit, null) and foe.health.is_dead() and first.ultimate_charge == 0
			and second.ultimate_charge == 0,
			"Jauge : %s peut tuer sans créditer les PV ni l'élimination" % hit.ability_id)

	var dummy: TrainingDummy = t._spawn_dummy(world, 240.0)
	var slash := DamageInfo.from_player(1, 5, &"sabreur_slash")
	t.check(dummy.receive_hit(slash, first) and dummy.total_damage == 5 and first.ultimate_charge == 0,
		"Jauge : le mannequin encaisse sans charger l'ultime")
	dummy.make_guide_pantin(Vector2(50.0, 0.0))
	t.check(dummy.receive_hit(slash, first) and int(dummy.hits_by_slot.get(1, 0)) == 1
		and first.ultimate_charge == 0,
		"Jauge : le pantin compte le coup pour le guide seulement")

	second.free()
	var third: Hero = t._spawn_hero(world, FAUCHEUSE, 180.0)
	third.player_slot = 2
	var servant := DamageInfo.from_player(2, 5, &"servant_strike")
	servant.derived = true
	servant.tag = &"servant"
	var double := DamageInfo.from_player(2, 5, &"faucheuse_permutation")
	double.tag = &"double"
	var legion_hits: Array[DamageInfo] = [servant, double, DamageInfo.from_player(2, 5, &"faucheuse_devoreur")]
	for hit: DamageInfo in legion_hits:
		var foe: Enemy = _spawn_target(world, 5)
		t.check(foe.receive_hit(hit, null) and foe.health.is_dead() and third.ultimate_charge == 0,
			"Jauge : %s est exclu même sur un coup fatal" % hit.ability_id)

	var direct_target: Enemy = _spawn_target(world, 10)
	var reap := DamageInfo.from_player(2, 5, &"faucheuse_moisson")
	t.check(direct_target.receive_hit(reap, third) and third.ultimate_charge == 5.0 * Hero.ULTIMATE_CHARGE_PER_HP,
		"Jauge : la frappe directe de la Faucheuse est admissible")
	await t._cleanup(world)


func _spawn_target(world: Node2D, hp: int) -> Enemy:
	var foe := Enemy.new()
	foe.max_hp = hp
	var health := Health.new()
	health.name = "Health"
	foe.add_child(health)
	world.add_child(foe)
	foe.set_physics_process(false)
	return foe
