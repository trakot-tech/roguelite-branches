extends RefCounted
## Combat V4, lot 4.

const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const DT: float = 1.0 / 60.0

var t: Node


func run(runner: Node) -> void:
	t = runner
	await _chain(false)
	await _chain(true)
	await _dash_exit()
	await _plunge()
	await _cancel_charge()
	await _reprise_fx()
	await _nova_two_sides()


func _shots(world: Node2D) -> Array[Projectile]:
	var shots: Array[Projectile] = []
	for child: Node in world.get_children():
		if is_instance_valid(child) and child is Projectile and not child.is_queued_for_deletion():
			shots.append(child as Projectile)
	return shots


func _advance(hero: Hero, frames: int) -> void:
	for i: int in frames:
		hero.step(DT)
		hero.intent.clear_edges()


func _chain(charged: bool) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, MAGE)
	await t._frames(5)

	hero.intent.aim = Vector2.UP
	hero.intent.attack_pressed = true
	_advance(hero, 6)
	var shots: Array[Projectile] = _shots(world)
	t.check(shots.size() == 1 and shots[0].velocity.y < 0.0 and shots[0].radius == Projectile.RADIUS,
		"Mage : le trait ordinaire suit la direction haute")

	# CB-20261217-02 : T juste après C = nova (CTT) ; le Triangle seul n'existe qu'en version chargée,
	# le bref seul ne fait rien. On laisse donc expirer la fenêtre de combo avant d'appuyer.
	_advance(hero, 46)
	hero.intent.heavy_pressed = true
	hero.intent.heavy_held = true
	hero.intent.aim = Vector2.DOWN
	_advance(hero, 39 if charged else 12)
	t.check(hero.act == Hero.Act.CHARGE and _shots(world).size() == 1,
		"Mage : le lourd lié conserve sa préparation et sa charge")
	var auth: Array = hero.movement_state()
	var links: Dictionary = hero.kit.link_state()
	hero.set_movement_state(auth.slice(0, 33))
	t.check(hero.kit.link_state() == MageKit.new().link_state(),
		"Mage coop : un instantané ancien initialise les fenêtres")

	hero.set_movement_state(auth)
	hero.refresh_floor()
	t.check(hero.kit.link_state() == links, "Mage coop : le lourd lié est restauré")
	hero.intent.heavy_held = false
	hero.replaying = true
	hero.predict_step(DT)
	hero.replaying = false
	var replayed: Dictionary = hero.kit.link_state()
	t.check(_shots(world).size() == 1 and hero.act == Hero.Act.NONE,
		"Mage coop : le rejeu termine le lourd sans créer de projectile")

	hero.set_movement_state(auth)
	hero.refresh_floor()
	_advance(hero, 1)
	shots = _shots(world)
	var damage: int = MageKit.CHARGED_DAMAGE
	if charged:
		t.check(shots.size() == 2 and shots[1].velocity.y > 0.0 and shots[1].info.amount == damage
			and hero.kit.link_state() == replayed, "Mage : l’hôte seul émet le lourd vers le bas, même au sol")
	else:
		t.check(shots.size() == 1 and hero.act == Hero.Act.NONE and hero.kit.link_state() == replayed,
			"Mage : l’hôte seul n’émet rien pour un Triangle bref")

	_advance(hero, 45 if charged else 16)
	hero.intent.aim = Vector2.ZERO
	hero.intent.attack_pressed = true
	_advance(hero, 1)
	shots = _shots(world)
	var expected: int = 3 if charged else 2
	t.check(shots.size() == expected and shots[expected - 1].radius == Projectile.RADIUS
		and shots[expected - 1].info.amount == MageKit.PROJ_DAMAGE,
		"Mage : le trait de retour est élargi jusqu’à expiration de la fenêtre")
	await t._cleanup(world)


func _dash_exit() -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, MAGE)
	await t._frames(5)
	hero.intent.dodge_pressed = true
	hero.intent.attack_pressed = true
	hero.intent.attack_held = true
	_advance(hero, 7)
	var shots: Array[Projectile] = _shots(world)
	t.check(not hero.is_dodging() and shots.size() == 1 and shots[0].radius == Projectile.RADIUS,
		"Mage : le maintien et l’appui du début de dash donnent seulement un trait ordinaire")

	hero.intent.attack_held = false
	_advance(hero, 1)
	hero.intent.attack_pressed = true
	hero.intent.attack_held = true
	hero.intent.aim = Vector2.UP
	_advance(hero, 1)
	hero.intent.aim = Vector2.ZERO
	_advance(hero, 13)
	shots = _shots(world)
	t.check(shots.size() == 2 and shots[1].radius == MageKit.HEAVY_RADIUS and shots[1].velocity.y < 0.0,
		"Mage : le nouvel appui pendant la recharge réserve le tir de sortie et sa direction")
	_advance(hero, 16)
	shots = _shots(world)
	t.check(shots.size() == 3 and shots[2].radius == Projectile.RADIUS,
		"Mage : le tir maintenu revient au trait ordinaire après la sortie")
	await t._cleanup(world)


func _plunge() -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, MAGE)
	var dummy: TrainingDummy = t._spawn_dummy(world, 128.0)
	await t._frames(5)
	hero.intent.jump_pressed = true
	hero.intent.jump_held = true
	await t._frames(10)
	hero.intent.heavy_pressed = true
	await t._frames(2)
	# Règle des combos du 17/12 (CB-20261217-02) : Triangle bref seul ne fait rien, même en l'air.
	t.check(hero.act != Hero.Act.PLUNGE and dummy.total_damage == 0,
		"Mage : Triangle bref en l’air ne lance plus l’ancien plongeon")
	await t._frames(35)
	t.check(hero.is_on_floor() and dummy.total_damage == 0 and _shots(world).is_empty(),
		"Mage : au sol après un Triangle bref en l’air, aucun dégât ni tir")
	await t._cleanup(world)


func _cancel_charge() -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, MAGE)
	await t._frames(5)
	hero.intent.attack_pressed = true
	_advance(hero, 46)
	hero.intent.heavy_pressed = true
	hero.intent.heavy_held = true
	_advance(hero, 12)
	t.check(hero.act == Hero.Act.CHARGE and hero.kit.link_state().has("rm"),
		"Mage : le lourd lié est prêt à partir au relâchement")
	hero.intent.heavy_held = false
	hero.intent.dodge_pressed = true
	_advance(hero, 45)
	t.check(hero.act == Hero.Act.NONE and _shots(world).size() == 1
		and hero.kit.link_state() == MageKit.new().link_state(),
		"Mage : l’esquive annule le lourd et les fenêtres expirent")
	await t._cleanup(world)

func _reprise_fx() -> void:
	var previous: int = GameSettings.effects_mode
	GameSettings.effects_mode = 1
	for seq: String in ["CCCC", "CTT", "CCCT", "H", "T"]:
		var world: Node2D = t._make_world()
		var hero: Hero = t._spawn_hero(world, MAGE)
		var dummy: TrainingDummy = t._spawn_dummy(world, 134.0)
		await t._frames(5)
		var i := 0
		var hold := 0
		var bolt_fx := 0
		var prior_bolt_count := 0
		var nova_frame := -1
		var heavy := false
		var hits: Array[int] = []
		dummy.health.damaged.connect(func(info: DamageInfo, _hp: int) -> void: hits.append(info.amount))
		for tick: int in 175:
			await t.get_tree().physics_frame
			hero.intent.heavy_held = hold > 0
			hold = maxi(0, hold - 1)
			if i < seq.length() and hero.state == Hero.State.NORMAL and hero.act == Hero.Act.NONE and hero.primary_cd.is_ready():
				if seq[i] == "C":
					hero.intent.attack_pressed = true
				else:
					hero.intent.heavy_pressed = true
					if seq[i] == "H":
						hold = 41
						hero.intent.heavy_held = true
				i += 1
			var state: Dictionary = hero.kit.net_state()
			for fx: Dictionary in state["fx"]:
				if fx.has("m") and float(fx["t"]) >= 0.18 - DT - 0.00001:
					if hits.size() > prior_bolt_count:
						bolt_fx += 1
						prior_bolt_count = hits.size()
				if fx.get("nova", 0) == 1 and nova_frame < 0:
					nova_frame = tick
					t.check(hits.size() == 2, "CB18-02 : la nova active suit le vrai contact")
			for shot: Projectile in _shots(world):
				if not heavy and shot.mage_bolt_facing != Vector2.ZERO:
					heavy = true
					var replica := Projectile.new()
					replica.apply_net_state(shot.net_state())
					t.check(replica.mage_bolt_facing.is_equal_approx(shot.mage_bolt_facing), "CB18-02 : direction compacte reconstituée")
					replica.free()
					break
			if heavy and tick > 160:
				break
		match seq:
			"CCCC":
				t.check(hits == [6, 6, 6, 6, 6, 6] and bolt_fx == 6 and not heavy,
					"CB18-02 : CCCC, six contacts, six éclats sur les contacts")
			"CTT":
				t.check(nova_frame >= 0 and not heavy, "CB18-02 : CTT déclenche la nova et pas le projectile lourd")
			"CCCT":
				t.check(hits == [6, 6, 6, 6, 32] and bolt_fx == 5 and heavy,
					"CB18-02 : CCCT, quatre impacts puis le lourd et son éclat")
			"H":
				t.check(hits == [32] and bolt_fx == 1 and heavy, "CB18-02 : même projectile et éclat pour T maintenu")
			"T":
				t.check(hits.is_empty() and bolt_fx == 0 and not heavy, "CB18-02 : T bref isolé sans attaque ni éclat")
		await t._cleanup(world)
	GameSettings.effects_mode = previous

func _nova_two_sides() -> void:
	var previous: int = GameSettings.effects_mode
	GameSettings.effects_mode = 1
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, MAGE)
	var back: TrainingDummy = t._spawn_dummy(world, 65.0)
	var front: TrainingDummy = t._spawn_dummy(world, 136.0)
	await t._frames(5)
	hero.facing = 1
	hero.intent.attack_pressed = true
	await t._frames(14)
	hero.intent.heavy_pressed = true
	await t._frames(20)
	hero.intent.heavy_pressed = true
	await t._frames(3)
	var before: Array = (hero.kit.net_state()["fx"] as Array).filter(func(fx: Dictionary) -> bool: return fx.get("m", 0) == 3)
	t.check(before.is_empty() and back.total_damage == 0, "CB18-06 : aucune résonance arrière avant la nova")
	await t._frames(5)
	var after: Array = (hero.kit.net_state()["fx"] as Array).filter(func(fx: Dictionary) -> bool: return fx.get("m", 0) == 3)
	var xs: Array = after.map(func(fx: Dictionary) -> int: return roundi((fx["pos"] as Vector2).x))
	xs.sort()
	t.check(after.size() == 2 and xs == [65, 136] and back.total_damage > 0 and front.total_damage > back.total_damage,
		"CB18-06 : résonances avant/arrière sur les deux cibles réellement touchées")
	await t._cleanup(world)
	GameSettings.effects_mode = previous
