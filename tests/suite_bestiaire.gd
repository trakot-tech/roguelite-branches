extends RefCounted
## V2.4 (bestiaire) : dix espèces, variantes, afflictions du héros, composition des rencontres, état réseau.
## V2.6 (monde vivant) : corruption régionale, chasse entre créatures. V2.7 : quatre mini-chefs.

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const GRUNT: PackedScene = preload("res://scenes/enemies/grunt.tscn")

var t: Node
var world: Node2D
var h: Hero


func run(runner: Node) -> void:
	t = runner
	Bestiary.enabled = true
	_check_data()
	_check_compose()
	for kind: StringName in Bestiary.SPECIES:
		await _check_species(kind)
	await _check_net_view()
	await _check_variants()
	await _check_afflictions()
	await _check_scarabee()
	await _check_chevalier()
	await _check_sanglier_wall()
	await _check_spectre()
	await _check_parasite()
	await _check_rats_flee()
	_check_corruption()
	await _check_hunt()
	for mb: StringName in Bestiary.MINIBOSSES:
		await _check_miniboss(mb)
	await _check_patriarche_howl()
	_check_horde()
	await _check_polish()
	await _check_horde_perf()
	await _check_weapon_stage()
	Bestiary.enabled = false


func _setup(data: HeroData = SABREUR) -> void:
	world = t._make_world()
	h = t._spawn_hero(world, data, 100.0)
	h.facing = 1
	await t._frames(2)


func _beast(kind: StringName, x: float, variant: int = 0) -> Beast:
	var b := Bestiary.create(kind, variant)
	b.position = Vector2(x, t.FLOOR_Y)
	world.add_child(b)
	return b


func _check_data() -> void:
	t.check(Bestiary.SPECIES.size() == 10, "Bestiaire : dix espèces")
	var tiers: Dictionary = {}
	for k: StringName in Bestiary.SPECIES:
		tiers[int(Bestiary.SPECIES[k]["tier"])] = true
		t.check(NetSync.ENTITY_REGISTRY.has(k) and ResourceLoader.exists(Bestiary.script_path(k)), "Bestiaire : %s créable et répliqué" % k)
	t.check(tiers.size() == 4, "Bestiaire : quatre paliers (nature → indicible)")
	t.check(Bestiary.species_for_tier(0).size() == 4 and Bestiary.species_for_tier(3).size() == 10, "Bestiaire : chaque palier ajoute ses espèces")


func _check_compose() -> void:
	var spots: Array = [Vector2(400, 300), Vector2(800, 300), Vector2(1200, 300), Vector2(1600, 300)]
	var a: Dictionary = Bestiary.compose(spots, 2, 1234)
	var b: Dictionary = Bestiary.compose(spots, 2, 1234)
	t.check(str(a) == str(b), "Bestiaire : même graine, même rencontre")
	var worst: float = 0.0
	var any_beast: bool = false
	var grunt_always: bool = true
	for s: int in 60:
		var c: Dictionary = Bestiary.compose(spots, s % 4, s)
		var threat: float = (c["grunts"] as Array).size()
		for e: Dictionary in c["beasts"]:
			threat += float(Bestiary.SPECIES[e["kind"]]["threat"])
			any_beast = true
			if int(Bestiary.SPECIES[e["kind"]]["tier"]) > s % 4:
				t.check(false, "Bestiaire : espèce d'un palier trop haut (%s au palier %d)" % [e["kind"], s % 4])
		worst = maxf(worst, threat / spots.size())
		grunt_always = grunt_always and not (c["grunts"] as Array).is_empty()
	t.check(any_beast and worst <= 1.9, "Bestiaire : menace par poste bornée, plus forte en profondeur (max x%.2f d'un fantassin)" % worst)
	t.check(grunt_always, "Bestiaire : il reste toujours un fantassin V1")


## Chaque espèce : repère le héros, l'attaque après une préparation annoncée, le blesse ; meurt sous les coups.
func _check_species(kind: StringName) -> void:
	await _setup()
	var gap: Dictionary = {&"sanglier": 120.0, &"cerf_maudit": 120.0, &"spectre_abyssal": 120.0, &"araignee": 24.0, &"parasite": 100.0, &"chauve_souris": 60.0}
	var b := _beast(kind, 100.0 + float(gap.get(kind, 22.0)))
	h.health.max_hp = 999
	h.health.reset()
	var warned: bool = false
	var hurt: bool = false
	for i: int in 300:
		await t._frames(1)
		warned = warned or (b.phase == Enemy.Phase.WINDUP and not b.telegraph_rects().is_empty()) or (b.phase == Enemy.Phase.WINDUP and b.current != null and b.current.kind == &"volley")
		if h.health.hp < h.health.max_hp:
			hurt = true
			break
	t.check(warned, "Bestiaire %s : attaque annoncée" % kind)
	t.check(hurt, "Bestiaire %s : le coup blesse le héros (%d)" % [kind, h.health.max_hp - h.health.hp])
	var died: Array = []
	b.defeated.connect(func(_e: Enemy) -> void: died.append(true))
	b.intangible = false
	for i: int in 80:
		var info := DamageInfo.from_player(1, 12, &"test")
		info.tag = SabreurKit.GUARD_BREAK
		b.receive_hit(info, h)
		await t._frames(1)
		if not b.is_alive():
			break
	t.check(died.size() == 1, "Bestiaire %s : vaincu une seule fois" % kind)
	await t._cleanup(world)


func _check_net_view() -> void:
	await _setup()
	var src := _beast(&"loup", 300.0, Beast.Variant.GIVRE)
	await t._frames(2)
	var view: Beast = Bestiary.create(&"loup")
	view.process_mode = Node.PROCESS_MODE_DISABLED
	world.add_child(view)
	view.apply_net_state(src.net_state())
	t.check(view.variant == Beast.Variant.GIVRE and view.global_position == src.global_position and view.health.max_hp == src.health.max_hp,
		"Bestiaire : l'invité voit la même créature (variante, position, PV)")
	await t._cleanup(world)


func _check_variants() -> void:
	await _setup()
	var normal := _beast(&"loup", 600.0) as Loup
	var elite := _beast(&"loup", 800.0, Beast.Variant.ELITE)
	var foudre := _beast(&"loup", 1000.0, Beast.Variant.FOUDRE) as Loup
	await t._frames(1)
	t.check(elite.health.max_hp == normal.health.max_hp * 2 and elite.damage_mult > 1.2 and elite.body_size.x > normal.body_size.x, "Bestiaire : élite plus robuste, plus forte, plus grande")
	t.check(foudre.bite.windup < normal.bite.windup and foudre.move_speed > normal.move_speed, "Bestiaire : foudre plus vive")
	t.check(normal.attack_element() == &"" and _beast(&"araignee", 1400.0).attack_element() == &"poison", "Bestiaire : l'araignée empoisonne, le loup normal non")
	await t._cleanup(world)


func _check_afflictions() -> void:
	await _setup()
	h.health.max_hp = 200
	h.health.reset()
	h.receive_hit(DamageInfo.make(5, &"t", Vector2.ZERO, &"feu"), null)
	var after_hit: int = h.health.hp
	await t._frames(150)
	t.check(h.health.hp < after_hit and h.afflictions.is_empty(), "Bestiaire : brûlure, le héros perd des PV peu à peu (%d) puis elle cesse" % (after_hit - h.health.hp))
	h.receive_hit(DamageInfo.make(5, &"t", Vector2.ZERO, &"glace"), null)
	t.check(h.slow_time > 1.0 and h.movement_state().size() >= 33 and is_equal_approx(float(h.movement_state()[28]), h.slow_time), "Bestiaire : givre, le héros est ralenti (prédit aussi chez l'invité)")
	await t._frames(40)
	var x0: float = h.position.x
	h.intent.move = 1.0
	await t._frames(30)
	var slow_run: float = h.position.x - x0
	await t._frames(60)
	x0 = h.position.x
	await t._frames(30)
	h.intent.move = 0.0
	t.check(slow_run < (h.position.x - x0) * 0.8, "Bestiaire : ralenti, il court moins loin (%.0f contre %.0f px)" % [slow_run, h.position.x - x0])
	h.health.hp = 2
	h.health.grant_invulnerability(0.0)
	h.receive_hit(DamageInfo.make(1, &"t", Vector2.ZERO, &"poison"), null)
	await t._frames(60)
	t.check(h.is_dead() and h.afflictions.is_empty(), "Bestiaire : le poison peut achever un héros affaibli")
	await t._cleanup(world)


func _check_scarabee() -> void:
	await _setup()
	var s := _beast(&"scarabee", 400.0)
	s.facing = -1
	await t._frames(1)
	var hp0: int = s.health.hp
	s.receive_hit(DamageInfo.from_player(1, 20, &"t"), h)
	var front: int = hp0 - s.health.hp
	hp0 = s.health.hp
	var behind := Node2D.new()
	world.add_child(behind)
	behind.global_position = s.global_position + Vector2(40, 0)
	s.receive_hit(DamageInfo.from_player(1, 20, &"t"), behind)
	var back: int = hp0 - s.health.hp
	t.check(front <= 4 and back >= 30, "Bestiaire scarabée : carapace de face (%d), abdomen de dos (%d)" % [front, back])
	await t._cleanup(world)


func _check_chevalier() -> void:
	await _setup()
	var k := _beast(&"chevalier_dechu", 160.0) as ChevalierDechu
	for i: int in 20:
		await t._frames(1)
		if k.is_guarding():
			break
	k.phase = Enemy.Phase.IDLE
	var hp0: int = k.health.hp
	k.receive_hit(DamageInfo.from_player(1, 20, &"t"), h)
	t.check(hp0 - k.health.hp <= 3 and k.current == k.riposte, "Bestiaire chevalier : garde de face puis riposte")
	k.phase = Enemy.Phase.IDLE
	k.current = null
	hp0 = k.health.hp
	var brk := DamageInfo.from_player(1, 20, &"t")
	brk.tag = SabreurKit.GUARD_BREAK
	k.receive_hit(brk, h)
	t.check(hp0 - k.health.hp == 20, "Bestiaire chevalier : le coup lourd passe la garde")
	await t._cleanup(world)


func _check_sanglier_wall() -> void:
	await _setup()
	h.position.x = 600.0
	var wall := StaticBody2D.new()
	var col := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(10, 80)
	col.shape = shape
	wall.add_child(col)
	wall.collision_layer = Combat.WORLD_MASK
	wall.position = Vector2(560, t.FLOOR_Y - 40)
	world.add_child(wall)
	var s := _beast(&"sanglier", 420.0)
	var stunned: bool = false
	for i: int in 240:
		await t._frames(1)
		if s.phase == Enemy.Phase.STAGGER and s.phase_time > 0.8:
			stunned = true
			break
	t.check(stunned and h.health.hp == h.health.max_hp, "Bestiaire sanglier : la charge s'écrase contre le mur, il reste étourdi")
	await t._cleanup(world)


func _check_spectre() -> void:
	await _setup()
	var s := _beast(&"spectre_abyssal", 220.0) as SpectreAbyssal
	var seen: bool = false
	var arrived: bool = false
	for i: int in 240:
		await t._frames(1)
		if s.phase == Enemy.Phase.WINDUP and s.current == s.blink:
			seen = true
			var hp0: int = s.health.hp
			s.receive_hit(DamageInfo.from_player(1, 10, &"t"), h)
			t.check(s.health.hp == hp0, "Bestiaire spectre : intangible pendant la traversée")
			while s.phase == Enemy.Phase.WINDUP:
				await t._frames(1)
			arrived = absf(s.global_position.x - s.aim_point.x) < 1.0 and not s.intangible
			break
	t.check(seen and arrived, "Bestiaire spectre : réapparaît sur la marque annoncée, de nouveau vulnérable")
	await t._cleanup(world)


func _check_parasite() -> void:
	await _setup()
	h.position.x = -400.0
	var host: Enemy = GRUNT.instantiate()
	host.position = Vector2(500, t.FLOOR_Y)
	world.add_child(host)
	var p := _beast(&"parasite", 560.0) as Parasite
	await t._frames(10)
	t.check(p.host == host and is_equal_approx(host.damage_mult, Parasite.BOOST), "Bestiaire parasite : s'attache à une créature voisine et la renforce")
	for i: int in 10:
		p.receive_hit(DamageInfo.from_player(1, 10, &"t"), h)
	await t._frames(2)
	t.check(not p.is_alive() and is_equal_approx(host.damage_mult, 1.0), "Bestiaire parasite : le tuer coupe le renfort")
	await t._cleanup(world)


func _check_rats_flee() -> void:
	await _setup()
	var r := _beast(&"rat_geant", 180.0)
	await t._frames(3)
	r.receive_hit(DamageInfo.from_player(1, 3, &"t"), h)
	await t._frames(20)
	t.check(r.position.x > 185.0 and r.facing == 1, "Bestiaire rat : seul et blessé, il fuit")
	await t._frames(int(RatGeant.FLEE_MAX * 60.0) + 30)
	t.check(not r._fleeing, "Bestiaire rat : la fuite ne dure pas (au plus %.1f s), puis il fait face" % RatGeant.FLEE_MAX)
	await t._cleanup(world)


func _check_corruption() -> void:
	var w := WorldState.new()
	t.check(w.corruption_of("A") == 10 and w.corruption_of("B") == 20, "Corruption : valeurs de départ par région")
	for i: int in 30:
		w.shift_corruption("A", 6)
	t.check(w.corruption_of("A") == WorldState.CORRUPTION_BEGINNER_CAP, "Corruption : plafonnée pendant les premières expéditions (%d)" % w.corruption_of("A"))
	w.expeditions_completed = 10
	for i: int in 30:
		w.shift_corruption("A", 6)
	t.check(w.corruption_of("A") == 100, "Corruption : bornée à 100")
	w.shift_corruption("A", -500)
	t.check(w.corruption_of("A") == 0, "Corruption : bornée à 0")
	w.corruption["B"] = 63
	var back := WorldState.from_dict(w.to_dict())
	t.check(back.corruption_of("B") == 63 and WorldState.from_dict({}).corruption_of("A") == 10, "Corruption : sauvegardée ; monde V1 = valeurs de départ")
	t.check(WorldState.corruption_stage(10) == "stable" and WorldState.corruption_stage(30) == "contaminée" and WorldState.corruption_stage(60) == "corrompue" and WorldState.corruption_stage(80) == "abyssale",
		"Corruption : quatre stades")
	var spots: Array = []
	for i: int in 12:
		spots.append(Vector2(300 + i * 200, 300))
	var clean: int = 0
	var tainted: int = 0
	for s: int in 40:
		for e: Dictionary in Bestiary.compose(spots, 1, s, 0)["beasts"]:
			clean += 1 if int(e["variant"]) == Beast.Variant.CORROMPU else 0
		for e: Dictionary in Bestiary.compose(spots, 1, s, 90)["beasts"]:
			tainted += 1 if int(e["variant"]) == Beast.Variant.CORROMPU else 0
	t.check(clean == 0 and tainted > 20, "Corruption : région saine sans créature corrompue, région abyssale qui en compte beaucoup (%d)" % tainted)
	t.check(Bestiary.tier_for(1, 60) == 1 and Bestiary.tier_for(1, 10) == 0, "Corruption : une région corrompue fait monter le palier")


func _check_hunt() -> void:
	await _setup()
	h.position.x = -2000.0
	var wolf := _beast(&"loup", 400.0)
	var rat := _beast(&"rat_geant", 470.0)
	var hp0: int = rat.health.hp
	for i: int in 240:
		await t._frames(1)
		if rat.health.hp < hp0:
			break
	t.check(rat.health.hp < hp0, "Monde vivant : le loup chasse le rat sans héros en vue")
	t.check(rat.last_hit_by.is_empty(), "Monde vivant : aucun joueur crédité (pas de récompense sans participation)")
	t.check(TestArena.kill_threat(rat) > 0.0 and TestArena.kill_threat(wolf) > TestArena.kill_threat(rat), "Récompenses : un loup vaut plus qu'un rat")
	await t._cleanup(world)


func _check_miniboss(kind: StringName) -> void:
	await _setup()
	h.health.max_hp = 999
	h.health.reset()
	var b := _beast(kind, 160.0)
	await t._frames(1)
	t.check(NetSync.ENTITY_REGISTRY.has(kind) and b.health.max_hp >= 250, "Mini-chef %s : créé, répliqué, robuste (%d PV)" % [kind, b.health.max_hp])
	var hurt: bool = false
	for i: int in 360:
		await t._frames(1)
		if h.health.hp < h.health.max_hp:
			hurt = true
			break
	t.check(hurt, "Mini-chef %s : attaque le héros" % kind)
	await t._cleanup(world)


func _check_patriarche_howl() -> void:
	await _setup()
	h.health.max_hp = 999
	h.health.reset()
	var p := _beast(&"patriarche", 200.0) as Patriarche
	await t._frames(2)
	p.health.hp = int(p.health.max_hp * 0.7)
	var wolves: int = 0
	for i: int in 200:
		await t._frames(1)
		wolves = 0
		for n: Node in world.get_children():
			if n is Loup and n != p:
				wolves += 1
		if wolves >= 2:
			break
	t.check(wolves == 2, "Mini-chef Patriarche : son hurlement appelle deux loups")
	p.receive_hit(DamageInfo.from_player(1, 9999, &"t"), h)
	await t._frames(3)
	var left: int = 0
	for n: Node in world.get_children():
		if n is Loup and n != p and not n.is_queued_for_deletion():
			left += 1
	t.check(left == 0, "Mini-chef Patriarche : sa meute appelée fuit à sa chute")
	await t._cleanup(world)


func _check_horde() -> void:
	var spots: Array = []
	for i: int in 20:
		spots.append(Vector2(300 + i * 150, 300))
	var hordes: int = 0
	var capped: bool = true
	var calm: int = 0
	for s: int in 60:
		var f: Dictionary = Bestiary.compose(spots, 2, s, 90)
		hordes += 1 if f["horde"] else 0
		capped = capped and (f["beasts"] as Array).size() <= Bestiary.MAX_BEASTS
		calm += 1 if Bestiary.compose(spots, 2, s, 20)["horde"] else 0
	t.check(hordes >= 20 and calm == 0, "Horde : fréquente dans une région abyssale (%d / 60), jamais dans une région saine" % hordes)
	t.check(capped, "Horde : jamais plus de %d créatures par secteur" % Bestiary.MAX_BEASTS)


func _check_polish() -> void:
	await _setup()
	h.health.max_hp = 999
	h.health.reset()
	var wolf := _beast(&"loup", 150.0)
	var before: int = int(Sfx.played.get(&"growl", 0))
	var squashed: bool = false
	for i: int in 240:
		await t._frames(1)
		if wolf.phase == Enemy.Phase.WINDUP and wolf.windup_progress() > 0.5:
			squashed = squashed or wolf._anim_transform().get_scale().y < 0.99
		if int(Sfx.played.get(&"growl", 0)) > before and squashed:
			break
	t.check(int(Sfx.played.get(&"growl", 0)) > before, "Finitions : le loup grogne quand il prépare une attaque")
	t.check(squashed, "Finitions : le corps se ramasse pendant la préparation (animation)")
	var died: int = int(Sfx.played.get(&"beast_die", 0))
	wolf.receive_hit(DamageInfo.from_player(1, 9999, &"t"), h)
	t.check(int(Sfx.played.get(&"beast_die", 0)) == died + 1, "Finitions : un cri de mort, une seule fois")
	await t._cleanup(world)


## Performances (V2.8) : une horde de 12 créatures variées + 2 mini-chefs. Temps de calcul par image mesuré en mode
## sans affichage (calcul du jeu seul, rendu non compté) : la cible de 60 images/s laisse 16,7 ms par image.
func _check_horde_perf() -> void:
	await _setup()
	h.health.max_hp = 99999
	h.health.reset()
	var kinds: Array = Bestiary.SPECIES.keys()
	for i: int in 12:
		_beast(kinds[i % kinds.size()], 220.0 + i * 40.0, [0, 1, 2, 3, 4, 5][i % 6])
	_beast(&"patriarche", 760.0)
	_beast(&"chevalier_sans_ame", 820.0)
	await t._frames(30)
	# Les tests tournent sans attente entre les images (--fixed-fps) : l'écart entre deux images = le temps de calcul.
	var samples: Array[float] = []
	var last: int = Time.get_ticks_usec()
	for i: int in 300:
		await t._frames(1)
		var now: int = Time.get_ticks_usec()
		samples.append((now - last) / 1000.0)
		last = now
	samples.sort()
	var mean: float = 0.0
	for v: float in samples:
		mean += v
	mean /= samples.size()
	var p95: float = samples[int(samples.size() * 0.95)]
	print("  mesure Horde : 14 créatures, %.2f ms par image en moyenne, 95e centile %.2f ms, pire %.2f ms" % [mean, p95, samples[-1]])
	t.check(p95 < 16.7, "Performances : horde de 14 créatures, 95 %% des images calculées en moins de 16,7 ms (%.2f ms)" % p95)
	await t._cleanup(world)


func _check_weapon_stage() -> void:
	await _setup()
	h.progress_summary = {"weapon": 2}
	h.refresh_stats()
	var s: Dictionary = h.net_state()
	t.check(h.weapon_stage() == 2 and int(s.get("ws", 0)) == 2, "Arme : stade Ascendant visible et transmis en coop")
	var view: Hero = t._spawn_hero(world, SABREUR, 200.0)
	view._weapon_view = 0
	view.apply_net_state(s, func(_id: StringName) -> HeroData: return SABREUR)
	t.check(view._weapon_view == 2, "Arme : l'autre joueur voit le même stade")
	await t._cleanup(world)
