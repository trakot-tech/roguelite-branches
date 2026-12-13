extends RefCounted

const HERO_DATA: HeroData = preload("res://data/heroes/faucheuse.tres")
const GRUNT_SCENE: PackedScene = preload("res://scenes/enemies/grunt.tscn")
const FLOOR_Y := 320.0

var t: Node


func run(runner: Node) -> void:
	t = runner
	await _probe("terrain plat", [Vector2(0, 420)], 240.0, {}, false, false, true, true)
	await _probe("face à un mur", [Vector2(0, 420)], 205.0, {"wall": Rect2(147, 260, 12, 60)}, false, false, false, false)
	await _probe("obstacle bas traversé par la chaîne mais pas le corps", [Vector2(0, 420)], 205.0,
		{"wall": Rect2(161, 314, 10, 6)}, false, false, true, false)
	await _probe("destination au-dessus du vide", [Vector2(0, 116), Vector2(158, 420)], 205.0, {}, false, false, true, false)
	await _probe("vide intérieur malgré les deux extrémités au sol", [Vector2(0, 142), Vector2(164, 420)], 215.0,
		{}, false, false, true, false)
	await _probe("touche refusée par Health, traction", [Vector2(0, 420)], 205.0, {}, false, true, false, false)
	await _probe("touche refusée par Health, propulsion", [Vector2(0, 420)], 205.0, {}, true, true, false, false)
	await _probe("propulsion sur terrain plat", [Vector2(0, 420)], 205.0, {}, true, false, true, true)
	await _probe("propulsion arrêtée au vide", [Vector2(0, 142), Vector2(164, 420)], 215.0, {}, true, false, true, false)
	await _probe("hors portée ordinaire", [Vector2(0, 420)], 275.0, {}, false, false, false, false)
	await _visible_candidate()
	await _prediction_only()


func _probe(label: String, grounds: Array[Vector2], x: float, geometry: Dictionary,
		massive: bool, refuse: bool, expect_damage: bool, expect_motion: bool) -> void:
	var world := Node2D.new()
	t.add_child(world)
	for bounds: Vector2 in grounds:
		_terrain(world, Rect2(bounds.x, FLOOR_Y, bounds.y - bounds.x, 40))
	if geometry.has("wall"):
		_terrain(world, geometry["wall"])
	var hero: Hero = t._spawn_hero(world, HERO_DATA)
	var target: Enemy = GRUNT_SCENE.instantiate()
	target.position = Vector2(x, FLOOR_Y)
	target.max_hp = 100
	if massive:
		# Même ennemi passif, avec vrai corps du gabarit massif : n'introduit pas l'IA d'un boss.
		target.body_size = Vector2(24, 28)
		var collision := target.get_node("CollisionShape2D") as CollisionShape2D
		var shape := RectangleShape2D.new()
		shape.size = target.body_size
		collision.shape = shape
		collision.position.y = -14
	world.add_child(target)
	target.set_physics_process(false)
	if refuse:
		target.health.grant_invulnerability(10.0)
	await t._frames(5)
	var before_player := hero.global_position
	var before_target := target.global_position
	var before_hp := target.health.hp
	hero.intent.tech_pressed = true
	await t._frames(24)
	var damage := before_hp - target.health.hp
	var wanted := FaucheuseKit.dmg(FaucheuseKit.HOOK_PCT) if expect_damage else 0
	var player_dx := hero.global_position.x - before_player.x
	var target_dx := target.global_position.x - before_target.x
	var expected_stop := before_target.x - FaucheuseKit.HOOK_PULL_GAP
	var motion_ok := absf(player_dx) < 0.1 and absf(target_dx) < 0.1
	if expect_motion:
		motion_ok = (absf(target_dx) < 0.1 and player_dx > 0.0 and absf(hero.global_position.x - expected_stop) < 8.1) if massive \
			else (absf(player_dx) < 0.1 and is_equal_approx(target.global_position.x, before_player.x + FaucheuseKit.HOOK_PULL_GAP))
	t.check(not hero.tech_cd.is_ready() and damage == wanted and motion_ok,
		"B5 Crochet : %s (dégâts %d/%d, trajets Faucheuse %.2f / cible %.2f)" % [label, damage, wanted, player_dx, target_dx])
	await t._cleanup(world)


func _visible_candidate() -> void:
	var world := Node2D.new()
	t.add_child(world)
	_terrain(world, Rect2(0, FLOOR_Y, 420, 40))
	_terrain(world, Rect2(122, 305, 6, 5))
	var hero: Hero = t._spawn_hero(world, HERO_DATA)
	# Le plus proche est masqué. Plus loin, la cible située plus haut est dans
	# la fenêtre verticale du Crochet et sa ligne vers le torse évite ce petit mur.
	var hidden := _frozen_grunt(world, Vector2(150, FLOOR_Y))
	var visible := _frozen_grunt(world, Vector2(200, 302))
	await t._frames(5)
	var before_hidden := hidden.health.hp
	var before_visible := visible.health.hp
	hero.intent.tech_pressed = true
	await t._frames(4)
	t.check(hidden.health.hp == before_hidden and before_visible - visible.health.hp == FaucheuseKit.dmg(FaucheuseKit.HOOK_PCT),
		"B5 Crochet : l'occlusion filtre la cible proche avant le choix de la cible visible")
	await t._cleanup(world)


func _prediction_only() -> void:
	var world := Node2D.new()
	t.add_child(world)
	_terrain(world, Rect2(0, FLOOR_Y, 420, 40))
	var hero: Hero = t._spawn_hero(world, HERO_DATA)
	var target := _frozen_grunt(world, Vector2(210, FLOOR_Y))
	target.body_size = Vector2(24, 28)
	await t._frames(5)
	hero.predicted = true
	var before := target.global_position
	var before_hp := target.health.hp
	hero.intent.tech_pressed = true
	hero.predict_step(1.0 / 60.0)
	var kit := hero.kit as FaucheuseKit
	t.check(target.global_position == before and target.health.hp == before_hp and hero.act != Hero.Act.QUICK
		and kit._fx.any(func(fx: Dictionary) -> bool: return fx.has("chain")),
		"B5 Crochet : prédiction locale du geste, aucun dégât ni déplacement autoritaire anticipé")
	await t._cleanup(world)


func _frozen_grunt(world: Node2D, at: Vector2) -> Enemy:
	var enemy: Enemy = GRUNT_SCENE.instantiate()
	enemy.position = at
	world.add_child(enemy)
	enemy.set_physics_process(false)
	return enemy


func _terrain(world: Node2D, box: Rect2) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = Combat.WORLD_MASK
	body.collision_mask = 0
	var collision := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = box.size
	collision.shape = shape
	body.add_child(collision)
	body.position = box.get_center()
	world.add_child(body)
