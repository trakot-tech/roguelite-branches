extends RefCounted

const FAUCHEUSE: HeroData = preload("res://data/heroes/faucheuse.tres")
const DRIVER := preload("res://tests/p04_combat_driver.gd")

func run(t: Node) -> void:
	var pilot: bool = FaucheuseKit.pilot_p04
	var effects: int = GameSettings.effects_mode
	FaucheuseKit.pilot_p04 = false
	var cccc: Dictionary = await DRIVER.play(t, FAUCHEUSE, "CCCC")
	var hits: Array = cccc["hits"]
	t.check(hits.size() == 4 and hits.back()[3] == "finisher",
		"CB17-03 · CCCC : quatre contacts et finisseur au dernier")
	var ctt: Dictionary = await DRIVER.play(t, FAUCHEUSE, "CTT")
	t.check(ctt["hits"].map(func(h: Array) -> String: return str(h[2])) == [
		"faucheuse_moisson", "faucheuse_guillotine", "faucheuse_guillotine"],
		"CB17-03 · CTT conserve les deux Guillotines, sans rappel")
	var shroud := await _shroud(t)
	t.check(shroud["first_lift"] == 0 and shroud["max_up"] >= 30.0 and shroud["shadow"] and shroud["lift_at_hit"] == 0.0
		and shroud["hits"] == 3,
		"CB17-03 · CTT : 2e T en pas du suaire (ombre au sol, réapparition haute %.0f px, au sol au contact, 3 contacts) %s" % [
			shroud["max_up"], shroud])
	var on := await _tornado(t)
	GameSettings.effects_mode = 0
	var off := await _tornado(t)
	t.check(on == [2, 2, 0] and off == on, "CB17-03 · Tornade : deux contacts autour, mêmes dégâts sans effets")
	var open := await _recall(t, false)
	t.check(open[0] > 170.0 and open[1] == 1, "CB17-03 · Rappel : passe derrière, touche une fois %s" % [open])
	var blocked := await _recall(t, true)
	t.check(blocked[0] < 130.0 and blocked[1] == 0, "CB17-03 · Rappel : mur, ni déplacement ni touche %s" % [blocked])
	var on_dummy := await _recall_dummy(t)
	t.check(on_dummy[0] > 170.0 and on_dummy[1] == 1 and on_dummy[2] == 3,
		"CB17-03 · Rappel sur le mannequin du Refuge : passe derrière, 3 ouvreurs puis une touche %s" % [on_dummy])
	var edge := await _recall(t, false, true)
	t.check(edge[0] < 130.0 and edge[1] == 0, "CB17-03 · Rappel : vide, aucun atterrissage ni touche %s" % [edge])
	GameSettings.effects_mode = effects
	FaucheuseKit.pilot_p04 = pilot


func _tornado(t: Node) -> Array:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, FAUCHEUSE)
	var counts := [0, 0, 0]
	for i: int in range(3):
		var target := i
		var dummy: TrainingDummy = t._spawn_dummy(world, [146.0, 54.0, 190.0][i])
		dummy.health.damaged.connect(func(info: DamageInfo, _hp: int) -> void:
			if info.ability_id == &"faucheuse_tornade":
				counts[target] += 1)
	await t._frames(5)
	hero.intent.heavy_pressed = true
	await t._frames(50)
	await t._cleanup(world)
	return counts


func _recall(t: Node, wall: bool, edge: bool = false) -> Array:
	var world: Node2D = t._make_world()
	if edge:
		var floor_body := world.get_child(0) as StaticBody2D
		var floor_collision := floor_body.get_child(0) as CollisionShape2D
		(floor_collision.shape as RectangleShape2D).size.x = 330.0
		floor_body.position.x = -10.0
	var hero: Hero = t._spawn_hero(world, FAUCHEUSE)
	var target: Grunt = preload("res://scenes/enemies/grunt.tscn").instantiate()
	target.position = Vector2(135, 320)
	target.max_hp = 200
	target.move_speed = 0.0
	target.poise = 0
	world.add_child(target)
	target._rest = 1.0e9
	if wall:
		var block := StaticBody2D.new()
		var shape := RectangleShape2D.new()
		var collision := CollisionShape2D.new()
		shape.size = Vector2(8, 96)
		collision.shape = shape
		block.add_child(collision)
		block.position = Vector2(165, 272)
		world.add_child(block)
	var hits := [0]
	target.damaged.connect(func(info: DamageInfo) -> void:
		if info.ability_id == &"faucheuse_rappel":
			hits[0] += 1)
	await t._frames(5)
	for _c: int in range(3):
		hero.intent.attack_pressed = true
		await t._frames(19)
	hero.intent.heavy_pressed = true
	await t._frames(50)
	var result := [hero.position.x, hits[0]]
	await t._cleanup(world)
	return result


## CTT : aucun décalage pendant le 1er T ; au 2e T, ombre puis silhouette haute, revenue au sol à l'impact.
func _shroud(t: Node) -> Dictionary:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, FAUCHEUSE)
	var dummy: TrainingDummy = t._spawn_dummy(world, hero.position.x + 34.0)
	var out := {"first_lift": 0, "max_up": 0.0, "shadow": false, "lift_at_hit": -1.0, "hits": 0}
	dummy.health.damaged.connect(func(_info: DamageInfo, _hp: int) -> void:
		out["hits"] = int(out["hits"]) + 1
		if int(out["hits"]) == 3:
			out["lift_at_hit"] = absf(hero.kit.art_lift(hero).y))
	await t._frames(5)
	hero.facing = 1
	var seq := "CTT"
	var index: int = 0
	for frame: int in 150:
		await t.get_tree().physics_frame
		hero.intent.attack_held = false
		hero.intent.heavy_held = false
		var lift: Vector2 = hero.kit.art_lift(hero)
		if index <= 2 and lift != Vector2.ZERO:
			out["first_lift"] = int(out["first_lift"]) + 1
		if index == 3:
			out["max_up"] = maxf(float(out["max_up"]), -lift.y)
			out["shadow"] = out["shadow"] or hero.kit.art_shadow(hero) > 0.0
		var free: bool = hero.state == Hero.State.NORMAL and hero.act == Hero.Act.NONE
		if index < seq.length() and (free or frame == 0):
			if seq[index] == "C":
				hero.intent.attack_pressed = true
			else:
				hero.intent.heavy_pressed = true
				hero.intent.heavy_held = true
			index += 1
	await t._cleanup(world)
	return out


## CCCT sur un mannequin d'entraînement (cible du Refuge) : même rappel que sur un ennemi.
func _recall_dummy(t: Node) -> Array:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, FAUCHEUSE)
	var dummy: TrainingDummy = t._spawn_dummy(world, 135.0)
	var counts := [0, 0]
	dummy.health.damaged.connect(func(info: DamageInfo, _hp: int) -> void:
		if info.ability_id == &"faucheuse_rappel":
			counts[0] += 1
		elif info.ability_id == &"faucheuse_moisson":
			counts[1] += 1)
	await t._frames(5)
	for _c: int in range(3):
		hero.intent.attack_pressed = true
		await t._frames(19)
	hero.intent.heavy_pressed = true
	await t._frames(50)
	var result := [hero.position.x, counts[0], counts[1]]
	await t._cleanup(world)
	return result
