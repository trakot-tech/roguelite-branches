extends RefCounted
## CB20 P3 : vrais projectiles natifs du Mage, pas de signal d'impact synthétique.
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const TICKS := 125
const TARGET_DISTANCE := 188.0


func run(t: Node) -> void:
	var p04 := MageKit.pilot_p04
	var b04 := MageKit.pilot_b04
	MageKit.pilot_p04 = true
	MageKit.pilot_b04 = false
	var off := await _probe(t, "late", [0], 18)
	t.check(off["guards"] == [18] and off["resolution"].size() == 1 and off["resolution"][0][0] > 18,
		"P3 OFF natif : garde acceptée pendant le vrai vol (défaut conservé)")
	MageKit.pilot_b04 = true
	t.check(not Hero.b4_heavy_enabled(HeroData.Kind.MAGE, true),
		"P3 : aucun verrou dans le profil Web simulé, même les deux pilotes affichés")
	for scenario: String in ["late", "miss"]:
		await _check_boundary(t, scenario)

	var piercing := await _probe(t, "pierce", [0])
	if piercing["hits"].size() == 2:
		var first: int = piercing["hits"][0]
		var second: int = piercing["hits"][1]
		var guard_mid := await _probe(t, "pierce", [0], first + 8)
		t.check(first + 8 < second and piercing["resolution"].size() == 1
			and piercing["resolution"][0][0] == first
			and guard_mid["guards"] == [first + 8] and guard_mid["hits"].size() == 2,
			"P3 : tir perçant → garde 8 images après sa première touche, avant la seconde")
		_emit("Percage", {"first_hit": first, "second_hit": second, "guard": guard_mid["guards"]})
	else:
		t.check(false, "P3 : le trait perçant aurait dû traverser deux mannequins")
	var frozen := await _probe(t, "miss", [0], 95, "freeze")
	t.check(frozen["shots"] == [9] and frozen["guards"].is_empty() and frozen["resolution"].is_empty(),
		"P3 : un vrai projectile suspendu reste verrouillant au-delà de sa durée nominale")

	var two := await _probe(t, "late", [0, 35])
	t.check(two["shots"].size() == 2 and two["resolution"].size() == 2,
		"P3 : deux nouveaux coups lourds réellement en vol")
	if two["resolution"].size() == 2 and two["shots"].size() == 2:
		var old_hit: int = two["resolution"][0][0]
		var new_hit: int = two["resolution"][1][0]
		var sample := await _probe(t, "late", [0, 35], old_hit + 8)
		var fresh := await _probe(t, "late", [0, 35], new_hit + 8)
		t.check(two["shots"][1] < old_hit and new_hit > old_hit + 8
			and sample["guards"].is_empty() and fresh["guards"] == [new_hit + 8],
			"P3 : l'ancien projectile ne déverrouille jamais la fenêtre du nouveau")
		_emit("Générations", {"old_hit": old_hit, "new_hit": new_hit, "late_allowed": fresh["guards"]})
	for effect: String in ["clear", "threshold", "death", "discard"]:
		var cut := await _probe(t, "late", [0], 19, effect)
		t.check(cut["shots"].size() == 1 and cut["guards"] == [19]
			and (cut["resolution"].size() == 1 if effect != "discard" else cut["resolution"].is_empty())
			and cut["unlock_last"] == -1,
			"P3 %s : annulation/réinitialisation, pas de faux retour de l'ancien projectile" % effect)
	await _check_prediction(t)
	MageKit.pilot_p04 = p04
	MageKit.pilot_b04 = b04


func _check_boundary(t: Node, scenario: String) -> void:
	var base := await _probe(t, scenario, [0])
	var res: Array = base["resolution"]
	var shots: Array = base["shots"]
	t.check(shots.size() == 1 and res.size() == 1, "P3 %s : une vraie émission et une résolution" % scenario)
	if shots.size() != 1 or res.size() != 1:
		return
	var launch: int = shots[0]
	var hit_at: int = res[0][0]
	var hit: bool = res[0][1]
	var early := await _probe(t, scenario, [0], launch + 8)
	var before := await _probe(t, scenario, [0], hit_at + 7)
	var at := await _probe(t, scenario, [0], hit_at + 8)
	t.check(hit_at >= launch + 25 and hit == (scenario == "late")
		and (base["hits"] == [hit_at] if hit else base["hits"].is_empty()),
		"P3 %s : %s réelle à l’image %d (départ %d)" % [scenario, "touche" if hit else "fin de portée", hit_at, launch])
	t.check(early["guards"].is_empty() and early["resolution"].size() == 1,
		"P3 %s : l'ancienne frontière émission +8 n'autorise plus la garde" % scenario)
	t.check(before["guards"].is_empty() and at["guards"] == [hit_at + 8],
		"P3 %s : garde refusée à résolution +7, acceptée à +8 sur nouvel appui" % scenario)
	_emit(scenario, {"release": launch, "result": res[0], "early_probes": [launch + 8, hit_at + 7],
		"early_guard": [early["guards"], before["guards"]], "fresh_at": at["guards"]})


func _check_prediction(t: Node) -> void:
	var world: Node2D = t._make_world()
	var authority: Hero = t._spawn_hero(world, MAGE)
	var replica: Hero = t._spawn_hero(world, MAGE, 500.0)
	replica.predicted = true
	await t._frames(5)
	for frame: int in 18:
		authority.intent.heavy_pressed = frame == 0
		authority.intent.heavy_held = frame == 0
		await t.get_tree().physics_frame
	var snapshot: Array = bytes_to_var(var_to_bytes(authority.movement_state()))
	var links: Dictionary = snapshot[33]
	var b4: Array = links.get("b4_heavy", [])
	replica.set_movement_state(snapshot)
	t.check(b4.size() == 4 and replica._b4_predicted_flight == b4[3]
		and replica._b4_blocks_defense(Hero.B4Defense.GUARD) and replica._b4_live_bolt() == null,
		"P3 : copie réseau d'un vrai projectile en vol : prédiction bloquée, aucun projectile local")
	replica.kit.clear_pending()
	t.check(not replica._b4_recovery_locked(), "P3 : nettoyage de secteur coupe aussi l’attente issue du réseau")
	replica.set_movement_state(snapshot)
	links.erase("b4_heavy")
	replica.set_movement_state(snapshot)
	t.check(replica._b4_predicted_flight == 0 and not replica._b4_recovery_locked(),
		"P3 : instantané ancien vide lu sans laisser de verrou")
	await t._cleanup(world)


func _probe(t: Node, scenario: String, heavy_taps: Array[int], guard: int = -1, effect: String = "") -> Dictionary:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, MAGE)
	hero.facing = 1
	var tick_ref: Array[int] = [-1]
	var shots: Array[int] = []
	var hits: Array[int] = []
	var resolution: Array = []
	var guards: Array[int] = []
	var live: Array[Projectile] = []
	if scenario == "pierce":
		hero.progress_summary["nodes"] = [&"maitrise_grimoire", &"trait_percant"]
		hero.refresh_stats()
	var positions: Array[float] = []
	if scenario == "late":
		positions.append(TARGET_DISTANCE)
	if scenario == "pierce":
		positions.assign([145.0, 220.0])
	for distance: float in positions:
		var target: TrainingDummy = t._spawn_dummy(world, hero.position.x + distance)
		target.health.damaged.connect(func(info: DamageInfo, _hp: int) -> void:
			if info.ability_id in [&"mage_heavy", &"mage_charged"]:
				hits.append(tick_ref[0]))

	world.child_entered_tree.connect(func(node: Node) -> void:
		if node is Projectile and node.info.ability_id in [&"mage_heavy", &"mage_charged"]:
			shots.append(tick_ref[0])
			live.append(node)
			var launched: int = tick_ref[0]
			node.flight_resolved.connect(func(hit: bool) -> void:
				resolution.append([tick_ref[0], hit, launched, Engine.get_physics_frames()])))
	await t._frames(5)
	for tick: int in TICKS:
		tick_ref[0] = tick
		if tick == 16 and effect != "":
			match effect:
				"clear":
					hero.kit.clear_pending()
				"threshold":
					hero.enter_biome_room(hero.position)
				"death":
					hero.health.invulnerable_time = 0.0
					hero.receive_hit(DamageInfo.make(hero.health.hp + 1, &"cb20_test"), null)
					hero.revive_in_place()
				"freeze":
					if not live.is_empty() and is_instance_valid(live[0]):
						live[0].set_physics_process(false)
				"discard":
					if not live.is_empty() and is_instance_valid(live[0]):
						live[0].queue_free()
		var before := hero.guard_cd.remaining
		hero.intent.heavy_pressed = heavy_taps.has(tick)
		hero.intent.heavy_held = hero.intent.heavy_pressed
		hero.intent.guard_pressed = tick == guard
		hero.intent.shoot = HeroIntent.encode_aim(Vector2.RIGHT)
		await t.get_tree().physics_frame
		if hero.guard_cd.remaining > before:
			guards.append(tick)
	var unlock_last := hero._b4_mage_unlock_frame
	await t._cleanup(world)
	return {"shots": shots, "hits": hits, "resolution": resolution, "guards": guards, "unlock_last": unlock_last}


func _emit(scenario: String, details: Dictionary) -> void:
	print("CB20B4 ", JSON.stringify({"scenario": scenario, "details": details}))
