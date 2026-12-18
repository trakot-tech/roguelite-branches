extends RefCounted
## Juice (18/12) : secousse d'écran bornée, décroissante, coupée par « Secousses et flashs : désactivé » ;
## gel de pose purement visuel. Valeurs provisoires, à caler sur CB-20261218-09.


func run(t: Node) -> void:
	var mode := GameSettings.effects_mode
	GameSettings.effects_mode = 0
	Juice.reset()
	t.check(Juice.camera_offset(1.0 / 60.0) == Vector2.ZERO, "Juice : aucune secousse au repos")
	Juice.shake(10.0, 0.2)
	var peak := 0.0
	for i: int in 4:
		var o := Juice.camera_offset(1.0 / 60.0)
		peak = maxf(peak, maxf(absf(o.x), absf(o.y)))
	t.check(peak > 0.0 and peak <= Juice.MAX_SHAKE, "Juice : secousse visible et plafonnée (%s px)" % peak)
	for i: int in 20:
		Juice.camera_offset(1.0 / 60.0)
	t.check(Juice.camera_offset(1.0 / 60.0) == Vector2.ZERO, "Juice : la secousse s'éteint d'elle-même")
	GameSettings.effects_mode = 2
	Juice.shake(3.0, 0.2)
	t.check(Juice.camera_offset(1.0 / 60.0) == Vector2.ZERO, "Juice : réglage « désactivé » : aucune secousse")
	GameSettings.effects_mode = mode
	Juice.reset()
	var art := HeroArt.new()
	art.freeze(5)
	art.freeze(0)
	t.check(art._freeze_pending == 5 and art._freeze_until == -1, "Juice : la demande de gel attend le dessin (et un gel nul ne change rien)")
	# Contact avant que la pose d'attaque ne soit choisie : c'est la pose dessinée ensuite qui se fige.
	var now := Engine.get_physics_frames()
	var t1 := art._frozen_time(&"attack_1", 0.05)
	t.check(art._freeze_anim == &"attack_1" and art._freeze_until == now + 5 and is_equal_approx(t1, 0.05),
		"Juice : la pose d'attaque dessinée après le contact est celle qui se fige")
	t.check(is_equal_approx(art._frozen_time(&"attack_1", 0.30), 0.05), "Juice : pendant le gel, la pose ne bouge pas")
	t.check(art._frozen_time(&"run", 0.2) == 0.2 and art._freeze_until == -1, "Juice : changer d'animation lève le gel")
	var codes: Dictionary = {}
	for id: StringName in Juice.HITS:
		var v: Array = Juice.HITS[id]
		codes[int(v[0])] = true
		t.check(int(v[0]) > 0 and int(v[1]) >= 0 and int(v[1]) <= 4 and float(v[2]) <= Juice.MAX_SHAKE
			and int(v[3]) >= 0 and int(v[3]) <= 8 and int(v[4]) >= 0 and int(v[4]) <= 2,
			"Juice : valeurs bornées pour %s (gel ≤ 4 images, secousse ≤ 3 px)" % id)
	# Tableau CB-20261218-09 : le CCCC du Sabreur ne secoue qu'aux contacts 4 et 7, la Mage ne fige jamais le lanceur.
	t.check(float(Juice.HITS[&"sabreur_slash"][2]) == 0.0 and int(Juice.HITS[&"sabreur_slash"][1]) == 0
		and float(Juice.HITS[&"sab_c3b"][2]) == 2.0 and float(Juice.HITS[&"sab_c4c"][2]) == 3.0
		and int(Juice.HITS[&"sab_c4c"][1]) == 3, "Juice : CCCC du Sabreur, accents aux contacts 4 et 7 seulement")
	var mage_frozen := false
	for id: StringName in Juice.HITS:
		if String(id).begins_with("mage"):
			mage_frozen = mage_frozen or int(Juice.HITS[id][1]) > 0
	t.check(not mage_frozen, "Juice : tirs de la Mage, le lanceur n'est jamais figé")
	var info := DamageInfo.from_player(1, 5, &"sabreur_slash")
	info.juice = &"sab_c4c"
	t.check(info.copy().juice == &"sab_c4c", "Juice : la copie d'un coup garde son contact")
	t.check(codes.size() == Juice.HITS.size(), "Juice : codes réseau uniques")
	# Codes figés (transmis à l'invité) : on ajoute à la suite, on ne renumérote jamais.
	var frozen: Dictionary = {&"sabreur_slash": 1, &"sab_c3b": 2, &"sab_c4c": 3, &"sabreur_combo_launch": 4, &"sabreur_combo_slam": 5, &"sabreur_crescent": 6, &"sabreur_heavy": 7, &"sabreur_charged": 8, &"sabreur_upcut": 9, &"sabreur_plunge": 10, &"sabreur_wave": 11, &"sabreur_riposte": 12, &"sabreur_precision": 13, &"mage_bolt": 14, &"mage_c3b": 15, &"mage_c4a": 16, &"mage_c4b": 17, &"mage_nova": 18, &"mage_heavy": 19, &"mage_charged": 20, &"mage_burst": 21, &"mage_plunge": 22, &"fau_c1": 23, &"fau_c2": 24, &"fau_c3": 25, &"fau_c4": 26, &"faucheuse_moisson": 27, &"faucheuse_guillotine": 28, &"fau_ctt2": 29, &"faucheuse_rappel": 30, &"faucheuse_guillotine_chargee": 31, &"faucheuse_plongee": 32, &"faucheuse_crochet": 33, &"faucheuse_tornade": 34, &"faucheuse_execution": 35, &"faucheuse_riposte": 36}
	var same := true
	for id: StringName in frozen:
		same = same and Juice.HITS.has(id) and int(Juice.HITS[id][0]) == int(frozen[id])
	t.check(same, "Juice : codes réseau figés")
	t.check(Juice._entry(int(Juice.HITS[&"sabreur_heavy"][0])) == Juice.HITS[&"sabreur_heavy"] and Juice._entry(999) == Juice.DEFAULT_HIT,
		"Juice : un code reçu retrouve son coup, un code inconnu donne le retour par défaut")
	_sparks(t)
	await _vfx(t)
	await _finitions(t)


func _sparks(t: Node) -> void:
	var mode := GameSettings.effects_mode
	var root := Node2D.new()
	t.add_child(root)
	var target := Node2D.new()
	root.add_child(target)
	GameSettings.effects_mode = 0
	ImpactSparks.spawn(target, 43, 1)
	ImpactSparks.spawn(target, 1, 0)
	var made: Array = root.get_children().filter(func(n: Node) -> bool: return n is ImpactSparks)
	t.check(made.size() == 2 and (made[0] as ImpactSparks)._rays.size() == ImpactSparks.MAX_SPARKS
		and (made[1] as ImpactSparks)._rays.size() == ImpactSparks.MIN_SPARKS,
		"Éclats de contact : nombre selon les dégâts (5 à 19)")
	GameSettings.effects_mode = 2
	ImpactSparks.spawn(target, 43, 1)
	t.check(root.get_children().filter(func(n: Node) -> bool: return n is ImpactSparks).size() == 2,
		"Éclats de contact : aucun avec « Secousses et flashs : désactivé »")
	GameSettings.effects_mode = mode
	root.queue_free()


## Planches d'effets (art/vfx, PixelFX) : chargées, bien découpées, choisies selon le héros et la force du coup,
## coupées avec les effets, et posées par les vrais états des kits.
func _vfx(t: Node) -> void:
	var sound := true
	for id: StringName in VfxCatalog.SHEETS:
		var s: Dictionary = VfxCatalog.SHEETS[id]
		var tex := VfxBurst.texture(id)
		var size: Vector2i = s["frame"]
		var rows: int = ceili(float(s["frames"]) / float(s["columns"]))
		var pivot: Vector2 = s["pivot"]
		sound = sound and tex != null and tex.get_width() == size.x * int(s["columns"]) and tex.get_height() == size.y * rows \
			and pivot.x >= 0.0 and pivot.y >= 0.0 and pivot.x <= size.x + 8 and pivot.y <= size.y + 8 \
			and VfxBurst.duration(id) > 0.2 and VfxBurst.duration(id) <= 2.0
	t.check(sound and VfxCatalog.SHEETS.size() >= 9, "VFX : %d planches chargées, découpe et pivot cohérents, 0,2 à 2 s (mort de chef)" % VfxCatalog.SHEETS.size())
	var ids := {}
	for hero_id: String in ["sabreur", "mage", "faucheuse"]:
		var h := Hero.new()
		h.data = load("res://data/heroes/%s.tres" % hero_id)
		ids[hero_id] = [ImpactSparks.contact_vfx(h, 6), ImpactSparks.contact_vfx(h, 24)]
		h.free()
	t.check(ids == {"sabreur": [&"sab_hit", &"sab_crit"], "mage": [&"mage_hit", &"mage_burst"], "faucheuse": [&"fau_hit", &"fau_crit"]},
		"VFX : contact propre à chaque héros, grande planche pour les coups lourds %s" % [ids])
	var mode := GameSettings.effects_mode
	var root := Node2D.new()
	t.add_child(root)
	GameSettings.effects_mode = 2
	t.check(VfxBurst.play(root, &"sab_hit", Vector2.ZERO) == null, "VFX : aucune planche avec « Secousses et flashs : désactivé »")
	GameSettings.effects_mode = 0
	var fx := VfxBurst.play(root, &"sab_hit", Vector2(10.4, 20.6), true)
	t.check(fx != null and fx.global_position == Vector2(10, 21), "VFX : planche posée au pixel près")
	await t._frames(ceili(VfxBurst.duration(&"sab_hit") * 60.0) + 6)
	t.check(not is_instance_valid(fx), "VFX : la planche se libère seule à la fin")
	GameSettings.effects_mode = mode
	root.queue_free()
	var sab := SabreurKit.new()
	var hero := Hero.new()
	hero.facing = 1
	sab.locked_pose = &"sab_plant0"
	var slam: Array = sab.vfx_on_change(hero, &"", sab.vfx_key(hero))
	var mage := MageKit.new()
	hero.act = Hero.Act.CHARGE
	hero.act_time = 0.3
	var charge: Array = mage.art_vfx(hero)
	hero.free()
	t.check(slam.size() == 1 and slam[0][0] == &"sab_slam" and charge.size() == 1 and charge[0][0] == &"mage_charge",
		"VFX : plantage du Sabreur et concentration du Mage posés par l'état réel du kit")


## Finitions du 18/12 (décision du joueur) : mort, tremblement, phase de chef, compteur, réserve du Mage, ambiance.
func _finitions(t: Node) -> void:
	var mode := GameSettings.effects_mode
	GameSettings.effects_mode = 0
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, load("res://data/heroes/sabreur.tres"))
	var grunt: Grunt = preload("res://scenes/enemies/grunt.tscn").instantiate()
	grunt.position = Vector2(160, 320)
	grunt.move_speed = 0.0
	world.add_child(grunt)
	await t._frames(3)
	grunt.receive_hit(DamageInfo.from_player(1, 14, &"sabreur_heavy", Vector2(40, 0)), hero)
	var shook: bool = false
	for _f: int in 4:
		await t.get_tree().process_frame
		shook = shook or grunt.shudder_offset() != 0.0
	var played: int = VfxBurst.played
	var sounds: Dictionary = Sfx.played.duplicate()
	grunt.receive_hit(DamageInfo.from_player(1, 999, &"sabreur_heavy", Vector2(40, 0)), hero)
	t.check(int(Sfx.played.get(&"kill", 0)) == int(sounds.get(&"kill", 0)) + 1
		and int(Sfx.played.get(&"hit_heavy", 0)) == int(sounds.get(&"hit_heavy", 0)) + 1,
		"Finitions : coup fatal lourd = son d'impact lourd + son de mort")
	var death_fx: Array = world.get_children().filter(func(n: Node) -> bool: return n is VfxBurst and n._id == &"en_mort")
	t.check(shook and VfxBurst.played > played and death_fx.size() == 1,
		"Finitions : un gros coup fait trembler l'ennemi, sa mort pose une bouffée de cendre (%s, %d)" % [shook, death_fx.size()])
	var boss := BossPuits.new()
	boss.position = Vector2(300, 320)
	world.add_child(boss)
	await t._frames(2)
	boss.receive_hit(DamageInfo.from_player(1, boss.health.max_hp / 2 + 1, &"sabreur_heavy", Vector2.ZERO), hero)
	var wave: Array = world.get_children().filter(func(n: Node) -> bool: return n is VfxBurst and n._id == &"boss_phase")
	t.check(boss.boss_phase == 2 and wave.size() == 1, "Finitions : passage du chef en 2e phase marqué par une onde (%d)" % wave.size())
	await t._cleanup(world)

	var counter := Hero.new()
	for _i: int in 4:
		counter.note_combo_hit()
	var shown: Vector2 = counter.combo_display()
	counter._combo_last_ms -= Hero.COMBO_GAP_MS + 1
	counter.note_combo_hit()
	t.check(shown.x == 4.0 and shown.y > 0.0 and counter.combo_hits == 1 and counter.combo_display() == Vector2.ZERO,
		"Finitions : compteur de coups (4 affichés, repart à 1 après une pause, rien sous 3)")
	counter.free()

	world = t._make_world()
	var mage: Hero = t._spawn_hero(world, load("res://data/heroes/mage.tres"))
	await t._frames(3)
	var shots: Array[int] = []
	world.child_entered_tree.connect(func(n: Node) -> void:
		if n is Projectile and (shots.is_empty() or shots.back() != Engine.get_physics_frames()):
			shots.append(Engine.get_physics_frames()))
	for f: int in [0, 3, 3]:
		await t._frames(f)
		mage.intent.attack_pressed = true
	await t._frames(50)
	t.check(shots.size() == 3, "Finitions : Mage, trois appuis rapides = trois tirs (le 3e gardé en réserve) %s" % [shots])
	await t._cleanup(world)

	var root := Node2D.new()
	t.add_child(root)
	var kinds: Array = []
	for biome: StringName in [&"biome_puits", &"biome_foret", &"biome_cretes", &"biome_organica", &""]:
		var amb := BiomeAmbience.mount(root, biome, Rect2(0, 0, 640, 360))
		kinds.append(amb.kind if amb != null else &"-")
	GameSettings.effects_mode = 2
	var off := BiomeAmbience.mount(root, &"biome_puits", Rect2(0, 0, 640, 360))
	t.check(kinds == [&"gouttes", &"spores", &"vent", &"-", &"-"] and off == null,
		"Finitions : ambiance par biome (Puits, Forêt, Crêtes), aucune ailleurs ni effets coupés %s" % [kinds])
	GameSettings.effects_mode = mode
	root.queue_free()
