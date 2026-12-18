extends RefCounted
## Tests J1-b en situation (physique réelle, scènes réelles, commandes simulées).
## Appelée par test_runner.gd ; `t` = le runner (check, _frames, helpers).

const GRUNT_SCENE: PackedScene = preload("res://scenes/enemies/grunt.tscn")
const BOSS_SCENE: PackedScene = preload("res://scenes/enemies/boss_draft.tscn")
const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const FLOOR_Y: float = 320.0
## Fenêtre de lecture minimale exigée entre l'apparition d'un télégraphe et le coup [P].
const MIN_GRUNT_TELEGRAPH: float = 0.4
const MIN_BOSS_TELEGRAPH: float = 0.6

var t: Node


func run(runner: Node) -> void:
	t = runner
	# Les attentes en frames supposent 60 pas physiques/s (lancer avec --fixed-fps 60).
	t.check(Engine.physics_ticks_per_second == 60, "Pre-requis : 60 pas physiques par seconde")
	await test_popups_do_not_overlap()
	await test_hud_keeps_ground_visible()
	test_platform_reachability()
	await test_platform_jump_through_and_drop(SABREUR)
	await test_platform_jump_through_and_drop(MAGE)
	await test_wall_blocks_hero()
	await test_hero_passes_through_enemies()
	await test_grunt_telegraph_and_hit()
	await test_hurt_iframes_and_knockback()
	await test_grunt_stagger_by_combo()
	await test_hero_death_and_respawn()
	await test_boss_attacks_land_on_passive_hero()
	await test_boss_telegraph_contract()
	await test_boss_phase_two()
	for data: HeroData in [SABREUR, MAGE]:
		await test_dodge_grunt(data)
		for attack: StringName in [&"charge", &"slam", &"volley"]:
			await test_avoid_boss_attack(data, attack)
	await test_bot_beats_grunt(SABREUR)
	await test_bot_beats_grunt(MAGE)
	await test_mage_strafe_fire()
	await test_dodge_cancels_attack()
	await test_zone_cancels_combo_lock()
	await test_attack_buffer_chains_combo()
	await test_boss_pattern_rules()
	await test_stagger_rearms_delay()
	await test_iframe_does_not_grant_full_immunity()
	await test_charge_stops_at_wall()
	await test_dodge_through_wave()
	await test_arena_tools()


# --- Enchaînements -------------------------------------------------------

func test_mage_strafe_fire() -> void:
	var world := make_world()
	var hero := spawn_hero(world, MAGE, 300.0)
	await frames(3)
	hero.intent.move = 1.0
	await frames(2)
	hero.intent.attack_pressed = true
	hero.intent.attack_held = true
	await frames(2)
	hero.intent.move = -1.0
	var shots_right: int = 0
	for i: int in 30:
		await frames(1)
		for n: Node in world.get_children():
			if n is Projectile and n.velocity.x > 0.0:
				shots_right = maxi(shots_right, 1)
	t.check(hero.facing == 1 and hero.position.x < 300.0, "Mage : recule en tirant vers l'avant (mitraillage) [P]")
	t.check(shots_right == 1, "Mage : les tirs partent toujours vers l'avant en reculant")
	hero.intent.attack_held = false
	await frames(3)
	t.check(hero.facing == -1, "Mage : relacher l'attaque permet de se retourner")
	await cleanup(world)


func test_dodge_cancels_attack() -> void:
	for data: HeroData in [SABREUR, MAGE]:
		var world := make_world()
		var hero := spawn_hero(world, data, 200.0)
		await frames(3)
		hero.intent.zone_pressed = true
		await frames(2)
		var locked: bool = hero.state == Hero.State.LOCKED
		hero.intent.dodge_pressed = true
		await frames(1)
		t.check(locked and hero.is_dodging(), "%s : l'esquive annule le verrou d'une attaque" % data.display_name)
		await cleanup(world)


func test_zone_cancels_combo_lock() -> void:
	var world := make_world()
	var hero := spawn_hero(world, SABREUR, 200.0)
	var dummy: TrainingDummy = t._spawn_dummy(world, 225.0)
	await frames(3)
	hero.intent.attack_pressed = true
	await frames(6)
	hero.intent.zone_pressed = true
	await frames(2)
	t.check(dummy.total_damage == int(SabreurKit.COMBO[0]["damage"]) + SabreurKit.ZONE_DAMAGE and not hero.zone_cd.is_ready(), "Sabreur : coup puis onde en annulation (%d degats)" % dummy.total_damage)
	await cleanup(world)


func test_attack_buffer_chains_combo() -> void:
	var world := make_world()
	var hero := spawn_hero(world, SABREUR, 200.0)
	var dummy: TrainingDummy = t._spawn_dummy(world, 225.0)
	await frames(3)
	# 4 appuis rapides (toutes les 8 frames), chaîne actuelle à 7 contacts.
	# Le tampon doit exécuter chaque commande sans perte.
	for i: int in 4:
		hero.intent.attack_pressed = true
		await frames(8)
	await frames(40)
	t.check(dummy.total_damage == SabreurKit.combo_total() and hero.combo_step == 0, "Sabreur : appuis pendant le verrou -> combo complet sans coup perdu (%d degats)" % dummy.total_damage)
	await cleanup(world)


# --- Monde de test --------------------------------------------------------

func make_world(width: float = 640.0) -> Node2D:
	var world := Node2D.new()
	t.add_child(world)
	_block(world, Rect2(-200, FLOOR_Y, width + 400, 40), Combat.WORLD_MASK, false)
	_block(world, Rect2(-16, -200, 16, 560), Combat.WORLD_MASK, false)
	_block(world, Rect2(width, -200, 16, 560), Combat.WORLD_MASK, false)
	return world


func _block(world: Node2D, rect: Rect2, layer: int, one_way: bool) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	body.position = rect.get_center()
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	var col := CollisionShape2D.new()
	col.shape = shape
	col.one_way_collision = one_way
	body.add_child(col)
	world.add_child(body)


func spawn_hero(world: Node2D, data: HeroData, x: float) -> Hero:
	return t._spawn_hero(world, data, x)


func spawn_grunt(world: Node2D, x: float) -> Grunt:
	var g: Grunt = GRUNT_SCENE.instantiate()
	g.position = Vector2(x, FLOOR_Y)
	world.add_child(g)
	return g


## Boss piloté : il n'attaque que sur commande (gap infini).
func spawn_boss(world: Node2D, x: float) -> BossDraft:
	var b: BossDraft = BOSS_SCENE.instantiate()
	b.position = Vector2(x, FLOOR_Y)
	world.add_child(b)
	b._gap = 1.0e9
	return b


func add_bot(world: Node2D, hero: Hero, offense: bool, defense: bool) -> HeroBot:
	var bot := HeroBot.new()
	bot.hero = hero
	bot.offense_enabled = offense
	bot.defense_enabled = defense
	world.add_child(bot)
	return bot


func frames(n: int) -> void:
	await t._frames(n)


func cleanup(world: Node2D) -> void:
	await t._cleanup(world)


# --- Défauts J1-a corrigés ------------------------------------------------

func test_popups_do_not_overlap() -> void:
	var world := make_world()
	var dummy: TrainingDummy = t._spawn_dummy(world, 300.0)
	await frames(2)
	for i: int in 4:
		dummy.receive_hit(DamageInfo.make(9, &"t"), null)
	var pos := dummy.popup_positions()
	var distinct: bool = true
	for i: int in pos.size():
		for j: int in range(i + 1, pos.size()):
			if absf(pos[i].y - pos[j].y) < 10.0 and absf(pos[i].x - pos[j].x) < 12.0:
				distinct = false
	t.check(pos.size() == 4 and distinct, "J1-a corrige : 4 chiffres de degats simultanes sans chevauchement")
	await cleanup(world)


func test_hud_keeps_ground_visible() -> void:
	var arena: TestArena = ARENA_SCENE.instantiate()
	t.add_child(arena)
	await frames(2)
	var lowest: float = 0.0
	for node: Node in arena.hud.find_children("*", "Control", true, false):
		var c := node as Control
		if c.is_visible_in_tree():
			lowest = maxf(lowest, c.get_global_rect().end.y)
	t.check(lowest <= 300.0, "J1-a corrige : aucun element de HUD sur la bande du sol (bas max = %.0f px, sol a 320)" % lowest)
	arena.hud.toggle_help()
	t.check(arena.hud.is_help_visible() == false, "HUD : aide masquable (F1)")
	arena.queue_free()
	await frames(1)


# --- Plateformes, murs, collisions ---------------------------------------

## Chaque plateforme des arènes doit être atteignable par un saut simple (sans esquive aérienne),
## depuis le sol ou une autre surface, pour les deux héros.
func test_platform_reachability() -> void:
	var max_jump: float = pow(SABREUR.jump_velocity, 2) / (2.0 * SABREUR.gravity)
	t.check(is_equal_approx(SABREUR.jump_velocity, MAGE.jump_velocity), "Plateformes : meme hauteur de saut pour les deux heros")
	for id: StringName in TestArena.ENCOUNTERS:
		var def: Dictionary = TestArena.ENCOUNTERS[id]
		var surfaces: Array[Rect2] = []
		for r: Rect2 in def["solid"]:
			surfaces.append(r)
		for r: Rect2 in def["platforms"]:
			surfaces.append(r)
		for p: Rect2 in def["platforms"]:
			var ok: bool = false
			for s: Rect2 in surfaces:
				if s == p:
					continue
				var rise: float = s.position.y - p.position.y
				var gap: float = maxf(0.0, maxf(p.position.x - s.end.x, s.position.x - p.end.x))
				if rise > 0.0 and rise <= max_jump - 6.0 and gap <= 80.0:
					ok = true
			t.check(ok, "Plateformes : %s %s atteignable par un saut simple (saut max %.0f px)" % [id, p, max_jump])


func test_platform_jump_through_and_drop(data: HeroData) -> void:
	var world := make_world()
	_block(world, Rect2(60, 262, 120, 8), Combat.PLATFORM_MASK, true)
	var hero := spawn_hero(world, data, 120.0)
	await frames(5)
	hero.intent.jump_pressed = true
	hero.intent.jump_held = true
	await frames(60)
	hero.intent.jump_held = false
	await frames(10)
	t.check(hero.is_on_floor() and absf(hero.position.y - 262.0) < 1.0, "%s : traverse la plateforme par dessous et s'y pose" % data.display_name)
	t.check(hero.is_on_platform(), "%s : detecte qu'il est sur une plateforme traversable" % data.display_name)
	hero.intent.aim = Vector2(0, 1)
	hero.intent.jump_pressed = true
	await frames(40)
	hero.intent.aim = Vector2.ZERO
	t.check(hero.is_on_floor() and absf(hero.position.y - FLOOR_Y) < 1.0, "%s : bas + saut fait descendre de la plateforme" % data.display_name)
	hero.intent.aim = Vector2(0, 1)
	hero.intent.jump_pressed = true
	await frames(90)
	hero.intent.aim = Vector2.ZERO
	t.check(hero.is_on_floor() and absf(hero.position.y - FLOOR_Y) < 1.0, "%s : bas + saut sur sol plein = saut normal, jamais a travers le sol" % data.display_name)
	await cleanup(world)


func test_wall_blocks_hero() -> void:
	var world := make_world(300.0)
	var hero := spawn_hero(world, SABREUR, 260.0)
	await frames(3)
	hero.intent.move = 1.0
	await frames(60)
	t.check(hero.position.x <= 300.0 - 6.0 + 0.5 and hero.is_on_wall(), "Collisions : le mur arrete le heros (x=%.1f)" % hero.position.x)
	hero.intent.move = 0.0
	hero.intent.dodge_pressed = true
	await frames(15)
	t.check(hero.position.x <= 300.0 - 6.0 + 0.5, "Collisions : l'esquive ne traverse pas le mur")
	await cleanup(world)


func test_hero_passes_through_enemies() -> void:
	var world := make_world()
	var hero := spawn_hero(world, SABREUR, 100.0)
	var grunt := spawn_grunt(world, 160.0)
	grunt.process_mode = Node.PROCESS_MODE_DISABLED  # immobile : on teste la collision seule
	await frames(3)
	hero.intent.move = 1.0
	await frames(50)
	t.check(hero.position.x > 200.0, "Collisions : les ennemis ne bloquent pas le heros [P] (x=%.0f)" % hero.position.x)
	t.check(hero.damage_taken == 0, "Collisions : pas de degats de contact [P]")
	await cleanup(world)


# --- Ennemi de base -------------------------------------------------------

func test_grunt_telegraph_and_hit() -> void:
	var world := make_world()
	var hero := spawn_hero(world, SABREUR, 200.0)
	var grunt := spawn_grunt(world, 225.0)
	var first_threat: float = -1.0
	var hit_time: float = -1.0
	var covered: bool = true
	for i: int in 120:
		await frames(1)
		var now: float = i / 60.0
		var threats: Array[Dictionary] = grunt.get_threats()
		if first_threat < 0.0 and not threats.is_empty():
			first_threat = now
		if grunt.phase == Enemy.Phase.ACTIVE and not threats.is_empty():
			var hr: Rect2 = grunt.telegraph_rects()[0]
			covered = covered and Rect2(threats[0]["rect"]).encloses(hr)
		if hit_time < 0.0 and hero.damage_taken > 0:
			hit_time = now
	t.check(first_threat >= 0.0 and hit_time > 0.0, "Ennemi : attaque un heros immobile a portee")
	t.check(hit_time - first_threat >= MIN_GRUNT_TELEGRAPH - 0.02, "Ennemi : telegraphe visible %.2f s avant le coup (min %.2f)" % [hit_time - first_threat, MIN_GRUNT_TELEGRAPH])
	t.check(covered, "Ennemi : la zone telegraphiee couvre la zone de coup")
	t.check(hero.hits_taken == 1 and hero.damage_taken == 12, "Ennemi : un seul coup par attaque (%d coup(s), %d degats)" % [hero.hits_taken, hero.damage_taken])
	await cleanup(world)


func test_hurt_iframes_and_knockback() -> void:
	var world := make_world()
	var hero := spawn_hero(world, MAGE, 200.0)
	await frames(3)
	var x0: float = hero.position.x
	t.check(hero.receive_hit(DamageInfo.make(10, &"t", Vector2(150, -100)), null), "Degats : coup recu applique")
	t.check(hero.state == Hero.State.HURT, "Degats : etat touche (perte de controle breve)")
	t.check(not hero.receive_hit(DamageInfo.make(10, &"t"), null), "Degats : invulnerable juste apres un coup")
	hero.intent.attack_pressed = true
	await frames(2)
	t.check(not world.get_children().any(func(n: Node) -> bool: return n is Projectile), "Degats : pas d'attaque pendant l'etourdissement")
	await frames(10)
	t.check(hero.position.x > x0 + 5.0, "Degats : recul dans le sens du coup")
	await frames(40)
	t.check(hero.state == Hero.State.NORMAL and hero.receive_hit(DamageInfo.make(10, &"t"), null) and hero.health.hp == 80, "Degats : vulnerable et controlable apres %.1f s" % Hero.HURT_IFRAMES)
	await cleanup(world)


func test_grunt_stagger_by_combo() -> void:
	var world := make_world()
	var hero := spawn_hero(world, SABREUR, 200.0)
	var grunt := spawn_grunt(world, 222.0)
	await frames(3)
	# Isoler la poise : les réactions du héros aux attaques sont testées séparément.
	# La chaîne actuelle a quatre commandes et ses derniers contacts sont différés.
	hero.health.grant_invulnerability(10.0)
	var staggered: bool = false
	for i: int in 4:
		hero.intent.attack_pressed = true
		for f: int in 14:
			await frames(1)
			staggered = staggered or grunt.phase == Enemy.Phase.STAGGER
	for f: int in 25:
		await frames(1)
		staggered = staggered or grunt.phase == Enemy.Phase.STAGGER
	t.check(staggered, "Ennemi : le combo du Sabreur provoque un etourdissement (poise)")
	await cleanup(world)


func test_hero_death_and_respawn() -> void:
	var arena: TestArena = ARENA_SCENE.instantiate()
	t.add_child(arena)
	await frames(3)
	arena.hero.use_device_input = false
	arena.hero.receive_hit(DamageInfo.make(500, &"t"), null)
	t.check(arena.hero.is_dead(), "Mort : PV a zero -> heros a terre")
	arena.hero.intent.move = 1.0
	var x0: float = arena.hero.position.x
	await frames(20)
	t.check(absf(arena.hero.position.x - x0) < 4.0, "Mort : plus aucun controle")
	await frames(90)
	t.check(not arena.hero.is_dead() and arena.hero.health.hp == arena.hero.health.max_hp, "Mort : reapparition dans l'arene de test")
	arena.queue_free()
	await frames(1)


# --- Boss provisoire ------------------------------------------------------

func _force_attack(boss: BossDraft, which: StringName) -> void:
	var spec: AttackSpec = {&"charge": boss.charge, &"slam": boss.slam, &"volley": boss.volley}[which]
	boss.target = boss._find_target()
	boss.start_attack(spec)


func _hero_x_for(attack: StringName) -> float:
	match attack:
		&"charge":
			return 200.0
		&"slam":
			return 420.0
		_:
			return 260.0


func test_boss_attacks_land_on_passive_hero() -> void:
	for attack: StringName in [&"charge", &"slam", &"volley"]:
		var world := make_world()
		var hero := spawn_hero(world, SABREUR, _hero_x_for(attack))
		var boss := spawn_boss(world, 470.0)
		await frames(3)
		_force_attack(boss, attack)
		await frames(150)
		t.check(hero.damage_taken > 0, "Boss : %s touche un heros qui ne reagit pas (%d degats)" % [attack, hero.damage_taken])
		await cleanup(world)


func test_boss_telegraph_contract() -> void:
	for attack: StringName in [&"charge", &"slam", &"volley"]:
		var world := make_world()
		spawn_hero(world, MAGE, _hero_x_for(attack))
		var boss := spawn_boss(world, 470.0)
		await frames(3)
		_force_attack(boss, attack)
		var windup_seen: float = 0.0
		var covered: bool = true
		var telegraph: Array[Rect2] = []
		for i: int in 90:
			await frames(1)
			if boss.phase == Enemy.Phase.WINDUP:
				windup_seen += 1.0 / 60.0
				telegraph = boss.telegraph_rects()
			elif boss.phase == Enemy.Phase.ACTIVE and attack == &"charge":
				# La zone de coup, qui se déplace, ne sort jamais du couloir montré.
				covered = covered and telegraph[0].grow(0.5).encloses(boss.charge_hit_rect())
		t.check(windup_seen >= MIN_BOSS_TELEGRAPH - 0.02, "Boss : %s telegraphe %.2f s (min %.2f)" % [attack, windup_seen, MIN_BOSS_TELEGRAPH])
		if attack == &"charge":
			t.check(covered, "Boss : charge, la zone de coup reste dans le couloir telegraphie")
		await cleanup(world)
	await _edge_contract(&"slam")
	await _edge_contract(&"grunt")
	await test_volley_lands_on_markers()


## Contrat de bord : un héros 2 px hors de la zone montrée n'est pas touché par ce coup,
## un héros 2 px dedans l'est. (Les ondes, annoncées à part, sont exclues du décompte.)
func _edge_contract(which: StringName) -> void:
	for inside: bool in [false, true]:
		var world := make_world()
		var zone: Rect2
		var enemy: Enemy
		if which == &"slam":
			var boss := spawn_boss(world, 400.0)
			zone = boss.slam_rect()
			enemy = boss
		else:
			var g := spawn_grunt(world, 400.0)
			g.facing = -1
			zone = g.telegraph_rects()[0]
			enemy = g
		var half_w: float = 6.0  # demi-largeur de la collision du héros
		var x: float = zone.position.x - half_w - 2.0 if not inside else zone.position.x - half_w + 2.0
		var hero := spawn_hero(world, SABREUR, x)
		var from_attack: Array[int] = [0]
		var attack_id: StringName = &"boss_slam" if which == &"slam" else &"grunt_strike"
		hero.hurt.connect(func(info: DamageInfo) -> void:
			if info.ability_id == attack_id:
				from_attack[0] += info.amount)
		# Attaque lancée tout de suite, avant que l'ennemi ne se déplace.
		if which == &"slam":
			_force_attack(enemy as BossDraft, &"slam")
		else:
			enemy.target = hero
			enemy.start_attack((enemy as Grunt).lunge)
		await frames(80)
		var label := "dans" if inside else "hors de"
		t.check((from_attack[0] > 0) == inside, "Contrat de bord : %s, heros 2 px %s la zone montree -> %s" % [which, label, "touche" if inside else "intact"])
		await cleanup(world)


func test_volley_lands_on_markers() -> void:
	var world := make_world()
	var boss := spawn_boss(world, 470.0)
	spawn_hero(world, MAGE, 300.0)
	await frames(3)
	_force_attack(boss, &"volley")
	await frames(2)
	var marks: Array[Vector2] = boss.volley_landings()
	var landed: Array[Vector2] = []
	await frames(int(boss.volley.windup * 60.0))
	for n: Node in world.get_children():
		if n is EnemyProjectile:
			var p: EnemyProjectile = n
			p.tree_exiting.connect(func() -> void: landed.append(p.global_position))
	# Le héros s'écarte pour ne pas intercepter les orbes.
	for h: Node in world.get_children():
		if h is Hero:
			(h as Hero).global_position.x = 40.0
	await frames(120)
	var all_ok: bool = landed.size() == marks.size() and marks.size() == 3
	for pos: Vector2 in landed:
		var near: bool = marks.any(func(m: Vector2) -> bool: return absf(m.x - pos.x) <= BossDraft.MARKER_SIZE.x / 2.0)
		all_ok = all_ok and near
	t.check(all_ok, "Boss : chaque orbe de la salve tombe sur une marque annoncee (%d/%d)" % [landed.size(), marks.size()])
	await cleanup(world)


func test_boss_pattern_rules() -> void:
	var world := make_world()
	var a := spawn_boss(world, 470.0)
	var b := spawn_boss(world, 470.0)
	await frames(1)
	a.rng.seed = 42
	b.rng.seed = 42
	var seq_a: Array[StringName] = []
	var seq_b: Array[StringName] = []
	for i: int in 200:
		var d: float = [40.0, 100.0, 200.0][i % 3]
		for pair: Array in [[a, seq_a], [b, seq_b]]:
			var boss: BossDraft = pair[0]
			var spec: AttackSpec = boss.pick_attack(d)
			boss._last_ids.append(spec.id)
			if boss._last_ids.size() > 3:
				boss._last_ids.pop_front()
			(pair[1] as Array).append(spec.id)
	var triple: bool = false
	for i: int in range(2, seq_a.size()):
		triple = triple or (seq_a[i] == seq_a[i - 1] and seq_a[i] == seq_a[i - 2])
	t.check(seq_a == seq_b, "Boss : sequence d'attaques identique a graine egale (determinisme)")
	t.check(not triple, "Boss : jamais trois fois la meme attaque d'affilee (200 tirages)")
	t.check(seq_a.has(&"boss_charge") and seq_a.has(&"boss_slam") and seq_a.has(&"boss_volley"), "Boss : les trois attaques apparaissent")
	await cleanup(world)


func test_stagger_rearms_delay() -> void:
	var world := make_world()
	spawn_hero(world, SABREUR, 200.0)
	var boss := spawn_boss(world, 400.0)
	await frames(2)
	boss._gap = 0.0
	boss.receive_hit(DamageInfo.make(boss.poise, &"t", Vector2(50, 0)), null)
	t.check(boss.phase == Enemy.Phase.STAGGER and boss._gap >= BossDraft.GAP_MIN, "Boss : l'etourdissement rearme le delai avant attaque")
	var grunt := spawn_grunt(world, 230.0)
	await frames(2)
	grunt.receive_hit(DamageInfo.make(grunt.poise, &"t", Vector2(50, 0)), null)
	t.check(grunt.phase == Enemy.Phase.STAGGER and grunt._rest > 0.0, "Ennemi : l'etourdissement rearme le delai avant attaque")
	await cleanup(world)


func test_iframe_does_not_grant_full_immunity() -> void:
	var world := make_world()
	var hero := spawn_hero(world, SABREUR, 300.0)
	var boss := spawn_boss(world, 470.0)
	await frames(3)
	_force_attack(boss, &"charge")
	# Une très courte invulnérabilité juste au contact ne doit pas couvrir toute la charge.
	while boss.phase != Enemy.Phase.ACTIVE:
		await frames(1)
	while not boss.charge_hit_rect().grow(2.0).intersects(Rect2(hero.global_position - Vector2(6, 28), Vector2(12, 28))):
		await frames(1)
	hero.health.grant_invulnerability(1.0 / 60.0)
	await frames(30)
	t.check(hero.damage_taken == BossDraft.CHARGE_DAMAGE, "Equite : 1 frame d'invulnerabilite n'immunise pas contre toute la charge (%d degats)" % hero.damage_taken)
	await cleanup(world)


func test_charge_stops_at_wall() -> void:
	var world := make_world(640.0)
	spawn_hero(world, SABREUR, 600.0)
	var boss := spawn_boss(world, 560.0)
	await frames(3)
	_force_attack(boss, &"charge")
	await frames(90)
	t.check(boss.global_position.x < 640.0 - BossDraft.CHARGE_BODY.x / 2.0 + 0.5, "Collisions : la charge s'arrete au mur (x=%.0f)" % boss.global_position.x)
	await cleanup(world)


func test_dodge_through_wave() -> void:
	var world := make_world()
	var hero := spawn_hero(world, SABREUR, 200.0)
	await frames(3)
	var wave := EnemyProjectile.new()
	wave.setup(&"wave", Vector2(-BossDraft.WAVE_SPEED, 0), BossDraft.WAVE_SIZE, DamageInfo.make(12, &"boss_wave"), 3.0, false)
	world.add_child(wave)
	wave.global_position = Vector2(320, FLOOR_Y - 7)
	while wave.global_position.x - hero.global_position.x > 34.0:
		await frames(1)
	hero.intent.move = 1.0
	hero.intent.dodge_pressed = true
	await frames(40)
	t.check(hero.damage_taken == 0 and hero.global_position.x > wave.global_position.x, "Esquive : traverser une onde en esquivant (i-frames) -> intact")
	await cleanup(world)


func test_arena_tools() -> void:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = &"boss"
	t.add_child(arena)
	await frames(3)
	arena.hero.use_device_input = false
	arena.hero.receive_hit(DamageInfo.make(500, &"t"), null)
	t.check(not arena.swap_hero() and arena.hero.is_dead(), "Arene : changer de heros a terre est refuse (pas de resurrection)")
	arena.load_encounter(&"grunts")
	var live: int = arena.get_tree().get_nodes_in_group(&"enemies").size()
	t.check(live == 4 and arena.boss == null, "Arene : changement de rencontre en plein combat -> seuls les 4 nouveaux ennemis existent (%d)" % live)
	arena.queue_free()
	await frames(1)


func test_boss_phase_two() -> void:
	var world := make_world()
	spawn_hero(world, SABREUR, 100.0)
	var boss := spawn_boss(world, 470.0)
	await frames(2)
	var windups: Array[float] = [boss.charge.windup, boss.slam.windup, boss.volley.windup]
	var rec1: float = boss.recovery_time(boss.slam)
	boss.receive_hit(DamageInfo.make(boss.health.max_hp / 2, &"t"), null)
	t.check(boss.boss_phase == 2, "Boss : phase 2 a 50 % PV")
	t.check(boss.recovery_time(boss.slam) < rec1 and boss.orb_count() == 5, "Boss : phase 2 plus agressive (recuperation %.2f -> %.2f s, 5 orbes)" % [rec1, boss.recovery_time(boss.slam)])
	t.check(windups == [boss.charge.windup, boss.slam.windup, boss.volley.windup], "Boss : telegraphes inchanges en phase 2 (equite)")
	await cleanup(world)


# --- Esquivabilité réelle (bot à réaction humaine 0,25 s, défense seule) ----

func test_dodge_grunt(data: HeroData) -> void:
	var world := make_world()
	var hero := spawn_hero(world, data, 200.0)
	spawn_grunt(world, 228.0)
	add_bot(world, hero, false, true)
	await frames(360)
	t.check(hero.damage_taken == 0, "Evitable : %s evite 6 s d'attaques d'un ennemi au contact (%d degats)" % [data.display_name, hero.damage_taken])
	await cleanup(world)


func test_avoid_boss_attack(data: HeroData, attack: StringName) -> void:
	var total: int = 0
	var reps: int = 3
	for rep: int in reps:
		var world := make_world()
		var hero := spawn_hero(world, data, _hero_x_for(attack) - rep * 25.0)
		var boss := spawn_boss(world, 470.0)
		add_bot(world, hero, false, true)
		await frames(3)
		_force_attack(boss, attack)
		await frames(170)
		total += hero.damage_taken
		await cleanup(world)
	t.check(total == 0, "Evitable : %s evite %s (%d essais, reaction 0,25 s) -> %d degats" % [data.display_name, attack, reps, total])


func test_bot_beats_grunt(data: HeroData) -> void:
	var world := make_world()
	var hero := spawn_hero(world, data, 100.0)
	var grunt := spawn_grunt(world, 400.0)
	add_bot(world, hero, true, true)
	var elapsed: int = 0
	while grunt != null and is_instance_valid(grunt) and grunt.is_alive() and elapsed < 1800 and not hero.is_dead():
		await frames(10)
		elapsed += 10
	t.check(not hero.is_dead() and (grunt == null or not is_instance_valid(grunt) or not grunt.is_alive()),
		"En situation : %s bat un ennemi seul en %.1f s (%d degats subis)" % [data.display_name, elapsed / 60.0, hero.damage_taken])
	await cleanup(world)
