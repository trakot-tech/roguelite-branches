extends RefCounted
## Corde des Puits Cloisons : les trois vrais héros l'attrapent, grimpent, sortent sur la margelle ;
## Saut lâche ; aucune attaque pendant la montée ; l'état voyage avec l'état de mouvement (jeu à 2).

const HEROES: Array[HeroData] = [
	preload("res://data/heroes/sabreur.tres"),
	preload("res://data/heroes/mage.tres"),
	preload("res://data/heroes/faucheuse.tres"),
]
const ROPE_X := 200.0
const LEDGE_H := 150.0

var t: Node


func run(runner: Node) -> void:
	t = runner
	for data: HeroData in HEROES:
		await _climb_to_ledge(data)
	await _jump_releases()
	await _no_attack_on_rope()
	await _state_round_trip()
	await _late_hero_uses_sector_rope()


func _world() -> Node2D:
	var world: Node2D = t._make_world()
	# Margelle à droite du haut de la corde (sol plat, comme la margelle est de Cloisons).
	var ledge := StaticBody2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(120.0, 20.0)
	var col := CollisionShape2D.new()
	col.shape = shape
	ledge.add_child(col)
	ledge.position = Vector2(ROPE_X + 25.0 + 60.0, t.FLOOR_Y - LEDGE_H + 10.0)
	world.add_child(ledge)
	return world


func _rope() -> Rect2:
	return Rect2(ROPE_X - 6.0, t.FLOOR_Y - LEDGE_H - 4.0, 12.0, LEDGE_H + 4.0)


func _climb_to_ledge(data: HeroData) -> void:
	var world := _world()
	var hero: Hero = t._spawn_hero(world, data, ROPE_X)
	hero.rope = _rope()
	await t._frames(4)
	hero.intent.aim = Vector2(0.0, -1.0)
	await t._frames(2)
	t.check(hero.on_rope, "Corde (%s) : Haut attrape la corde" % data.resource_path.get_file())
	var landed := false
	for i: int in 240:
		await t._frames(1)
		# Haut seul, sans direction : l'élan de sortie doit suffire pour la margelle.
		if hero.is_on_floor() and hero.global_position.y < t.FLOOR_Y - LEDGE_H + 2.0:
			landed = true
			break
	t.check(landed and hero.global_position.x > ROPE_X + 6.0,
		"Corde (%s) : arrivé en haut, posé sur la margelle" % data.resource_path.get_file(),
		{"pos": hero.global_position})
	await t._cleanup(world)


func _jump_releases() -> void:
	var world := _world()
	var hero: Hero = t._spawn_hero(world, HEROES[0], ROPE_X)
	hero.rope = _rope()
	await t._frames(4)
	hero.intent.aim = Vector2(0.0, -1.0)
	await t._frames(20)
	var y_mid := hero.global_position.y
	t.check(hero.on_rope and y_mid < t.FLOOR_Y - 20.0, "Corde : la montée élève le héros", {"y": y_mid})
	hero.intent.aim = Vector2.ZERO
	await t._frames(10)
	t.check(hero.on_rope and absf(hero.global_position.y - y_mid) < 6.0, "Corde : sans direction, le héros reste accroché")
	hero.intent.jump_pressed = true
	await t._frames(1)
	hero.intent.jump_pressed = false
	await t._frames(1)
	t.check(not hero.on_rope, "Corde : Saut lâche la corde")
	await t._frames(90)
	t.check(hero.is_on_floor() and absf(hero.global_position.y - t.FLOOR_Y) < 2.0, "Corde : après le lâcher, retour au sol")
	await t._cleanup(world)


func _no_attack_on_rope() -> void:
	var world := _world()
	var hero: Hero = t._spawn_hero(world, HEROES[0], ROPE_X)
	hero.rope = _rope()
	await t._frames(4)
	hero.intent.aim = Vector2(0.0, -1.0)
	await t._frames(10)
	hero.intent.attack_pressed = true
	hero.intent.dodge_pressed = true
	await t._frames(1)
	hero.intent.attack_pressed = false
	hero.intent.dodge_pressed = false
	await t._frames(3)
	t.check(hero.on_rope and hero.state == Hero.State.NORMAL and hero.combo_step == 0,
		"Corde : ni attaque ni esquive pendant la montée")
	await t._cleanup(world)


func _state_round_trip() -> void:
	var world := _world()
	var hero: Hero = t._spawn_hero(world, HEROES[1], ROPE_X)
	var twin: Hero = t._spawn_hero(world, HEROES[1], ROPE_X + 300.0)
	hero.rope = _rope()
	twin.rope = _rope()
	await t._frames(4)
	hero.intent.aim = Vector2(0.0, -1.0)
	await t._frames(8)
	twin.set_movement_state(hero.movement_state())
	t.check(twin.on_rope and twin.global_position.is_equal_approx(hero.global_position),
		"Corde : l'état « sur la corde » voyage avec l'état de mouvement (prédiction et rejeu à 2)")
	await t._cleanup(world)


func _late_hero_uses_sector_rope() -> void:
	var world := _world()
	Hero.sector_rope = _rope()
	var late: Hero = t._spawn_hero(world, HEROES[2], ROPE_X)
	await t._frames(4)
	late.intent.aim = Vector2(0.0, -1.0)
	await t._frames(3)
	t.check(late.on_rope, "Corde : un héros créé après le chargement (invité tardif) utilise la corde de la salle")
	Hero.sector_rope = Rect2()
	await t._cleanup(world)
