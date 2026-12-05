extends RefCounted

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const FAUCHEUSE: HeroData = preload("res://data/heroes/faucheuse.tres")
const GRUNT_SCENE: PackedScene = preload("res://scenes/enemies/grunt.tscn")
const STEP: float = 1.0 / 60.0

var t: Node


func run(runner: Node) -> void:
	t = runner
	await _sabreur()
	await _mage()
	await _faucheuse(false, 0)
	await _faucheuse(true, 0)
	await _faucheuse(true, 3)


func _enemy(world: Node2D) -> Enemy:
	var enemy: Enemy = GRUNT_SCENE.instantiate()
	enemy.position = Vector2(700.0, 320.0)
	world.add_child(enemy)
	enemy.set_physics_process(false)
	return enemy


func _impact(hero: Hero, enemy: Enemy) -> void:
	hero.receive_hit(DamageInfo.make(10, &"grunt_strike"), enemy)


func _finish_dodge(hero: Hero) -> void:
	for frame: int in ceili(hero.data.dodge_duration / STEP) + 1:
		hero.step(STEP)


func _sabreur() -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, SABREUR)
	var replica: Hero = t._spawn_hero(world, SABREUR, 400.0)
	var enemy := _enemy(world)
	await t._frames(5)
	var lookup := func(_id: StringName) -> HeroData: return SABREUR

	t.check(hero.try_dodge() and hero.riposte_time == 0.0, "Bonus Sabreur : le dash seul ne prépare pas de contre")
	var cooldown: float = hero.dodge_cd.remaining
	_impact(hero, enemy)
	t.check(hero.perfect_dodges == 1 and hero.riposte_time > 0.0
		and hero.dodge_cd.remaining == cooldown, "Bonus Sabreur : contre prêt sans changer la recharge du dash")
	replica.apply_net_state(hero.net_state(), lookup)
	t.check(replica.riposte_time > 0.0, "Bonus Sabreur : le témoin de contre est visible sur la réplique")
	hero.step(STEP)
	var window: float = hero.riposte_time
	_impact(hero, enemy)
	t.check(hero.perfect_dodges == 1 and hero.riposte_time == window,
		"Bonus Sabreur : un second impact ne renouvelle pas la fenêtre")
	_finish_dodge(hero)
	t.check(hero.try_primary() and hero.riposte_time == 0.0, "Bonus Sabreur : le léger consomme le contre")
	replica.apply_net_state(hero.net_state(), lookup)
	t.check(replica.riposte_time == 0.0, "Bonus Sabreur : le témoin disparaît à la consommation")

	await t._frames(60)
	hero.dodge_cd.reset()
	t.check(hero.try_dodge(), "Bonus Sabreur : nouvelle esquive disponible")
	_impact(hero, enemy)
	t.check(hero.riposte_time > 0.0, "Bonus Sabreur : nouvelle fenêtre obtenue")
	await t._frames(60)
	t.check(hero.riposte_time == 0.0 and hero.perfect_dodges == 2, "Bonus Sabreur : le contre non utilisé expire")
	await t._cleanup(world)


func _mage() -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, MAGE)
	var enemy := _enemy(world)
	await t._frames(5)
	var kit := hero.kit as MageKit

	hero.player_slot = Hero.GUEST_SLOT_ID
	hero.predicted = true
	var before: Array = hero.movement_state()
	t.check(hero.try_dodge(), "Bonus Mage : essai d’esquive prédite")
	_impact(hero, enemy)
	t.check(hero.perfect_dodges == 0 and not kit.link_state().has("perfect_dodge"),
		"Bonus Mage : l’invité ne s’attribue pas le bonus")
	hero.set_movement_state(before)
	hero.health.invulnerable_time = 0.0
	hero.predicted = false

	t.check(hero.try_dodge(), "Bonus Mage : l’hôte lance le dash du héros invité")
	_impact(hero, enemy)
	hero.step(STEP)
	var links: Dictionary = kit.link_state()
	_impact(hero, enemy)
	t.check(hero.perfect_dodges == 1 and kit.link_state() == links,
		"Bonus Mage : un second impact ne renouvelle pas le bonus")
	_finish_dodge(hero)
	var snapshot: Array = hero.movement_state()
	kit.restore_links({})
	hero.primary_cd.start(0.08)
	t.check(not hero.try_primary(), "Bonus Mage : la recharge normale bloque encore le trait")
	hero.set_movement_state(snapshot)
	hero.primary_cd.start(0.12)
	t.check(not hero.try_primary(), "Bonus Mage : le trait attend les 100 dernières ms")
	hero.primary_cd.start(0.08)
	t.check(hero.try_primary() and not kit.link_state().has("perfect_dodge")
		and is_equal_approx(hero.primary_cd.remaining, MageKit.PROJ_COOLDOWN),
		"Bonus Mage : le trait part plus tôt une fois et relance sa recharge normale")

	await t._frames(60)
	hero.dodge_cd.reset()
	t.check(hero.try_dodge(), "Bonus Mage : nouvelle esquive disponible")
	_impact(hero, enemy)
	t.check(kit.link_state().has("perfect_dodge"), "Bonus Mage : nouvelle avance obtenue")
	await t._frames(32)
	hero.primary_cd.start(0.08)
	t.check(not kit.link_state().has("perfect_dodge") and not hero.try_primary(),
		"Bonus Mage : l’avance non utilisée expire")
	await t._cleanup(world)


func _faucheuse(expedition: bool, rank: int) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, FAUCHEUSE)
	var enemy := _enemy(world)
	await t._frames(5)
	hero.mastery_active = expedition
	if rank > 0:
		var nodes: Array = []
		for node: Dictionary in ProgressDefs.TREES[&"faucheuse"]:
			if node["path"] == &"revenante" and int(node["rank"]) <= rank:
				nodes.append(node["id"])
		hero.progress_summary = {"nodes": nodes, "path": &"revenante", "weapon": 0}
	var kit := hero.kit as FaucheuseKit
	kit.gauge.add(98.0)
	t.check(hero.try_dodge(), "Bonus Faucheuse : dash disponible")
	_impact(hero, enemy)
	_impact(hero, enemy)
	t.check(hero.perfect_dodges == 1, "Bonus Faucheuse : une seule parfaite sur deux impacts")
	var souls: float = 100.0 if expedition else 98.0
	t.check(is_equal_approx(kit.gauge.value, souls) and kit.gauge.awakened == expedition,
		"Bonus Faucheuse : le gain d’expédition respecte le plafond et l’Éveil")

	await t._frames(60)
	kit.gauge.reset()
	hero.dodge_cd.reset()
	t.check(hero.try_dodge(), "Bonus Faucheuse : nouvelle esquive disponible")
	_impact(hero, enemy)
	_impact(hero, enemy)
	var gain: float = 0.0
	if expedition:
		gain = 4.0 if rank > 0 else SoulGauge.GAIN_PERFECT_DODGE
	t.check(is_equal_approx(kit.gauge.value, gain),
		"Bonus Faucheuse : %.0f âme(s), sans double attribution" % gain)
	await t._frames(32)
	t.check(is_equal_approx(kit.gauge.value, gain), "Bonus Faucheuse : les âmes créditées suivent la jauge ordinaire")
	await t._cleanup(world)
