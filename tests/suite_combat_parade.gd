extends RefCounted

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const FAUCHEUSE: HeroData = preload("res://data/heroes/faucheuse.tres")
const GRUNT: PackedScene = preload("res://scenes/enemies/grunt.tscn")

var t: Node


func run(runner: Node) -> void:
	t = runner
	for data: HeroData in [SABREUR, FAUCHEUSE, MAGE]:
		await _melee(data, 30.0, true, true)
		await _melee(data, -30.0, true, data == MAGE)
	await _melee(MAGE, 30.0, false, false)
	await _shot(&"volley", true, true, false, true, false)
	await _shot(&"volley", true, false, true, true, false)
	await _shot(&"volley", false, true, true, false, false)
	await _shot(&"wave", true, true, true, false, false)
	await _shot(&"volley", true, true, true, true, true)
	await _decor()
	await _overlap()


func _melee(data: HeroData, offset: float, parryable: bool, blocks: bool) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, data)
	var enemy: Enemy = GRUNT.instantiate()
	enemy.position = hero.position + Vector2(offset, 0)
	world.add_child(enemy)
	enemy.set_physics_process(false)
	var info := DamageInfo.make(10, &"grunt_strike")
	info.parryable = parryable
	hero.facing = 1
	t.check(hero.try_guard(), "Parade mêlée : garde engagée")
	hero.receive_hit(info.copy(), enemy)
	t.check((hero.health.hp == hero.health.max_hp) == blocks and (hero.parries == 1) == blocks,
		"Parade mêlée : %s, côté %.0f, autorisée %s" % [data.hero_id, offset, parryable])
	await t._cleanup(world)


func _decor() -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, MAGE)
	var hazard := Hazard.new()
	hazard.setup(Rect2(80.0, hero.position.y - 20.0, 40.0, 20.0), false)
	world.add_child(hazard)
	t.check(hero.try_guard(), "Parade décor : garde engagée")
	hero.receive_hit(DamageInfo.make(10, &"chute"), hazard)
	t.check(hero.parries == 0 and hero.health.hp < hero.health.max_hp, "Parade décor : les dégâts passent")
	await t._cleanup(world)


func _spawn_shot(world: Node2D, kind: StringName, info: DamageInfo, reflectable: bool) -> EnemyProjectile:
	var shot := EnemyProjectile.new()
	shot.setup(kind, Vector2(200.0, 0.0), Vector2(10.0, 10.0), info, 2.0, true)
	shot.reflectable = reflectable
	world.add_child(shot)
	return shot


func _returns(world: Node2D) -> Array[Projectile]:
	var shots: Array[Projectile] = []
	for child: Node in world.get_children():
		if is_instance_valid(child) and child is Projectile:
			var shot := child as Projectile
			if shot.info.ability_id == &"mage_deflect":
				shots.append(shot)
	return shots


func _shot(kind: StringName, parryable: bool, reflectable: bool, perfect: bool, blocks: bool, returns: bool) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, MAGE)
	hero.facing = 1
	var info := DamageInfo.make(10, &"tir")
	info.parryable = parryable
	var shot := _spawn_shot(world, kind, info, reflectable)
	shot.set_physics_process(false)
	shot.global_position = hero.global_position + Vector2(-4.0, -14.0)
	t.check(hero.try_guard(), "Parade tir : garde engagée")
	hero.act_time = 0.0 if perfect else 0.25
	hero.receive_hit(info, shot)
	t.check((hero.health.hp == hero.health.max_hp) == blocks and shot.is_queued_for_deletion() == blocks,
		"Parade tir : seuls les tirs effectivement parés sont consommés")
	var opens_riposte: bool = blocks and perfect
	t.check((hero.riposte_time > 0.0) == opens_riposte and (hero.perfect_parries == 1) == opens_riposte,
		"Parade tir : la parfaite seule ouvre la riposte")
	await t._frames(2)
	t.check(_returns(world).size() == (1 if returns else 0), "Parade tir : renvoi sélectif du Mage")
	await t._cleanup(world)


func _overlap() -> void:
	var world: Node2D = t._make_world()
	var first: Hero = t._spawn_hero(world, MAGE)
	var second: Hero = t._spawn_hero(world, MAGE)
	first.player_slot = 1
	second.player_slot = 2
	await t._frames(5)
	t.check(first.try_guard() and second.try_guard(), "Parade duo : deux boucliers au même point")
	var info := DamageInfo.make(10, &"tir")
	var shot := _spawn_shot(world, &"volley", info, true)
	shot.global_position = first.global_position + Vector2(-4.0, -14.0)
	# Une tentative prédite ne doit ni consommer le tir ni ouvrir de riposte.
	second.predicting = true
	t.check(not second.try_parry(info, shot) and not shot.is_queued_for_deletion(),
		"Parade duo : la prédiction ne consomme pas le tir")
	second.predicting = false
	await t._frames(4)
	var reflected := _returns(world)
	t.check(not is_instance_valid(shot) and first.perfect_parries + second.perfect_parries == 1
		and first.health.hp == first.health.max_hp and second.health.hp == second.health.max_hp,
		"Parade duo : un seul crédit et aucun dégât sur les deux héros superposés")
	t.check(reflected.size() == 1, "Parade duo : un seul retour")
	if reflected.size() == 1:
		var winner: Hero = first if first.perfect_parries == 1 else second
		t.check(reflected[0].mastery_owner == winner and reflected[0].info.source_slot == winner.player_slot
			and reflected[0].velocity.x < 0.0, "Parade duo : retour opposé attribué au Mage qui a paré")
	await t._cleanup(world)
