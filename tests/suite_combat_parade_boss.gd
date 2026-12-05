extends RefCounted

const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")


func run(t: Node) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, MAGE, 130.0)
	var boss: Geolier = _spawn_boss(world, hero)
	await t._frames(3)
	var view: Geolier = _spawn_boss(world, hero)
	for spec: AttackSpec in [boss.falling_grid, boss.delayed_grid, boss.double_grid, boss.counterweight_drag]:
		boss.start_attack(spec)
		view.apply_net_state(boss.net_state())
		t.check(not view._attack_is_parryable(), "Geôlier : aucun signe de parade sur %s" % spec.id)
		hero.health.reset()
		hero.state = Hero.State.NORMAL
		hero.guard_cd.reset()
		t.check(hero.try_guard(), "Geôlier : bouclier prêt contre %s" % spec.id)
		boss._enter_active()
		t.check(hero.health.hp == hero.health.max_hp - spec.damage and hero.parries == 0,
			"Geôlier : %s est imparable, même avec le bouclier" % spec.id)
	view.free()

	hero.health.reset()
	hero.state = Hero.State.NORMAL
	hero.guard_cd.reset()
	boss.start_attack(boss.lock_strike)
	t.check(boss._attack_is_parryable(), "Geôlier : le Verrou est signalé pendant l'annonce")
	t.check(hero.try_guard(), "Geôlier : bouclier prêt contre le Verrou")
	hero.act_time = 0.25
	boss._enter_active()
	await t._frames(2)
	t.check(hero.health.hp == hero.health.max_hp and hero.parries == 1 and hero.riposte_time == 0.0
		and boss.phase == Enemy.Phase.ACTIVE, "Geôlier : parade ordinaire sans riposte ni étourdissement")

	hero.health.reset()
	hero.guard_cd.reset()
	boss.start_attack(boss.lock_strike)
	t.check(hero.try_guard(), "Geôlier solo : nouvelle garde engagée")
	boss._enter_active()
	await t._frames(2)
	t.check(hero.perfect_parries == 1 and hero.riposte_time > 0.0 and boss.phase == Enemy.Phase.STAGGER,
		"Geôlier solo : la parfaite ouvre la riposte et étourdit")
	boss.step(boss.phase_time + 0.01)
	t.check(boss.phase == Enemy.Phase.RECOVERY and boss.poise == 130,
		"Geôlier solo : l'équilibre revient au terme de l'étourdissement")
	boss.step(boss.phase_time + 0.01)
	t.check(boss.phase == Enemy.Phase.IDLE and boss._follow_up == boss.delayed_grid,
		"Geôlier solo : le Verrou paré conserve son enchaînement en phase 1")
	await t._cleanup(world)

	await _perfect(t)


func _spawn_boss(world: Node2D, hero: Hero) -> Geolier:
	var boss := Geolier.new()
	boss.position = hero.position - Vector2(30.0, 0.0)
	boss.facing = 1
	world.add_child(boss)
	boss.set_physics_process(false)
	boss.target = hero
	return boss


func _perfect(t: Node) -> void:
	var world: Node2D = t._make_world()
	var first: Hero = t._spawn_hero(world, SABREUR, 130.0)
	var second: Hero = t._spawn_hero(world, MAGE, 145.0)
	second.player_slot = 2
	var boss: Geolier = _spawn_boss(world, first)
	boss.setup_team(2)
	await t._frames(3)
	boss.start_attack(boss.lock_strike)
	var view: Geolier = _spawn_boss(world, first)
	view.apply_net_state(boss.net_state())
	t.check(view.phase == Enemy.Phase.WINDUP and view._attack_is_parryable(),
		"Geôlier duo : l'instantané du Verrou porte le même signe chez l'invité")
	view.free()

	first.facing = -1
	t.check(first.try_guard(), "Geôlier duo : garde du Sabreur engagée de face")
	t.check(second.try_guard(), "Geôlier duo : garde du Mage engagée")
	boss._enter_active()
	await t._frames(2)
	t.check(first.perfect_parries == 1 and second.perfect_parries == 1
		and first.riposte_time > 0.0 and second.riposte_time > 0.0
		and first.health.hp == first.health.max_hp and second.health.hp == second.health.max_hp,
		"Geôlier duo : chacun peut parer l'impact et gagner sa riposte")
	var deadline: float = boss._guard_until
	boss.step(0.1)
	var remaining: float = boss.phase_time
	boss.parried(Hero.PARRY_STAGGER)
	t.check(boss.phase == Enemy.Phase.STAGGER and remaining < boss.stagger_time
		and is_equal_approx(boss.phase_time, remaining) and is_equal_approx(boss._guard_until, deadline)
		and boss.poise == 0 and deadline > boss._clock,
		"Geôlier duo : l'étourdissement court et le répit ne se rafraîchissent pas")
	boss.health.hp = floori(boss.health.max_hp * 0.5) + 1
	boss.receive_hit(DamageInfo.from_player(1, 2, &"test_riposte"), first)
	t.check(boss.boss_phase == 1 and boss.health.hp * 2 <= boss.health.max_hp,
		"Geôlier duo : le seuil franchi en riposte attend la fin de la récupération")
	boss.step(remaining + 0.01)
	t.check(boss.phase == Enemy.Phase.RECOVERY and boss.phase_time > 0.0 and boss.poise == 0,
		"Geôlier duo : retour à la récupération pendant le répit d'équilibre")
	boss.step(boss.phase_time + 0.01)
	t.check(boss.phase == Enemy.Phase.IDLE and boss.boss_phase == 2
		and boss.art_anim() == &"phase_change" and boss._follow_up == null and boss._gap >= TierBoss.GAP_FLOOR,
		"Geôlier duo : le décrochage se joue avant le prochain coup")
	await t._cleanup(world)
