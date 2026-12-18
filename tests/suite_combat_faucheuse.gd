extends RefCounted
## Combat V4, lot 5.

const FAUCHEUSE: HeroData = preload("res://data/heroes/faucheuse.tres")
const GRUNT_SCENE: PackedScene = preload("res://scenes/enemies/grunt.tscn")
const DT: float = 1.0 / 60.0

var t: Node


func run(runner: Node) -> void:
	t = runner
	await _chain(false)
	await _chain(true)
	await _chain(false, true)
	await _dash_exit(Vector2.UP)
	await _dash_exit(Vector2.DOWN)
	await _dash_exit(Vector2.RIGHT)
	await _dash_exit(Vector2.UP, true)
	await _interrupt_exit(false)
	await _interrupt_exit(true)
	await _air_dash()
	await _spectral_credit()
	await _reprise_visuals()


func _chain(charged: bool, late: bool = false) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, FAUCHEUSE)
	var dummy: TrainingDummy = t._spawn_dummy(world, 123.0)
	await t._frames(5)
	hero.intent.attack_pressed = true
	await t._frames(14)
	hero.intent.heavy_pressed = true
	hero.intent.heavy_held = true
	await t._frames(39 if charged else 4)
	var light: int = FaucheuseKit.dmg(1.0)
	var heavy: int = FaucheuseKit.dmg(2.6 if charged else 1.8)
	t.check(hero.act == Hero.Act.CHARGE and dummy.total_damage == light,
		"Faucheuse : Moisson ouvre une Guillotine qui garde sa préparation")
	hero.intent.heavy_held = false
	await t._frames(30)
	t.check(dummy.total_damage == light + heavy, "Faucheuse : impact unique de la Guillotine liée")
	if late:
		await t._frames(35)
	hero.intent.attack_pressed = true
	await t._frames(2)
	var followup: int = FaucheuseKit.dmg(1.0 if late else 1.45)
	t.check(dummy.total_damage == light + heavy + followup,
		"Faucheuse : le finisseur suit une Guillotine liée, la Moisson ordinaire revient à expiration")
	await t._cleanup(world)


func _dash_exit(direction: Vector2, late: bool = false) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, FAUCHEUSE)
	await t._frames(5)
	hero.intent.dodge_pressed = true
	hero.intent.attack_held = true
	await t._frames(14)
	var x: float = hero.global_position.x
	var y: float = hero.global_position.y
	var front: TrainingDummy = t._spawn_dummy(world, x + 32.0, y)
	var upper: TrainingDummy = t._spawn_dummy(world, x, y - 59.0)
	var lower: TrainingDummy = t._spawn_dummy(world, x, y + 55.0)
	await t._frames(3)
	var kit := hero.kit as FaucheuseKit
	t.check(not hero.is_dodging() and not kit.link_state().is_empty()
		and front.total_damage + upper.total_damage + lower.total_damage == 0,
		"Faucheuse : le maintien laisse la fenêtre de sortie ouverte")
	if late:
		await t._frames(30)
	else:
		var auth: Array = hero.movement_state()
		hero.set_movement_state(auth.slice(0, 33))
		t.check(kit.link_state().is_empty(), "Faucheuse coop : un ancien instantané ferme la fenêtre")
		hero.set_movement_state(auth)
		hero.refresh_floor()
		hero.intent.aim = direction
		hero.intent.attack_pressed = true
		hero.replaying = true
		hero.predict_step(DT)
		hero.replaying = false
		t.check(not kit.link_state().has("exit") and front.total_damage + upper.total_damage + lower.total_damage == 0,
			"Faucheuse coop : le rejeu consomme la fenêtre sans infliger de dégâts")
		hero.set_movement_state(auth)
		hero.refresh_floor()
	hero.intent.aim = direction
	hero.intent.attack_pressed = true
	await t._frames(2)
	var air: int = FaucheuseKit.dmg(1.15)
	var edge: int = roundi(air * (1.0 + FaucheuseKit.OUTER_BONUS))
	t.check(front.total_damage == (FaucheuseKit.dmg(1.0) if late else (air if direction == Vector2.RIGHT else 0))
		and upper.total_damage == (edge if not late and direction == Vector2.UP else 0)
		and lower.total_damage == (edge if not late and direction == Vector2.DOWN else 0),
		"Faucheuse : la sortie touche sur l'axe tenu et garde son tranchant (%s, expiration %s)" % [direction, late])
	await t._cleanup(world)


func _grunt(world: Node2D, at: Vector2) -> Grunt:
	var enemy: Grunt = GRUNT_SCENE.instantiate()
	enemy.position = at
	enemy.max_hp = 100
	world.add_child(enemy)
	enemy.set_physics_process(false)
	return enemy


func _interrupt_exit(execution: bool) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, FAUCHEUSE)
	await t._frames(5)
	hero.intent.dodge_pressed = true
	await t._frames(15)
	var kit := hero.kit as FaucheuseKit
	t.check(not kit.link_state().is_empty(), "Faucheuse : fenêtre ouverte avant l'interruption")
	if execution:
		var enemy := _grunt(world, hero.global_position + Vector2(26.0, 0.0))
		enemy.health.hp = 5
		await t._frames(1)
		hero.intent.interact_held = true
		await t._frames(2)
		t.check(not enemy.is_alive(), "Faucheuse : l'interaction a exécuté la cible")
	else:
		hero.intent.tech_pressed = true
		await t._frames(2)
		t.check(not hero.tech_cd.is_ready(), "Faucheuse : le Crochet est parti")
	t.check(kit.link_state().is_empty(), "Faucheuse : Crochet et Exécution ferment la sortie du Pas spectral")
	await t._cleanup(world)


func _air_dash() -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, FAUCHEUSE)
	await t._frames(5)
	hero.intent.jump_held = true
	hero.intent.jump_pressed = true
	await t._frames(10)
	hero.intent.dodge_pressed = true
	await t._frames(14)
	t.check(not hero.is_on_floor() and not hero.is_dodging(), "Faucheuse : Pas spectral terminé en l'air")
	hero.intent.attack_pressed = true
	hero.intent.jump_pressed = true
	await t._frames(2)
	t.check(hero.velocity.y < -250.0, "Faucheuse : deuxième saut possible pendant la frappe de sortie")
	await t._frames(10)
	hero.intent.jump_pressed = true
	await t._frames(2)
	t.check(hero.velocity.y > -250.0 and not hero.is_on_floor(), "Faucheuse : aucun troisième saut")
	await t._cleanup(world)


func _spectral_credit() -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, FAUCHEUSE)
	var kit := hero.kit as FaucheuseKit
	hero.mastery_active = true
	kit.gauge.add(100.0)
	await t._frames(5)
	hero.intent.dodge_pressed = true
	await t._frames(15)
	# Placé dans le dernier tiers de la frappe haute, quelle que soit la portée (l'Éveil l'allonge).
	var reach: float = kit._reach(hero, FaucheuseKit.COMBO[0]["size"]).x
	var enemy := _grunt(world, hero.global_position + Vector2(0.0, -(15.0 + 6.0 + 0.85 * reach)))
	var hits: Array[DamageInfo] = []
	enemy.damaged.connect(func(info: DamageInfo) -> void: hits.append(info))
	await t._frames(2)
	hero.intent.aim = Vector2.UP
	hero.intent.attack_pressed = true
	await t._frames(2)
	t.check(hits.size() == 1 and hero.mastery.snapshot() == [1, 0, 0],
		"Faucheuse : un impact source donne un seul crédit de maîtrise")
	hero.intent.move = -1.0
	await t._frames(22)
	t.check(hits.size() == 2 and hits[0].edge and not hits[0].derived
		and hits[1].edge and hits[1].derived and hits[1].tag == &"double"
		and hits[1].amount < hits[0].amount and hero.mastery.snapshot() == [1, 0, 0],
		"Faucheuse : le double garde le tranchant de la frappe haute et ne recrédite pas la maîtrise (%s, maîtrise %s, éveil %s)"
		% [str(hits.map(func(i: DamageInfo) -> String: return "%s/%d/%s/%s" % [i.tag, i.amount, i.edge, i.derived])),
			str(hero.mastery.snapshot()), str(kit.gauge.awakened)])
	await t._cleanup(world)

func _reprise_visuals() -> void:
	var previous: int = GameSettings.effects_mode
	GameSettings.effects_mode = 1
	for seq: String in ["CCCC", "CTT", "CCCT", "T"]:
		var world: Node2D = t._make_world()
		var hero: Hero = t._spawn_hero(world, FAUCHEUSE)
		var hp: Array[int] = []
		var victim: Node2D
		if seq == "CCCT":
			victim = _grunt(world, Vector2(129, 320))
		else:
			victim = t._spawn_dummy(world, 128.0)
		victim.health.damaged.connect(func(info: DamageInfo, _left: int) -> void: hp.append(info.amount))
		await t._frames(5)
		var start: float = hero.global_position.x
		var issued := 0
		var profiles: Array[int] = []
		var pulses: Array[int] = []
		var recall := false
		var old_rect := false
		var ok := true
		for _frame: int in 140:
			await t.get_tree().physics_frame
			if issued < seq.length() and hero.state == Hero.State.NORMAL and hero.act == Hero.Act.NONE:
				if seq[issued] == "C":
					hero.intent.attack_pressed = true
				else:
					hero.intent.heavy_pressed = true
				issued += 1
			for fx: Dictionary in hero.kit.net_state()["fx"]:
				if fx.has("c") and not profiles.has(absi(int(fx["j"]))):
					profiles.append(absi(int(fx["j"])))
					ok = ok and hp.size() >= profiles.size()
				if fx.has("reprise_tornado") and not pulses.has(int(fx["reprise_tornado"])):
					pulses.append(int(fx["reprise_tornado"]))
					ok = ok and hp.size() >= pulses.size()
				if fx.has("reprise_recall"):
					recall = recall or (hero.kit.locked_pose == &"fau_recall_empty" and absf(hero.global_position.x - start) > 90.0)
				old_rect = old_rect or fx.has("rect")
		match seq:
			"CCCC":
				t.check(ok and hp.size() == 4 and profiles == [1, 2, 3, 4], "CB18-03 : quatre profils lors des quatre Moissons")
			"CTT":
				t.check(ok and hp.size() == 3 and profiles == [1, 5, 6] and not old_rect, "CB18-03 : deux croissants et aucun rectangle en CTT")
			"CCCT":
				t.check(recall and hp.size() == 4, "CB18-03 : faux séparée et quatrième contact sur un vrai ennemi")
			"T":
				t.check(ok and hp.size() == 2 and pulses == [1, 2] and is_equal_approx(hero.global_position.x, start),
					"CB18-03 : deux tours et deux contacts sans téléportation")
		await t._cleanup(world)
	GameSettings.effects_mode = previous
