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
	_check_soul_rules()
	await _check_soul_in_play()
	await _check_necromancy()
	await _check_legion()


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


# --- V3.2 : jauge d'âmes ---------------------------------------------------------------

## Règles pures de la jauge (cahier V3 §4).
func _check_soul_rules() -> void:
	var g := SoulGauge.new()
	var labels: Array[String] = []
	for v: float in [24.0, 25.0, 49.0, 50.0, 75.0, 76.0, 99.0]:
		g.value = v
		labels.append(SoulGauge.stage_label(g.stage()))
	t.check(labels == ["Originelle", "Hantée", "Hantée", "Maudite", "Maudite", "Maudite", "Maudite"] and not g.awakened,
		"Âmes : seuils 24/25/49/50/75/76/99 → %s" % ", ".join(labels))
	g.reset()
	for i: int in 19:
		g.add(SoulGauge.GAIN_NORMAL)
	var before: bool = g.awakened
	g.add(SoulGauge.GAIN_NORMAL)
	t.check(not before and g.awakened and g.value == 100.0 and g.stage() == SoulGauge.Stage.EVEILLEE,
		"Âmes : 20 monstres normaux sans être touchée = premier Éveil (à 100)")
	g.add(50.0)
	t.check(g.value == 100.0, "Âmes : jauge bornée à 100")
	g.lose(24.0)
	var still: bool = g.awakened
	g.lose(1.0)
	t.check(still and not g.awakened and g.value == 75.0, "Âmes : l'Éveil tient à 76 et s'arrête à 75")
	g.add(24.0)
	var at99: bool = g.awakened
	g.add(1.0)
	t.check(not at99 and g.awakened, "Âmes : l'Éveil ne revient qu'à 100 (pas à 99)")
	g.reset()
	g.value = 50.0
	var light := g.lose_for_damage(9, 90)
	var heavy := g.lose_for_damage(10, 90)
	g.value = 50.0
	var major := g.lose_for_damage(19, 90)
	g.value = 5.0
	g.lose_for_damage(30, 90)
	t.check(light == 10.0 and heavy == 20.0 and major == 30.0 and g.value == 0.0,
		"Âmes : pertes léger −10 / lourd −20 / majeur −30, jamais sous 0 [%s/%s/%s]" % [light, heavy, major])
	g.reset()
	var first := g.boss_hit()
	var again := g.boss_hit()
	g.tick(1.0)
	var later := g.boss_hit()
	t.check(first and not again and later and g.value == 2.0, "Âmes : +1 par coup sur un chef, au plus une fois par seconde")
	var s := SoulGauge.new()
	s.restore([88.0, true, 0.0])
	t.check(s.value == 88.0 and s.awakened, "Coop : la jauge voyage par le réseau (valeur et Éveil)")


## Jauge en jeu : gains par élimination, perte quand elle est touchée, bonus d'état, double spectral, remise à zéro.
func _check_soul_in_play() -> void:
	await _setup()
	var kit := h.kit as FaucheuseKit
	var g := kit.gauge
	var grunt := _grunt(400.0)
	await t._frames(1)
	var gains: Array = [SoulGauge.kill_gain(grunt)]
	var elite := Bestiary.create(&"loup", Beast.Variant.ELITE)
	var fire := Bestiary.create(&"loup", Beast.Variant.FEU)
	var mini := Bestiary.create(&"patriarche")
	gains.append_array([SoulGauge.kill_gain(elite), SoulGauge.kill_gain(fire), SoulGauge.kill_gain(mini)])
	for b: Beast in [elite, fire, mini]:
		b.free()
	t.check(gains == [5.0, 15.0, 8.0, 30.0], "Âmes : gains normal 5 / élite 15 / élémentaire 8 / mini-chef 30 %s" % str(gains))
	kit.on_kill(h, grunt)
	t.check(g.value == 5.0, "Âmes : une élimination crédite la Faucheuse")
	g.value = 50.0
	var hit := DamageInfo.from_player(0, 12, &"test")
	h.receive_hit(hit, grunt)
	t.check(g.value == 30.0, "Âmes : touchée par un coup lourd (12 PV sur 90), 50 → 30 [%.0f]" % g.value)
	var victim := _grunt(130.0, 5)
	await t._frames(2)
	victim.receive_hit(DamageInfo.from_player(h.player_slot, 50, &"test"), h)
	t.check(not victim.is_alive() and victim.killer_slot == h.player_slot, "Âmes : l'auteur du coup fatal est retenu (une seule attribution)")
	g.value = 100.0
	g.awakened = true
	t.check(kit._d(1.0) == roundi(FaucheuseKit.STD * 1.3) and is_equal_approx(kit.move_mult(h), 1.15),
		"Âmes : Éveillée = dégâts +30 %%, déplacement +15 %% (%d, ×%.2f)" % [kit._d(1.0), kit.move_mult(h)])
	await t._cleanup(world)
	await _setup()
	kit = h.kit as FaucheuseKit
	kit.gauge.value = 100.0
	kit.gauge.awakened = true
	var target := _grunt(130.0, 1000)
	await t._frames(2)
	target.set_physics_process(false)  # immobile : le double frappe au même endroit que le coup
	await _press("attack_pressed")
	await t._frames(2)
	var first: int = 1000 - target.health.hp
	await t._frames(24)
	var echo: int = 1000 - target.health.hp - first
	t.check(first > 0 and absi(echo - roundi(first * FaucheuseKit.DOUBLE_SHARE)) <= 1 and kit._echoes.is_empty(),
		"Éveil : un double spectral rejoue 40 %% du coup un peu plus tard, sans double du double (%d puis %d)" % [first, echo])
	kit.reset_run(h)
	t.check(kit.gauge.value == 0.0 and not kit.gauge.awakened, "Âmes : nouvelle expédition = jauge vide")
	await t._cleanup(world)


# --- V3.3 : nécromancie et Légion spectrale ------------------------------------------------

func _dead_grunt(x: float, hp: int = 50) -> Grunt:
	var g := _grunt(x, hp)
	await t._frames(1)
	g.receive_hit(DamageInfo.from_player(1, 999, &"test"), h)
	Servant.register_corpse(g)
	return g


func _check_necromancy() -> void:
	await _setup()
	Servant.clear_corpses()
	var kit := h.kit as FaucheuseKit
	await _dead_grunt(140.0, 50)
	t.check(Servant.live_corpses().size() == 1, "Nécromancie : un monstre vaincu laisse un cadavre relevable")
	await _press("zone_pressed", 2)  # par le bouton du héros (recharge comprise)
	var raised: bool = Servant.of_slot(h.get_tree(), h.player_slot).size() == 1 and h.zone_cd.remaining > 0.0
	await t._frames(1)
	var mine := Servant.of_slot(h.get_tree(), h.player_slot)
	t.check(not mine.is_empty() and mine[0].collision_layer == 0, "Nécromancie : le serviteur n'a pas de couche de collision (les tirs alliés le traversent)")
	t.check(not mine.is_empty() and mine[0].strike.damage == 9, "Nécromancie : dégâts = 75 %% de l'attaque d'origine (Grunt 12 → %d)" % (mine[0].strike.damage if not mine.is_empty() else -1))
	t.check(raised and mine.size() == 1 and mine[0].health.max_hp == 40 and Servant.live_corpses().is_empty(),
		"Nécromancie : le cadavre se relève en serviteur (80 %% des PV : %d) et ne sert qu'une fois" % (mine[0].health.max_hp if not mine.is_empty() else -1))
	t.check(not kit.zone(h), "Nécromancie : sans cadavre, rien ne se relève (recharge non consommée)")
	var servant: Servant = mine[0] if not mine.is_empty() else null
	var friendly: bool = servant != null and servant.receive_hit(DamageInfo.from_player(1, 10, &"test"), h)
	t.check(servant != null and not friendly and servant.health.hp == servant.health.max_hp, "Nécromancie : les coups des héros ne blessent pas les serviteurs")
	for x: float in [150.0, 160.0, 170.0, 175.0, 180.0]:
		await _dead_grunt(x)
	var second := kit.zone(h)
	await t._frames(1)
	var third := kit.zone(h)
	t.check(second and not third and kit.places_used(h) == 2, "Nécromancie : 2 places hors Éveil (la 3e résurrection est refusée)")
	kit.gauge.add(100.0)
	var awake_raise := kit.zone(h)
	await t._frames(1)
	var fourth := kit.zone(h)
	await t._frames(1)
	var fifth := kit.zone(h)
	t.check(awake_raise and fourth and not fifth and kit.capacity(h) == 4 and kit.places_used(h) == 4, "Nécromancie : 4 places pendant l'Éveil, la 5e est refusée")
	kit.gauge.lose(30.0)
	await t._frames(2)
	t.check(kit.places_used(h) == 2, "Nécromancie : à la fin de l'Éveil, les serviteurs en trop disparaissent (%d)" % kit.places_used(h))
	await t._cleanup(world)
	# Le serviteur se bat seul ; un ennemi qu'il achève rapporte moitié moins d'âmes.
	await _setup()
	Servant.clear_corpses()
	kit = h.kit as FaucheuseKit
	await _dead_grunt(140.0, 100)
	kit.zone(h)
	var foe := _grunt(190.0, 60)
	var hp0: int = foe.health.hp
	await t._frames(150)
	t.check(foe.health.hp < hp0, "Nécromancie : le serviteur attaque seul les ennemis (%d → %d PV)" % [hp0, foe.health.hp])
	foe.health.hp = 1
	foe.killer_tag = &""
	var info := DamageInfo.from_player(1, 5, &"servant_strike")
	info.tag = &"servant"
	info.derived = true
	kit.gauge.reset()
	foe.receive_hit(info, null)
	kit.on_kill(h, foe)
	t.check(foe.killer_tag == &"servant" and is_equal_approx(kit.gauge.value, 2.5), "Âmes : un ennemi achevé par un serviteur rapporte la moitié (%.1f)" % kit.gauge.value)
	await t._cleanup(world)
	Servant.clear_corpses()


func _check_legion() -> void:
	await _setup()
	var kit := h.kit as FaucheuseKit
	var big := _grunt(160.0, 1000)
	await t._frames(2)
	big.set_physics_process(false)
	var before: int = kit.double_count(h)
	kit.ultimate(h)
	var during: int = kit.double_count(h)
	kit.gauge.add(100.0)
	var both: int = kit.double_count(h)
	kit.gauge.reset()
	await t._frames(roundi(FaucheuseKit.ULT_TIME * 60.0) + 30)
	var lost: int = 1000 - big.health.hp
	var expected: int = FaucheuseKit.DEVOUR_BITES * roundi(FaucheuseKit.STD * FaucheuseKit.DEVOUR_PCT)
	t.check(before == 0 and during == 2 and both == 3, "Légion spectrale : doubles 0 / 2 pendant l'ultime / 3 avec l'Éveil")
	t.check(lost == expected and kit.ult_time == 0.0,
		"Légion spectrale : le Dévoreur mord 4 fois = 400 %% de l'attaque standard (%d PV, attendu %d), puis s'arrête" % [lost, expected])
	kit.ultimate(h)
	kit.clear_pending()
	var hp_before: int = big.health.hp
	await t._frames(120)
	t.check(kit.ult_time == 0.0 and big.health.hp == hp_before, "Légion spectrale : arrêtée au changement de salle (pas de morsure dans la salle suivante)")
	await t._cleanup(world)
