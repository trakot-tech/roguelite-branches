extends RefCounted

const FAUCHEUSE: HeroData = preload("res://data/heroes/faucheuse.tres")
const GRUNT: PackedScene = preload("res://scenes/enemies/grunt.tscn")


func run(t: Node) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, FAUCHEUSE)
	var kit := hero.kit as FaucheuseKit
	var front: TrainingDummy = t._spawn_dummy(world, 160.0)
	var distant: TrainingDummy = t._spawn_dummy(world, 190.0)
	var back: Grunt = GRUNT.instantiate()
	back.position = hero.position + Vector2(-49.0, 0.0)
	back.max_hp = 250
	world.add_child(back)
	back.set_physics_process(false)
	var hits: Array[DamageInfo] = []
	back.damaged.connect(func(info: DamageInfo) -> void: hits.append(info))
	await t._frames(5)

	t.check(hero.ultimate_id == &"legion_spectrale" and kit.capacity(hero) == 2,
		"Faucheuse : Légion équipée par défaut et deux places de base")
	kit.gauge.add(100.0)
	hero.ultimate_id = &"balayage_de_faux"
	hero.ultimate_charge = Hero.ULTIMATE_CHARGE_MAX
	t.check(hero.ultimate_id == &"balayage_de_faux" and hero.try_ultimate(),
		"Faucheuse : le Balayage se lance par son identifiant")
	var damage: int = roundi(FaucheuseKit.STD * FaucheuseKit.SWEEP_PCT * 1.30)
	t.check(front.total_damage == damage and back.health.hp == 250 - damage and distant.total_damage == 0
		and hero.ultimate_charge == 0.0,
		"Faucheuse : le Balayage touche des deux côtés dans le cercle, sans recharge de jauge")
	await t._frames(70)
	t.check(hits.size() == 1 and front.total_damage == damage and kit.ult_time == 0.0
		and kit.gauge.awakened and kit.gauge.value == 100.0 and kit.double_count(hero) == 1
		and kit.capacity(hero) == 4,
		"Faucheuse : aucune morsure ni copie du Balayage, capacités de l'Éveil conservées")

	hero.ultimate_id = &"legion_spectrale"
	hero.ultimate_cd.reset()
	hero.ultimate_charge = Hero.ULTIMATE_CHARGE_MAX
	t.check(hero.try_ultimate() and kit.ult_time > 0.0 and kit.double_count(hero) == 3
		and kit.capacity(hero) == 4 and kit.gauge.awakened,
		"Faucheuse : Légion arme deux doubles supplémentaires avec l'Éveil, sans changer le plafond")
	await t._frames(32)
	t.check(hits.size() == 2 and hits[1].ability_id == &"faucheuse_devoreur",
		"Faucheuse : seule Légion déclenche une morsure")
	kit.clear_pending()
	t.check(kit.ult_time == 0.0 and kit.gauge.awakened and kit.double_count(hero) == 1,
		"Faucheuse : le changement de secteur termine Légion et conserve l'Éveil")
	await t._cleanup(world)
