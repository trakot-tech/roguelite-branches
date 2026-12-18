extends RefCounted
## V2.3 (Mage), étapes 1 à 4 : visée hybride, tir lourd et chargé, explosion plongeante, bouclier, téléportation, sorts.

const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const GRUNT: PackedScene = preload("res://scenes/enemies/grunt.tscn")

var t: Node
var world: Node2D
var h: Hero


func run(runner: Node) -> void:
	t = runner
	_check_packing()
	_check_sticks()
	await _check_auto()
	await _check_wall()
	await _check_manual()
	await _check_heavy()
	await _check_plunge()
	await _check_shield()
	await _check_deflect()
	await _check_teleport()
	await _check_spells()


func _check_packing() -> void:
	var worst: float = 0.0
	for k: int in 72:
		var v := Vector2.from_angle(TAU * k / 72.0)
		var a := HeroIntent.new()
		a.shoot = HeroIntent.encode_aim(v)
		a.guided = true
		a.ultimate_pressed = true
		var b := HeroIntent.new()
		b.merge_packed(a.pack())
		worst = maxf(worst, absf(v.angle_to(b.shoot_dir())))
		if b.shoot != a.shoot or not b.guided or not b.ultimate_pressed or b.jump_pressed:
			worst = 9.0
	t.check(rad_to_deg(worst) < 1.0, "Mage V2 : visée transmise sans gêner les autres commandes (écart max %.2f°)" % rad_to_deg(worst))
	var z := HeroIntent.new()
	z.merge_packed(z.pack())
	t.check(z.shoot_dir() == Vector2.ZERO and HeroIntent.encode_aim(Vector2(NAN, 1)) == 0, "Mage V2 : stick au repos ou valeur folle = pas de visée manuelle")


func _check_sticks() -> void:
	var was: bool = InputRemap.move_right_stick
	for right: bool in [false, true]:
		InputRemap.move_right_stick = right
		InputRemap.apply()
		var m := InputEventJoypadMotion.new()
		m.axis = JOY_AXIS_LEFT_Y if right else JOY_AXIS_RIGHT_Y
		m.axis_value = -1.0
		t.check(InputMap.event_is_action(m, &"aim_up") and not InputMap.event_is_action(m, &"move_up"), "Mage V2 : la visée prend le stick libre (déplacement %s)" % ("droit" if right else "gauche"))
	InputRemap.move_right_stick = was
	InputRemap.apply()


func _setup() -> void:
	world = t._make_world()
	h = t._spawn_hero(world, MAGE, 100.0)
	h.facing = 1
	await t._frames(3)


func _foe(at: Vector2) -> Enemy:
	var e: Enemy = GRUNT.instantiate()
	e.position = h.position + at
	world.add_child(e)
	e.set_physics_process(false)
	return e


func _kit() -> MageKit:
	return h.kit as MageKit


func _check_auto() -> void:
	await _setup()
	t.check(_kit().aim_direction(h) == Vector2(1, 0), "Mage V2 : sans cible, tir droit devant")
	var near := _foe(Vector2(90, 0))
	var far := _foe(Vector2(180, 0))
	var back := _foe(Vector2(-40, 0))
	await t._frames(2)
	t.check(_kit().auto_target(h) == near, "Mage V2 : la cible proche est choisie")
	near.position.x = h.position.x + 150.0
	far.position.x = h.position.x + 130.0
	_kit().aim_direction(h)
	_kit()._target_id = near.get_instance_id()
	t.check(_kit().auto_target(h) == near, "Mage V2 : la cible ne change pas pour un petit écart")
	far.position.x = h.position.x + 60.0
	t.check(_kit().auto_target(h) == far, "Mage V2 : elle change si une autre est nettement plus proche")
	far.receive_hit(DamageInfo.make(999, &"t"), null)
	t.check(_kit().auto_target(h) == near, "Mage V2 : cible éliminée, la suivante est choisie")
	near.receive_hit(DamageInfo.make(999, &"t"), null)
	t.check(_kit().auto_target(h) == null, "Mage V2 : un ennemi dans le dos n'est jamais visé tout seul")
	h.facing = -1
	t.check(_kit().auto_target(h) == back, "Mage V2 : il l'est si le héros se retourne")
	h.facing = 1
	var high := _foe(Vector2(90, -60))
	t.check(_kit().auto_target(h) == high and _kit().aim_direction(h).y < -0.2, "Mage V2 : ennemi en hauteur visé")
	high.position.x = h.position.x + 400.0
	t.check(_kit().auto_target(h) == null, "Mage V2 : hors de portée, pas visé")
	await t._cleanup(world)


func _check_wall() -> void:
	await _setup()
	_foe(Vector2(120, 0))
	var wall := StaticBody2D.new()
	var col := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(10, 120)
	col.shape = shape
	wall.add_child(col)
	wall.collision_layer = Combat.WORLD_MASK
	wall.position = h.position + Vector2(60, -40)
	world.add_child(wall)
	await t._frames(3)
	t.check(_kit().auto_target(h) == null, "Mage V2 : ennemi derrière un mur ignoré")
	await t._cleanup(world)


func _check_manual() -> void:
	await _setup()
	_foe(Vector2(90, 0))
	await t._frames(2)
	h.intent.shoot = HeroIntent.encode_aim(Vector2(-0.3, -1))
	h.intent.attack_pressed = true
	h.intent.attack_held = true
	await t._frames(3)
	var bolt: Projectile = null
	for n: Node in world.get_children():
		if n is Projectile:
			bolt = n
	t.check(bolt != null and bolt.velocity.y < -200.0 and bolt.velocity.x < 0.0, "Mage V2 : le stick passe avant la cible automatique, même vers le haut")
	t.check(h.facing == -1, "Mage V2 : le héros se tourne vers la visée")
	h.intent.shoot = 0
	h.facing = 1
	t.check(_kit().aim_direction(h).x > 0.9, "Mage V2 : stick relâché, la visée automatique revient")
	h.intent.aim = Vector2(0, -1)
	t.check(is_equal_approx(_kit().aim_direction(h).y, -sqrt(0.5)), "Mage V2 : visée en hauteur au clavier conservée")
	await t._cleanup(world)
	# Le Sabreur ignore le second stick.
	world = t._make_world()
	h = t._spawn_hero(world, SABREUR, 100.0)
	h.facing = 1
	await t._frames(3)
	h.intent.shoot = HeroIntent.encode_aim(Vector2(-1, 0))
	h.intent.attack_pressed = true
	await t._frames(2)
	t.check(h.facing == 1, "Mage V2 : le Sabreur n'est pas tourné par le second stick")
	await t._cleanup(world)


func _check_heavy() -> void:
	for charged: bool in [false, true]:
		await _setup()
		var dummy: TrainingDummy = t._spawn_dummy(world, 190.0)
		await t._frames(2)
		h.intent.heavy_pressed = true
		h.intent.heavy_held = true
		h.intent.move = 1.0 if charged else 0.0
		var x0: float = h.position.x
		await t._frames(45 if charged else 2)
		t.check(h.act == Hero.Act.CHARGE and dummy.total_damage == 0, "Mage V2 : tir en préparation, rien n'est touché")
		if charged:
			t.check(h.position.x > x0 + 25.0, "Mage V2 : le Mage avance en chargeant (%.0f px)" % (h.position.x - x0))
		h.intent.move = 0.0
		h.intent.heavy_held = false
		await t._frames(60)
		var expected: int = MageKit.CHARGED_DAMAGE if charged else 0
		t.check(dummy.total_damage == expected and h.act == Hero.Act.NONE, "Mage V2 : tir %s = %d dégâts (attendu %d)" % ["chargé" if charged else "lourd", dummy.total_damage, expected])
		await t._cleanup(world)
	await _setup()
	var far: TrainingDummy = t._spawn_dummy(world, 190.0)
	await t._frames(2)
	h.intent.heavy_pressed = true
	h.intent.heavy_held = true
	await t._frames(30)
	h.receive_hit(DamageInfo.make(5, &"t"), null)
	h.intent.heavy_held = false
	await t._frames(70)
	t.check(far.total_damage == 0 and h.state == Hero.State.NORMAL, "Mage V2 : un coup reçu annule le tir chargé")
	await t._cleanup(world)


func _check_plunge() -> void:
	await _setup()
	var dummy: TrainingDummy = t._spawn_dummy(world, 120.0)
	h.intent.jump_pressed = true
	h.intent.jump_held = true
	await t._frames(14)
	h.intent.heavy_pressed = true
	await t._frames(2)
	# L'ancien plongeon reste couvert en mode expérimental P04. En
	# production, T bref sans préfixe annule la charge, même en l'air.
	t.check(h.act != Hero.Act.PLUNGE, "Mage V2 : T bref en l'air ne déclenche pas l'ancien plongeon")
	await t._frames(60)
	t.check(dummy.total_damage == 0 and h.state == Hero.State.NORMAL and h.act == Hero.Act.NONE,
		"Mage V2 : T bref en l'air, aucun dégât et contrôle rendu (%d)" % dummy.total_damage)
	await t._cleanup(world)
	var pilot_was: bool = MageKit.pilot_p04
	MageKit.pilot_p04 = true
	await _setup()
	dummy = t._spawn_dummy(world, 120.0)
	h.intent.jump_pressed = true
	h.intent.jump_held = true
	await t._frames(14)
	h.intent.heavy_pressed = true
	await t._frames(2)
	t.check(h.act == Hero.Act.PLUNGE, "Mage P04 : ancien plongeon toujours disponible")
	await t._frames(60)
	t.check(dummy.total_damage == MageKit.PLUNGE_DAMAGE and h.state == Hero.State.NORMAL and h.act == Hero.Act.NONE,
		"Mage P04 : un seul choc du plongeon et contrôle rendu")
	await t._cleanup(world)
	MageKit.pilot_p04 = pilot_was


func _check_shield() -> void:
	for c: Dictionary in [
		{"n": "parfait", "wait": 4, "x": 30.0, "ok": true, "perfect": true},
		{"n": "dans le dos", "wait": 16, "x": -30.0, "ok": true, "perfect": false},
		{"n": "trop tard", "wait": 36, "x": 30.0, "ok": false, "perfect": false},
	]:
		await _setup()
		var foe := _foe(Vector2(c["x"], 0))
		await t._frames(2)
		h.intent.guard_pressed = true
		await t._frames(c["wait"])
		h.receive_hit(DamageInfo.make(12, &"t", Vector2(-50, -50)), foe)
		t.check((h.health.hp == h.health.max_hp) == bool(c["ok"]), "Mage V2 : bouclier %s, PV %d" % [c["n"], h.health.hp])
		t.check((h.riposte_time > 0.0) == bool(c["perfect"]), "Mage V2 : bouclier %s, riposte %s" % [c["n"], "ouverte" if c["perfect"] else "fermée"])
		if c["perfect"]:
			var foe_hp: int = foe.health.hp
			h.intent.attack_pressed = true
			await t._frames(2)
			# l'ennemi est tout près : le tir peut déjà l'avoir touché (et disparu)
			var fired: bool = _bolt(&"mage_charged") != null or foe.health.hp < foe_hp
			t.check(h.riposte_time == 0.0 and fired, "Mage V2 : riposte = tir chargé immédiat")
		await t._cleanup(world)
	await _setup()
	var other := _foe(Vector2(30, 0))
	h.intent.guard_pressed = true
	await t._frames(12)
	h.receive_hit(DamageInfo.make(12, &"t"), other)
	await t._frames(14)
	h.receive_hit(DamageInfo.make(12, &"t"), other)
	t.check(h.health.hp == h.health.max_hp - 12, "Mage V2 : le bouclier arrête un seul coup")
	h.intent.guard_pressed = true
	await t._frames(30)
	t.check(h.act == Hero.Act.NONE and h.guard_cd.remaining > 0.3, "Mage V2 : bouclier refusé avant 1,5 s")
	await t._cleanup(world)


func _bolt(id: StringName) -> Projectile:
	for n: Node in world.get_children():
		if n is Projectile and (n as Projectile).info.ability_id == id:
			return n
	return null


func _check_deflect() -> void:
	await _setup()
	h.intent.guard_pressed = true
	await t._frames(3)
	var shot := EnemyProjectile.new()
	shot.setup(&"volley", Vector2(-200, 0), Vector2(10, 10), DamageInfo.make(10, &"t"), 2.0, true)
	world.add_child(shot)
	shot.global_position = h.global_position + Vector2(8, -15)
	await t._frames(4)
	var back := _bolt(&"mage_deflect")
	t.check(h.health.hp == h.health.max_hp and not is_instance_valid(shot), "Mage V2 : tir ennemi arrêté par le bouclier")
	t.check(back != null and back.velocity.x > 0.0, "Mage V2 : tir renvoyé par le bouclier parfait")
	await t._cleanup(world)


func _check_teleport() -> void:
	await _setup()
	var x0: float = h.position.x
	h.intent.move = 1.0
	h.intent.dodge_pressed = true
	await t._frames(2)
	h.intent.move = 0.0
	t.check(h.is_dodging() and h.health.is_invulnerable() and h.dodge_cd.remaining > 0.65, "Mage V2 : téléportation lancée, recharge de 0,7 s")
	await t._frames(8)
	t.check(not h.is_dodging() and h.position.x - x0 > 45.0 and h.position.x - x0 < 110.0, "Mage V2 : téléportation courte et brève (%.0f px)" % (h.position.x - x0))
	await t._frames(27)
	h.intent.dodge_pressed = true
	await t._frames(2)
	t.check(not h.is_dodging(), "Mage V2 : téléportation refusée avant 0,7 s")
	await t._cleanup(world)
	await _setup()
	var wall := StaticBody2D.new()
	var col := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(6, 120)
	col.shape = shape
	wall.add_child(col)
	wall.collision_layer = Combat.WORLD_MASK
	wall.position = h.position + Vector2(30, -40)
	world.add_child(wall)
	await t._frames(2)
	h.intent.move = 1.0
	h.intent.dodge_pressed = true
	await t._frames(12)
	t.check(h.position.x < wall.position.x, "Mage V2 : la téléportation ne traverse pas un mur fin")
	await t._cleanup(world)


func _check_spells() -> void:
	await _setup()
	t.check(is_equal_approx(MAGE.zone_cooldown, 5.0) and is_equal_approx(MAGE.tech_cooldown, 3.0) and is_equal_approx(MAGE.ultimate_cooldown, 20.0),
		"Mage V2 : recharges 3 s, 5 s et 20 s, sans mana")
	var foe := _foe(Vector2(120, 0))
	var hp0: int = foe.health.hp
	h.intent.tech_pressed = true
	await t._frames(2)
	var shards: int = 0
	for n: Node in world.get_children():
		if n is Projectile and (n as Projectile).info.ability_id == &"mage_shard":
			shards += 1
	t.check(shards == MageKit.SHARD_COUNT and h.tech_cd.remaining > 2.9, "Mage V2 : éclats, trois traits et recharge de 3 s")
	await t._frames(30)
	t.check(hp0 - foe.health.hp >= MageKit.SHARD_DAMAGE, "Mage V2 : les éclats touchent la cible (%d dégâts)" % (hp0 - foe.health.hp))
	h.intent.tech_pressed = true
	await t._frames(2)
	t.check(h.tech_cd.remaining < 2.5, "Mage V2 : éclats refusés pendant la recharge")
	await t._cleanup(world)
	await _setup()
	var dummy: TrainingDummy = t._spawn_dummy(world, 100.0 + MageKit.MUZZLE.x + MageKit.STAR_REACH)
	await t._frames(2)
	h.ultimate_charge = Hero.ULTIMATE_CHARGE_MAX
	h.intent.ultimate_pressed = true
	await t._frames(2)
	t.check(h.ultimate_cd.remaining > 19.9 and h.health.is_invulnerable(), "Mage V2 : ultime lancé, protégé un instant, recharge de 20 s")
	await t._frames(80)
	t.check(dummy.total_damage == MageKit.STAR_DAMAGE * MageKit.STAR_OFFSETS.size(), "Mage V2 : pluie d'étoiles, %d dégâts sur une cible" % dummy.total_damage)
	t.check(h.state == Hero.State.NORMAL, "Mage V2 : contrôle rendu après l'ultime")
	await t._cleanup(world)
