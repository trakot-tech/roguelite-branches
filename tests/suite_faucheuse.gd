extends RefCounted
## V3.1 — la Faucheuse de base : fiche, double saut, Moisson et tranchant extérieur, Guillotine, Voile, Crochet,
## Exécution sur le bouton d'interaction, choix du héros limité au mode essai. Sabreur et Mage inchangés.

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const FAUCHEUSE: HeroData = preload("res://data/heroes/faucheuse.tres")
const GRUNT_SCENE: PackedScene = preload("res://scenes/enemies/grunt.tscn")
const BOSS_SCENE: PackedScene = preload("res://scenes/enemies/boss_draft.tscn")
const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")

var t: Node
var world: Node2D
var h: Hero


func run(runner: Node) -> void:
	t = runner
	_check_data()
	await _check_double_jump()
	await _check_reap_and_outer_edge()
	await _check_combo_and_guillotine()
	await _check_execution()
	await _check_hook()
	await _check_hero_choice()
	await _check_review_fixes()
	await _check_sprite_poses()


func _setup(data: HeroData = FAUCHEUSE) -> void:
	world = t._make_world()
	h = t._spawn_hero(world, data, 100.0)
	h.facing = 1
	await t._frames(3)


func _grunt(x: float, hp: int = 100) -> Grunt:
	var g: Grunt = GRUNT_SCENE.instantiate()
	g.position = Vector2(x, t.FLOOR_Y)
	g.max_hp = hp
	g.poise = 0
	world.add_child(g)
	g._rest = 1.0e9
	return g


func _press(field: String, frames: int = 1) -> void:
	h.intent.set(field, true)
	await t._frames(frames)
	h.intent.set(field, false)


func _check_data() -> void:
	t.check(FAUCHEUSE.max_hp == roundi(SABREUR.max_hp * 0.9) and absf(FAUCHEUSE.run_speed / SABREUR.run_speed - 1.05) < 0.01,
		"Faucheuse : PV 90 %% et déplacement 105 %% du Sabreur (%d PV, %.0f)" % [FAUCHEUSE.max_hp, FAUCHEUSE.run_speed])
	t.check(FAUCHEUSE.dodge_cooldown == 0.7 and FAUCHEUSE.guard_cooldown == 1.5 and FAUCHEUSE.tech_cooldown == 3.0 and FAUCHEUSE.zone_cooldown == 5.0 and FAUCHEUSE.ultimate_cooldown == 20.0,
		"Faucheuse : recharges du cahier (0,7 / 1,5 / 3 / 5 / 20 s)")
	t.check(FaucheuseKit.dmg(1.0) == 9 and FaucheuseKit.dmg(1.15) == 10 and FaucheuseKit.dmg(1.45) == 13 and FaucheuseKit.dmg(1.8) == 16 and FaucheuseKit.dmg(2.6) == 23,
		"Faucheuse : Moisson 9/10/13, Guillotine 16, chargée 23 (110 % d'une attaque du Sabreur)")
	t.check(SABREUR.air_jumps == 0 and MAGE.air_jumps == 0 and FAUCHEUSE.air_jumps == 1, "Double saut : Faucheuse seulement, Sabreur et Mage inchangés")
	t.check(SabreurKit.combo_total() == 33, "Sabreur : combo inchangé (33)")
	var m := ClanMember.generate(&"faucheuse", 12345)
	t.check(ClanMember.NAMES[&"faucheuse"].has(m["name"]) and String(m["trait"]).begins_with("la "), "Prénom : tiré dans la liste du cahier (%s)" % ClanMember.label(m))
	var trial: Dictionary = MainMenu.TRIAL_CONFIG
	t.check(trial["hero"] == &"faucheuse" and trial["encounter"] == &"training" and trial["save_dir"] == "" and trial["dev"] == true,
		"Menu : « Essayer la Faucheuse » ouvre le mode essai sans toucher à la sauvegarde")


func _check_double_jump() -> void:
	for data: HeroData in [FAUCHEUSE, SABREUR]:
		await _setup(data)
		h.intent.jump_held = true
		await _press("jump_pressed")
		await t._frames(14)
		await _press("jump_pressed")
		var second: bool = h.velocity.y < -250.0
		await t._frames(10)
		await _press("jump_pressed")
		var third: bool = h.velocity.y < -250.0
		h.intent.jump_held = false
		if data == FAUCHEUSE:
			t.check(second and not third and h.movement_state().size() == 33, "Faucheuse : double saut, pas de troisième saut")
		else:
			t.check(not second, "Sabreur : toujours un seul saut")
		await t._cleanup(world)


func _check_reap_and_outer_edge() -> void:
	await _setup()
	var near: TrainingDummy = t._spawn_dummy(world, 120.0)
	var far: TrainingDummy = t._spawn_dummy(world, 146.0)
	await t._frames(2)
	await _press("attack_pressed")
	await t._frames(2)
	t.check(near.total_damage == 9 and far.total_damage == 11,
		"Tranchant extérieur : 9 près de la Faucheuse, 11 au bout de la lame (+25 %%) (%d / %d)" % [near.total_damage, far.total_damage])
	await t._cleanup(world)


func _check_combo_and_guillotine() -> void:
	await _setup()
	var d: TrainingDummy = t._spawn_dummy(world, 122.0)
	await t._frames(2)
	for i: int in 3:
		await _press("attack_pressed")
		await t._frames(16)
	t.check(d.total_damage == FaucheuseKit.combo_total(), "Moisson : trois coups enchaînés, %d dégâts (attendu %d)" % [d.total_damage, FaucheuseKit.combo_total()])
	await t._frames(30)
	var before: int = d.total_damage
	h.intent.heavy_pressed = true
	h.intent.heavy_held = true
	await t._frames(1)
	h.intent.heavy_pressed = false
	await t._frames(80)
	h.intent.heavy_held = false
	await t._frames(4)
	t.check(d.total_damage - before == 23, "Guillotine chargée : 23 dégâts (%d)" % (d.total_damage - before))
	await t._cleanup(world)


func _check_execution() -> void:
	await _setup()
	var weak := _grunt(130.0)
	await t._frames(2)
	weak.health.hp = 10
	var kit := h.kit as FaucheuseKit
	t.check(kit.can_execute(h), "Exécution : proposée sur un ennemi à 10 % de ses PV")
	await _press("interact_held")
	await t._frames(2)
	t.check(not weak.is_alive(), "Exécution : B achève l'ennemi")
	var strong := _grunt(130.0)
	await t._frames(2)
	strong.health.hp = 11
	await _press("interact_held")
	await t._frames(2)
	t.check(strong.is_alive() and strong.health.hp == 11, "Exécution : refusée au-dessus de 10 % (B garde son rôle habituel)")
	strong.queue_free()
	var boss: BossDraft = BOSS_SCENE.instantiate()
	boss.position = Vector2(140.0, t.FLOOR_Y)
	world.add_child(boss)
	boss._gap = 1.0e9
	await t._frames(2)
	boss.health.hp = 1
	t.check(not kit.can_execute(h), "Exécution : jamais sur un chef")
	await t._cleanup(world)


func _check_hook() -> void:
	await _setup()
	var small := _grunt(220.0, 400)
	await t._frames(2)
	await _press("tech_pressed")
	await t._frames(3)
	t.check(absf(small.global_position.x - h.global_position.x) < 40.0 and small.health.hp == 400 - FaucheuseKit.dmg(0.75),
		"Crochet : un petit ennemi est attiré devant la Faucheuse et perd %d PV" % FaucheuseKit.dmg(0.75))
	await t._cleanup(world)
	await _setup()
	var big: Beast = Bestiary.create(&"patriarche")
	big.position = Vector2(230.0, t.FLOOR_Y)
	world.add_child(big)
	big.set_physics_process(false)
	await t._frames(2)
	var x0: float = h.global_position.x
	await _press("tech_pressed")
	await t._frames(20)
	t.check(h.global_position.x - x0 > 60.0 and absf(big.global_position.x - 230.0) < 1.0, "Crochet : vers un ennemi massif, c'est la Faucheuse qui est propulsée")
	await t._cleanup(world)


func _check_hero_choice() -> void:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = &"training"
	arena.auto_respawn = false
	var hero: Hero = arena.get_node("Hero")
	hero.data = MAGE
	hero.use_device_input = false
	t.add_child(arena)
	await t._frames(3)
	t.check(arena.next_hero(MAGE) == SABREUR, "Choix : un essai ordinaire (sans « Essayer la Faucheuse ») garde Sabreur ↔ Mage")
	arena.faucheuse_trial = true
	t.check(arena.next_hero(MAGE) == FAUCHEUSE and arena.next_hero(FAUCHEUSE) == SABREUR, "Choix : en mode essai, Sabreur → Mage → Faucheuse → Sabreur")
	hero.swap_data(FAUCHEUSE)
	arena.load_sector(&"refuge")
	await t._frames(3)
	t.check(hero.data == SABREUR and arena.next_hero(MAGE) == SABREUR, "Choix : hors essai, Faucheuse verrouillée (redevient Sabreur) tant que la quête n'est pas gagnée")
	t.check(TestArena.hero_data_by_id(&"faucheuse") == FAUCHEUSE, "Réseau : l'invité peut annoncer la Faucheuse (identifiant connu)")
	arena.queue_free()
	await t._frames(2)


## Points relevés par la relecture de ChatGPT (04/12) : cibles trouvées sans requête physique (comme chez l'invité),
## exécution qui achève même une cible en garde, propulsion du crochet transmise avec le mouvement.
func _check_review_fixes() -> void:
	await _setup()
	var g := _grunt(130.0)
	await t._frames(2)
	g.health.hp = 5
	g.collision_layer = 0  # comme une copie chez l'invité : corps hors de la simulation
	var kit := h.kit as FaucheuseKit
	t.check(kit.can_execute(h), "Coop : l'invité voit aussi l'exécution possible (cible trouvée sans requête physique)")
	await t._cleanup(world)
	await _setup()
	var knight := Bestiary.create(&"chevalier_dechu") as ChevalierDechu
	knight.position = Vector2(135.0, t.FLOOR_Y)
	world.add_child(knight)
	knight.set_physics_process(false)
	await t._frames(2)
	knight.facing = -1
	knight._engaged = true
	knight.health.hp = 4
	await _press("interact_held")
	await t._frames(2)
	t.check(not knight.is_alive(), "Exécution : achève aussi un chevalier en garde (la garde ne la réduit pas assez pour le sauver)")
	await t._cleanup(world)
	await _setup()
	h.act_target = Vector2(321, 320)
	var m: Array = h.movement_state()
	h.act_target = Vector2.INF
	h.set_movement_state(m)
	t.check(h.act_target == Vector2(321, 320), "Coop : la destination du crochet voyage avec le mouvement (rejouée chez l'invité)")
	await t._cleanup(world)


## Planche dessinée par ChatGPT (relue par Claude) : chaque action choisit sa propre animation, jamais le repos.
func _check_sprite_poses() -> void:
	await _setup()
	t.check(SpriteArt.has_sheet(&"faucheuse"), "Faucheuse : planche de sprites chargée")
	await _press("attack_pressed")
	var first: StringName = h.art.pick(h)
	await t._frames(20)
	h.health.hp = h.health.max_hp
	await _press("heavy_pressed")
	await t._frames(1)
	var heavy: StringName = h.art.pick(h)
	t.check(first == &"attack_1" and heavy == &"heavy",
		"Faucheuse : le 1er coup montre attack_1 et la Guillotine montre heavy (et non la pose de repos) [%s, %s]" % [first, heavy])
	await t._cleanup(world)
