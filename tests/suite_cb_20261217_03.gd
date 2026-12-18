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
	var on := await _tornado(t)
	GameSettings.effects_mode = 0
	var off := await _tornado(t)
	t.check(on == [2, 2, 0] and off == on, "CB17-03 · Tornade : deux contacts autour, mêmes dégâts sans effets")
	var open := await _recall(t, false)
	t.check(open[0] > 170.0 and open[1] == 1, "CB17-03 · Rappel : passe derrière, touche une fois %s" % [open])
	var blocked := await _recall(t, true)
	t.check(blocked[0] < 130.0 and blocked[1] == 0, "CB17-03 · Rappel : mur, ni déplacement ni touche %s" % [blocked])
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
