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
	_check_paths_data()
	await _check_path_skills()
	await _check_voie_rendu()
	await _check_voie_actives()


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
	t.check(SabreurKit.combo_total() == 43, "Sabreur : budget validé des quatre appuis (43)")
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
	for i: int in 4:
		await _press("attack_pressed")
		await t._frames(18)
	t.check(d.total_damage == FaucheuseKit.combo_total(), "Moisson : quatre coups enchaînés, %d dégâts (attendu %d)" % [d.total_damage, FaucheuseKit.combo_total()])
	await t._frames(40)
	# T seul utilise maintenant la tornade. Une Guillotine liée conserve sa
	# charge historique : commencer par C, puis T avant expiration du lien.
	await _press("attack_pressed")
	await t._frames(18)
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
	t.check(kit._d(h, 1.0) == roundi(FaucheuseKit.STD * 1.3) and is_equal_approx(kit.move_mult(h), 1.15),
		"Âmes : Éveillée = dégâts +30 %%, déplacement +15 %% (%d, ×%.2f)" % [kit._d(h, 1.0), kit.move_mult(h)])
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
	h.ultimate_charge = Hero.ULTIMATE_CHARGE_MAX
	t.check(h.try_ultimate() and h.ultimate_charge == 0.0, "Légion spectrale : lancement équipé et jauge consommée")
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
	h.ultimate_cd.reset()
	h.ultimate_charge = Hero.ULTIMATE_CHARGE_MAX
	t.check(h.try_ultimate(), "Légion spectrale : nouvelle activation avant le changement de salle")
	kit.clear_pending()
	var hp_before: int = big.health.hp
	await t._frames(120)
	t.check(kit.ult_time == 0.0 and big.health.hp == hp_before, "Légion spectrale : arrêtée au changement de salle (pas de morsure dans la salle suivante)")
	await t._cleanup(world)


# --- V3.4a : voies et compétences ---------------------------------------------------------

func _skills(path: StringName, upto: int) -> Dictionary:
	var nodes: Array = []
	for n: Dictionary in ProgressDefs.TREES[&"faucheuse"]:
		if n["path"] == path and int(n["rank"]) <= upto:
			nodes.append(n["id"])
	return {"nodes": nodes, "path": path, "weapon": 0}


func _check_paths_data() -> void:
	var tree: Array = ProgressDefs.TREES[&"faucheuse"]
	var per_path: Dictionary = {}
	var all_cost_one: bool = true
	for n: Dictionary in tree:
		per_path[n["path"]] = int(per_path.get(n["path"], 0)) + 1
		all_cost_one = all_cost_one and int(n["cost"]) == 1
	t.check(tree.size() == 30 and per_path.size() == 3 and per_path.values().all(func(v: int) -> bool: return v == 10) and all_cost_one,
		"Voies : 30 compétences, 10 par voie, 1 point chacune")
	t.check(ProgressDefs.paths_of(&"faucheuse").size() == 3 and ProgressDefs.challenges_of(&"revenante").size() == 3
		and ProgressDefs.challenges_of(&"berserker").size() == 1, "Voies : 3 voies de la Faucheuse, 3 défis chacune ; le Sabreur garde 1 défi par voie")
	# Ancien profil (sans Faucheuse) : lu sans erreur, Faucheuse vide.
	var old := ProgressBook.sanitize({"gold": 5, "heroes": {"sabreur": {"xp": 100, "nodes": ["maitrise_katana"]}}})
	var fh := ProgressBook.hero(old, &"faucheuse")
	t.check(not fh.is_empty() and (fh["nodes"] as Array).is_empty() and int(fh["stats"][&"raises"]) == 0
		and (ProgressBook.hero(old, &"sabreur")["nodes"] as Array).has(&"maitrise_katana"), "Sauvegarde : un ancien profil se lit, Sabreur intact, Faucheuse vierge")
	# Voie verrouillée : pas de compétence ; un défi sur trois l'ouvre.
	var book := ProgressBook.fresh()
	ProgressBook.add_rewards(book, &"faucheuse", ProgressDefs.LEVEL_XP[9], 0, 0)
	var locked := ProgressBook.unlock_node(book, &"faucheuse", &"corps_spectral")
	var opened := ProgressBook.add_rewards(book, &"faucheuse", 0, 0, 0, {&"chief_flawless": 1})
	var first := ProgressBook.unlock_node(book, &"faucheuse", &"corps_spectral")
	var skip := ProgressBook.unlock_node(book, &"faucheuse", &"instinct_des_morts")
	t.check(not locked and opened.size() == 1 and opened[0] == &"revenante" and first and not skip,
		"Voies : compétence refusée tant que la voie est fermée ; un seul défi l'ouvre ; ordre 1 → 10 respecté")
	for n: Dictionary in tree:
		if n["path"] == &"revenante":
			ProgressBook.unlock_node(book, &"faucheuse", n["id"])
	ProgressBook.choose_path(book, &"faucheuse", &"revenante")
	var reread := ProgressBook.sanitize(book)
	t.check((ProgressBook.hero(reread, &"faucheuse")["nodes"] as Array).size() == 10 and ProgressBook.free_points(reread, &"faucheuse") == 0,
		"Sauvegarde : 10 compétences relues (voie restaurée avant les talents), niveau 10 = une voie complète")
	t.check(ProgressDefs.stage_for(0) == 0 and ProgressDefs.stage_for(3) == 1 and ProgressDefs.stage_for(6) == 2 and ProgressDefs.stage_for(9) == 2 and ProgressDefs.stage_for(10) == 3,
		"Stades : Initiation 0, Disciple 3, Maîtrise 6, Apogée 10")
	var other := {"nodes": _skills(&"revenante", 10)["nodes"], "path": &"moissonneuse"}
	t.check(ProgressDefs.active_skills(&"faucheuse", other).is_empty(), "Voies : les compétences d'une autre voie que la voie active n'agissent pas")


func _check_path_skills() -> void:
	# Revenante
	await _setup()
	var kit := h.kit as FaucheuseKit
	kit.gauge.reset()
	var base_move: float = kit.move_mult(h)
	h.progress_summary = _skills(&"revenante", 10)
	var skilled_move: float = kit.move_mult(h)
	kit.gauge.add(50.0)
	kit.on_hurt(h, 1)
	t.check(is_equal_approx(skilled_move, base_move + 0.10) and is_equal_approx(50.0 - kit.gauge.value, 7.5),
		"Revenante : +10 %% déplacement, pertes d'âmes -25 %% (10 → %.1f)" % (50.0 - kit.gauge.value))
	kit.gauge.reset()
	kit.on_perfect_dodge(h)
	t.check(is_equal_approx(kit.gauge.value, 4.0) and is_equal_approx(kit.dodge_cooldown(h, 0.7), 0.5) and is_equal_approx(kit.perfect_guard_bonus(h), 0.05),
		"Revenante : esquive parfaite +4 âmes, Pas spectral 0,5 s, défense parfaite +50 ms")
	kit.gauge.add(100.0)
	t.check(kit.double_count(h) == 2, "Revenante : Omniprésence, 2 doubles pendant l'Éveil (%d)" % kit.double_count(h))
	await t._cleanup(world)
	# Moissonneuse
	await _setup()
	kit = h.kit as FaucheuseKit
	h.progress_summary = _skills(&"moissonneuse", 10)
	var g := _grunt(140.0, 100)
	await t._frames(2)
	g.set_physics_process(false)
	g.health.hp = 14
	t.check(kit.can_execute(h), "Moissonneuse : exécution possible à 14 %% des PV (seuil 15 %%)")
	h.health.hp = 50
	kit.gauge.reset()
	kit.execute(h)
	t.check(h.health.hp == 50 + roundi(h.health.max_hp * 0.03) and is_equal_approx(kit.gauge.value, 5.0),
		"Moissonneuse : exécution = +3 %% PV et +5 âmes (PV %d, âmes %.0f)" % [h.health.hp, kit.gauge.value])
	await t._cleanup(world)
	await _setup()
	kit = h.kit as FaucheuseKit
	h.progress_summary = _skills(&"moissonneuse", 1)
	var b := _grunt(140.0, 1000)  # n'attaque pas (repos infini) ; sa physique tourne : le saignement s'écoule
	await t._frames(2)
	await _press("attack_pressed")
	await t._frames(2)
	var bleeding: bool = b.has_status(&"saignement")
	var hp_after_hit: int = b.health.hp
	await t._frames(200)
	var bled: int = hp_after_hit - b.health.hp
	t.check(bleeding and bled >= 2 and bled <= 3, "Moissonneuse : Lame sanguinaire, saignement de 30 %% de l'attaque de base en 3 s (%d PV)" % bled)
	await t._cleanup(world)
	# Nécromancienne
	await _setup()
	Servant.clear_corpses()
	kit = h.kit as FaucheuseKit
	h.progress_summary = _skills(&"necromancienne", 7)
	await _dead_grunt(140.0, 100)
	kit.zone(h)
	await t._frames(2)
	var sv: Array[Servant] = Servant.of_slot(h.get_tree(), h.player_slot)
	t.check(not sv.is_empty() and sv[0].health.max_hp == 96 and kit.capacity(h) == 3 and is_equal_approx(kit.servant_damage_mult(h), 1.15),
		"Nécromancienne : serviteur +20 %% PV (%d), +15 %% dégâts, 3 places avec Armée éternelle" % (sv[0].health.max_hp if not sv.is_empty() else -1))
	kit.gauge.reset()
	var killer := _grunt(400.0, 50)
	await t._frames(1)
	if not sv.is_empty():
		sv[0].receive_hit(DamageInfo.make(9999, &"test", Vector2.ZERO), killer)
	t.check(is_equal_approx(kit.gauge.value, 3.0), "Nécromancienne : serviteur tué par un ennemi = +3 âmes (%.0f)" % kit.gauge.value)
	await _dead_grunt(150.0, 100)
	kit.zone(h)
	await t._frames(2)
	sv = Servant.of_slot(h.get_tree(), h.player_slot)
	kit.gauge.reset()
	if not sv.is_empty():
		sv[0].receive_hit(DamageInfo.make(9999, &"test", Vector2.ZERO), null)
	t.check(not sv.is_empty() and kit.gauge.value == 0.0, "Nécromancienne : mort sans ennemi (vide, fin de salle) = aucune âme")
	h.progress_summary = {"nodes": h.progress_summary["nodes"], "path": &"revenante"}
	t.check(kit.capacity(h) == 2, "Nécromancienne : changer de voie coupe Armée éternelle (2 places)")
	await t._cleanup(world)
	Servant.clear_corpses()


## Passe par le rendu normal du héros. Le test lit les paramètres, sans lire d'image du GPU.
func _check_voie_rendu() -> void:
	var mask := SpriteArt.voie_mask()
	var sheet: Texture2D = load(SpriteCatalog.SHEETS[&"faucheuse"]["tex"]) as Texture2D
	t.check(mask != null and sheet != null and mask.get_size() == sheet.get_size(),
		"Faucheuse : masque de voie chargé aux dimensions de la planche")
	if mask == null:
		return
	await _setup()
	h.set_physics_process(false)
	h.state = Hero.State.NORMAL
	h.velocity = Vector2.ZERO
	var kit := h.kit as FaucheuseKit
	for path: StringName in [&"necromancienne", &"moissonneuse", &"revenante"]:
		var stages_ok := true
		for awake: bool in [false, true]:
			kit.gauge.reset()
			if awake:
				kit.gauge.add(100.0)
			for stage: int in range(4):
				var count: int = [0, 3, 6, 10][stage]
				h.progress_summary = _skills(path, count)
				h.facing = -1 if awake else 1
				h.sprite_drawn = false
				h.queue_redraw()
				await t._frames(2)
				stages_ok = stages_ok and h.sprite_drawn and kit.path_stage(h) == stage
				var layer: Node2D = h.art._layer
				if stage == 0:
					# Sans voie : calque de palette en mode « liseré seul » (contre-jour de nuit, 18/12).
					stages_ok = stages_ok and _rim_only(layer)
				else:
					var mat := layer.material as ShaderMaterial
					var color: Color = ProgressDefs.PATHS[path]["color"]
					if awake:
						color = color.lightened(0.18)
					stages_ok = stages_ok and layer.visible and mat != null and mat.shader == HeroArt.VOIES
					if mat != null and mat.shader == HeroArt.VOIES:
						stages_ok = stages_ok and mat.get_shader_parameter("stage") == stage
						stages_ok = stages_ok and (mat.get_shader_parameter("voie_color") as Color).is_equal_approx(color)
						stages_ok = stages_ok and is_equal_approx(mat.get_shader_parameter("intensity"),
							HeroArt.VOIE_AWAKE if awake else HeroArt.VOIE_NORMAL)
					stages_ok = stages_ok and h.art._frame[1] == (&"awake_idle" if awake else &"idle")
					stages_ok = stages_ok and h.art._frame[3] == awake
		t.check(stages_ok, "Faucheuse : rendu %s, quatre stades × normal/éveillé" % path)

	h.progress_summary = {}
	kit.apply_net_state({"pa": &"revenante", "st": 3})
	h.queue_redraw()
	await t._frames(2)
	t.check(h.art._layer.visible and kit.path_stage(h) == 3,
		"Faucheuse : le matériau suit la voie et le stade répliqués")
	kit.apply_net_state({})
	h.queue_redraw()
	await t._frames(2)
	t.check(_rim_only(h.art._layer), "Faucheuse : une ancienne trame sans voie retire le calque des voies (liseré seul)")
	await t._cleanup(world)


## V3.4b — bouton de voie : 5 compétences actives, recharges propres, refus sans effet possible.
func _check_voie_actives() -> void:
	# Sans compétence de rang 8 ou 9 : le bouton ne fait rien.
	await _setup()
	var kit := h.kit as FaucheuseKit
	h.progress_summary = _skills(&"moissonneuse", 7)
	t.check(kit.voie_skill(h) == &"" and not h.try_voie(), "Voie : sans compétence active, le bouton ne fait rien")
	await t._cleanup(world)
	# Moissonneuse : Tempête de sang (voie seule), Pacte sanguinaire (haut + voie).
	await _setup()
	kit = h.kit as FaucheuseKit
	h.progress_summary = _skills(&"moissonneuse", 9)
	var g := _grunt(140.0, 1000)
	await t._frames(2)
	var hp0: int = g.health.hp
	h.intent.voie_pressed = true
	await t._frames(1)
	h.intent.voie_pressed = false
	var storm_cd: float = kit.voie_cooldown(&"tempete_de_sang")
	await t._frames(40)
	var dealt: int = hp0 - g.health.hp
	t.check(storm_cd > 0.0 and dealt >= 3 * FaucheuseKit.dmg(FaucheuseKit.STORM_PCT) * 0.9,
		"Moissonneuse : Tempête de sang, 3 tours de faux (%d dégâts, recharge %.1f s)" % [dealt, storm_cd])
	t.check(not h.try_voie(), "Voie : en recharge, le bouton est refusé")
	t.check(kit.voie_skill(h, true) == &"pacte_sanguinaire" and kit.voie_skill(h) == &"tempete_de_sang", "Voie : haut + voie = compétence de rang 9")
	var base_dmg: int = kit._d(h, 1.0)
	h.health.hp = h.health.max_hp
	t.check(h.try_voie(true) and h.health.hp == h.health.max_hp - roundi(h.health.max_hp * 0.10) and kit._d(h, 1.0) == roundi(base_dmg * 1.35),
		"Moissonneuse : Pacte sanguinaire, -10 %% PV et +35 %% dégâts (%d → %d)" % [base_dmg, kit._d(h, 1.0)])
	kit._voie_cd.clear()
	kit.pact_time = 0.0
	h.health.hp = roundi(h.health.max_hp * 0.10)
	t.check(not h.try_voie(true) and h.health.hp == roundi(h.health.max_hp * 0.10), "Moissonneuse : le Pacte n'est jamais mortel (refusé à 10 % des PV)")
	kit.pact_time = 5.0
	kit._voie_cd[&"tempete_de_sang"] = 3.0
	kit.reset_run(h)
	t.check(kit.pact_time == 0.0 and kit.voie_cooldown(&"tempete_de_sang") == 0.0, "Voie : retour au refuge, bonus et recharges effacés ensemble")
	await t._cleanup(world)
	# Nécromancienne : Rituel funéraire (soin 30 %, +20 % dégâts des serviteurs) ; refusé sans serviteur.
	await _setup()
	Servant.clear_corpses()
	kit = h.kit as FaucheuseKit
	h.progress_summary = _skills(&"necromancienne", 9)
	t.check(kit.voie_skill(h) == &"rituel_funeraire" and not h.try_voie() and kit.voie_cooldown(&"rituel_funeraire") == 0.0,
		"Nécromancienne : Rituel refusé sans serviteur (recharge non consommée)")
	await _dead_grunt(140.0, 100)
	kit.zone(h)
	await t._frames(1)
	var mine := Servant.of_slot(h.get_tree(), h.player_slot)
	var mult0: float = kit.servant_damage_mult(h)
	if not mine.is_empty():
		mine[0].health.hp = 10
	h.cancel_act()
	h.state = Hero.State.NORMAL
	var ok: bool = h.try_voie()
	t.check(ok and not mine.is_empty() and mine[0].health.hp == 10 + roundi(mine[0].health.max_hp * 0.30)
		and is_equal_approx(kit.servant_damage_mult(h), mult0 + 0.20),
		"Nécromancienne : Rituel funéraire, serviteurs soignés de 30 %% et +20 %% de dégâts")
	await t._cleanup(world)
	Servant.clear_corpses()
	# Revenante : Permutation (double posé, puis échange) et Traversée (à travers les ennemis, pas les murs).
	await _setup()
	kit = h.kit as FaucheuseKit
	h.progress_summary = _skills(&"revenante", 9)
	var start := h.global_position
	t.check(h.try_voie() and kit._anchor == start, "Revenante : 1er appui, un double reste sur place")
	h.global_position = start + Vector2(60, 0)
	await t._frames(30)
	h.cancel_act()
	h.state = Hero.State.NORMAL
	t.check(h.try_voie() and h.global_position.distance_to(start) < 1.0 and not kit._anchor.is_finite()
		and kit.voie_cooldown(&"permutation_spectrale") > 1.0,
		"Revenante : 2e appui, elle reprend la place du double (recharge complète)")
	await t._cleanup(world)
	await _setup()
	kit = h.kit as FaucheuseKit
	h.progress_summary = _skills(&"revenante", 9)
	var foe := _grunt(150.0, 1000)
	await t._frames(2)
	var x0: float = h.global_position.x
	var foe_hp: int = foe.health.hp
	var crossed: bool = h.try_voie(true)
	t.check(crossed and h.global_position.x > foe.global_position.x and h.global_position.x - x0 <= FaucheuseKit.CROSS_RANGE + 0.5
		and foe.health.hp < foe_hp,
		"Revenante : Traversée des mondes, elle passe derrière l'ennemi et le frappe (%.0f px)" % (h.global_position.x - x0))
	kit._voie_cd.clear()
	h.velocity = Vector2(0, -300)
	await t._frames(3)
	var airborne: bool = not h.is_on_floor()
	t.check(airborne and not h.try_voie(true) and not h.try_voie(), "Revenante : en l'air, ni Traversée ni double posé (jamais de retour au-dessus du vide)")
	await t._cleanup(world)
	# Les autres héros : le bouton ne fait rien.
	await _setup(SABREUR)
	t.check(not h.try_voie(), "Voie : le Sabreur n'a pas de compétence de voie")
	await t._cleanup(world)


## Calque de la Faucheuse sans voie : palette sans masque de régions, liseré de contre-jour actif.
func _rim_only(layer: Node2D) -> bool:
	var mat := layer.material as ShaderMaterial
	return layer.visible and mat != null and mat.shader == HeroArt.PALETTE \
		and mat.get_shader_parameter("has_regions") == false \
		and (mat.get_shader_parameter("rim") as Color).is_equal_approx(HeroArt.FAUCHEUSE_RIM)
