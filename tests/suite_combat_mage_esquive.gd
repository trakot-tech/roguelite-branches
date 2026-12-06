extends RefCounted

const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const GRUNT: PackedScene = preload("res://scenes/enemies/grunt.tscn")
const STEP: float = 1.0 / 60.0


func run(t: Node) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, MAGE)
	var enemy: Enemy = GRUNT.instantiate()
	enemy.position = Vector2(700.0, 320.0)
	world.add_child(enemy)
	enemy.set_physics_process(false)
	await t._frames(5)

	t.check(hero.try_dodge(), "Mage : esquive disponible avant le tir renforcé")
	hero.receive_hit(DamageInfo.make(10, &"grunt_strike"), enemy)
	for frame: int in ceili(hero.data.dodge_duration / STEP) + 1:
		hero.step(STEP)
	t.check(hero.perfect_dodges == 1, "Mage : l’impact évité crédite l’esquive parfaite")
	hero.intent.aim = Vector2.DOWN
	var snapshot: Array = hero.movement_state()
	hero.replaying = true
	t.check(hero.try_primary() and _shots(world).is_empty()
		and not hero.kit.link_state().has("perfect_dodge"),
		"Mage : le rejeu consomme le bonus sans créer de projectile")
	hero.replaying = false
	hero.set_movement_state(snapshot)
	hero.refresh_floor()

	t.check(hero.is_on_floor() and hero.try_primary(), "Mage : le tir renforcé peut partir vers le bas au sol")
	var shots: Array[Projectile] = _shots(world)
	t.check(shots.size() == 1 and shots[0].velocity.y > 0.0
		and shots[0].radius == MageKit.HEAVY_RADIUS and shots[0].info.amount == MageKit.HEAVY_DAMAGE
		and shots[0].info.ability_id == &"mage_heavy"
		and is_equal_approx(hero.primary_cd.remaining, MageKit.PROJ_COOLDOWN),
		"Mage : l’hôte émet le projectile lourd avec la recharge du tir ordinaire")

	for frame: int in ceili(MageKit.PROJ_COOLDOWN / STEP) + 1:
		hero.step(STEP)
	hero.intent.aim = Vector2.ZERO
	t.check(hero.try_primary(), "Mage : le tir suivant est disponible après la recharge normale")
	shots = _shots(world)
	t.check(shots.size() == 2 and shots[1].radius == Projectile.RADIUS
		and shots[1].info.amount == MageKit.PROJ_DAMAGE and shots[1].info.ability_id == &"mage_bolt",
		"Mage : le tir suivant redevient normal")
	await t._cleanup(world)


func _shots(world: Node2D) -> Array[Projectile]:
	var shots: Array[Projectile] = []
	for child: Node in world.get_children():
		if is_instance_valid(child) and child is Projectile:
			shots.append(child as Projectile)
	return shots
