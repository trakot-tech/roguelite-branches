extends RefCounted
## Game Feel V2 · M03 (essai SabreurKit.pilot_m03, coupé par défaut, seulement avec pilot_p04) :
## petit pas en avant au départ de C1 (2 px), C4 (4 px) et H3 (4 px). Jamais à travers un mur,
## jamais au-dessus du vide, jamais en l'air. Interrupteur coupé : 0 px, comme le jeu actuel.

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const FAUCHEUSE: HeroData = preload("res://data/heroes/faucheuse.tres")

var t: Node


func run(runner: Node) -> void:
	t = runner
	var p04: bool = SabreurKit.pilot_p04
	var m03: bool = SabreurKit.pilot_m03
	SabreurKit.pilot_p04 = true
	SabreurKit.pilot_m03 = false
	var off: Array = [await _light(0, 1), await _light(3, 1), await _h3(1)]
	t.check(off == [0.0, 0.0, 0.0], "M03 · interrupteur coupé : aucun pas (C1, C4, H3) %s" % [off])
	SabreurKit.pilot_m03 = true
	var right: Array = [await _light(0, 1), await _light(1, 1), await _light(3, 1), await _h3(1)]
	t.check(_near(right, [2.0, 0.0, 4.0, 4.0]),
		"M03 · vers la droite : C1 avance de 2 px, C2 de 0, C4 de 4, H3 de 4 %s" % [right])
	var left: Array = [await _light(0, -1), await _light(3, -1), await _h3(-1)]
	t.check(_near(left, [-2.0, -4.0, -4.0]), "M03 · vers la gauche : même pas, dans l'autre sens %s" % [left])
	var wall: Array = await _against_wall()
	t.check(float(wall[0]) <= 1.5 and wall[1] == false,
		"M03 · mur à 1 px devant : le pas s'arrête contre le mur, jamais dedans (%.2f px, dans le mur : %s)" % [wall[0], wall[1]])
	var edge: float = await _light(3, 1, 2994.0)
	t.check(edge == 0.0, "M03 · bord du vide juste devant : aucun pas (%.2f px)" % edge)
	var air: float = await _light(0, 1, 400.0, true)
	t.check(air == 0.0, "M03 · coup en l'air : aucun pas (%.2f px)" % air)
	SabreurKit.pilot_p04 = false
	var no_p04: float = await _light(0, 1)
	t.check(no_p04 == 0.0, "M03 · sans l'essai P04, l'interrupteur M03 seul ne change rien (%.2f px)" % no_p04)
	SabreurKit.pilot_p04 = p04
	SabreurKit.pilot_m03 = m03
	await _test_m05()


## M05 : la Guillotine non chargée de la Faucheuse avance de 3 px (essai), 0 interrupteur coupé ; jamais chargée.
func _test_m05() -> void:
	var p04: bool = FaucheuseKit.pilot_p04
	var m05: bool = FaucheuseKit.pilot_m05
	FaucheuseKit.pilot_p04 = true
	FaucheuseKit.pilot_m05 = false
	var off: float = await _guillotine(false)
	FaucheuseKit.pilot_m05 = true
	var on: float = await _guillotine(false)
	var charged: float = await _guillotine(true)
	t.check(off == 0.0 and absf(on - 3.0) < 0.01 and charged == 0.0,
		"M05 · Guillotine : 0 px coupé, 3 px avec l'essai, 0 px chargée (%.2f / %.2f / %.2f)" % [off, on, charged])
	FaucheuseKit.pilot_p04 = p04
	FaucheuseKit.pilot_m05 = m05


func _guillotine(charged: bool) -> float:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, FAUCHEUSE, 400.0)
	await t._frames(5)
	hero.facing = 1
	var before: float = hero.global_position.x
	(hero.kit as FaucheuseKit)._guillotine(hero, charged)
	var moved: float = hero.global_position.x - before
	await t._cleanup(world)
	return moved


## Coup léger de rang `step` (0 = C1, 3 = C4) : déplacement du héros pendant l'appel, en px.
func _light(step: int, facing: int, x: float = 400.0, airborne: bool = false) -> float:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, SABREUR, x)
	await t._frames(5)
	hero.facing = facing
	hero.combo_step = step
	if airborne:
		hero.global_position.y -= 60.0
		hero.velocity = Vector2.ZERO
		await t.get_tree().physics_frame
	var before: float = hero.global_position.x
	(hero.kit as SabreurKit).primary(hero)
	var moved: float = hero.global_position.x - before
	await t._cleanup(world)
	return moved


## H3 (2e lourd de CTT, non chargé) : déplacement au départ du coup, en px.
func _h3(facing: int) -> float:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, SABREUR, 400.0)
	await t._frames(5)
	hero.facing = facing
	var kit := hero.kit as SabreurKit
	kit._pilot_h3 = true
	var before: float = hero.global_position.x
	kit._heavy_strike(hero, false)
	var moved: float = hero.global_position.x - before
	await t._cleanup(world)
	return moved


## C4 avec un mur à 1 px devant le corps (12 px de large) : [px faits, le corps chevauche-t-il le mur].
func _against_wall() -> Array:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, SABREUR, 400.0)
	var wall := StaticBody2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(20, 80)
	var collision := CollisionShape2D.new()
	collision.shape = shape
	wall.add_child(collision)
	wall.position = Vector2(400.0 + 6.0 + 1.0 + 10.0, t.FLOOR_Y - 40.0)
	world.add_child(wall)
	await t._frames(5)
	hero.facing = 1
	hero.combo_step = 3
	var before: float = hero.global_position.x
	(hero.kit as SabreurKit).primary(hero)
	var moved: float = hero.global_position.x - before
	var inside: bool = hero.move_and_collide(Vector2.ZERO, true) != null and hero.global_position.x + 6.0 > 407.0 + 0.1
	await t._cleanup(world)
	return [moved, inside]


func _near(got: Array, want: Array) -> bool:
	if got.size() != want.size():
		return false
	for i: int in got.size():
		if absf(float(got[i]) - float(want[i])) > 0.01:
			return false
	return true
