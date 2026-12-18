extends RefCounted

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const DRIVER := preload("res://tests/p04_combat_driver.gd")
const EXPECTED := [8, 9, 5, 5, 5, 5, 6]


func run(t: Node) -> void:
	var effects_before: int = GameSettings.effects_mode
	var pilot_before: bool = SabreurKit.pilot_p04
	SabreurKit.pilot_p04 = false
	GameSettings.effects_mode = 1
	var full: Dictionary = {}
	for i: int in range(1, 5):
		var seq: String = "C".repeat(i)
		var trace: Dictionary = await DRIVER.play(t, SABREUR, seq)
		var n: int = [1, 2, 4, 7][i - 1]
		var hits: Array = trace["hits"]
		t.check(trace["presses"].size() == i and _damage(hits) == EXPECTED.slice(0, n),
			"CB17-01 · %s : contacts réels %s" % [seq, _damage(hits)])
		if i == 4:
			full = trace
	var hits: Array = full["hits"]
	var increasing: bool = hits.size() == 7
	var sum_damage: int = 0
	var previous_tick := -1
	var finishers := 0
	for hit: Array in hits:
		sum_damage += int(hit[1])
		increasing = increasing and int(hit[0]) > previous_tick
		previous_tick = int(hit[0])
		if hit[3] == "finisher":
			finishers += 1
	t.check(increasing and sum_damage == SabreurKit.combo_total() and sum_damage == 43 and finishers == 1,
		"CB17-01 · sept ticks distincts, 43 dégâts et un seul finisseur")
	if hits.size() == 7:
		t.check(hits[3][0] - hits[2][0] == 6 and hits[5][0] - hits[4][0] == 5 and hits[6][0] - hits[5][0] == 5,
			"CB17-01 · espacements animatiques 6/5/5")
	GameSettings.effects_mode = 0
	var off: Dictionary = await DRIVER.play(t, SABREUR, "CCCC")
	GameSettings.effects_mode = effects_before
	t.check(_damage(off["hits"]) == EXPECTED and off["hits"] == hits,
		"CB17-01 · couper les effets ne change ni contacts ni cadence")
	var reset: Dictionary = await DRIVER.play(t, SABREUR, "CC_C")
	t.check(_damage(reset["hits"]) == [8, 9, 8], "CB17-01 · une pause réinitialise la chaîne")
	var cancelled: Dictionary = await DRIVER.play_timed(t, SABREUR, {0: "C", 2: "D"}, 35)
	t.check(cancelled["hits"].is_empty() and not cancelled["gestures"].is_empty(),
		"CB17-01 · une esquive en préparation annule le contact")
	var buffered: Dictionary = await DRIVER.play_timed(t, SABREUR, {0: "C", 8: "C", 16: "C", 24: "C"}, 95)
	var buffered_damage: Array = buffered["hits"].map(func(hit: Dictionary) -> int: return int(hit["amount"]))
	t.check(buffered_damage == EXPECTED and buffered["gestures"].size() == 4,
		"CB17-01 · quatre appuis rapides mémorisés, sept vrais contacts sans doublon")
	await _contact_fx(t)
	await _heavy_chains(t)
	await _real_targets(t)
	SabreurKit.pilot_p04 = pilot_before


func _contact_fx(t: Node) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, SABREUR)
	var dummy: TrainingDummy = t._spawn_dummy(world, 134.0)
	var hit_frames: Array[int] = []
	dummy.health.damaged.connect(func(_info: DamageInfo, _hp: int) -> void:
		hit_frames.append(Engine.get_physics_frames()))
	await t._frames(5)
	var seen: Array[int] = []
	var anchored := true
	var exact := true
	var issued := 0
	var game_mode: int = GameSettings.effects_mode
	GameSettings.effects_mode = 1
	for _frame: int in 110:
		await t.get_tree().physics_frame
		if issued < 4 and hero.state == Hero.State.NORMAL and hero.act == Hero.Act.NONE:
			hero.intent.attack_pressed = true
			issued += 1
		var state: Dictionary = hero.kit.net_state()
		for fx: Dictionary in state["fx"]:
			if not fx.has("x"):
				continue
			var profile: int = absi(int(fx["i"]))
			if seen.has(profile):
				continue
			seen.append(profile)
			anchored = anchored and Vector2(fx["x"]).distance_squared_to(dummy.global_position + Vector2(0, -16)) < 0.1
			exact = exact and not hit_frames.is_empty() and Engine.get_physics_frames() - hit_frames.back() == 1
	t.check(seen == [1, 2, 3, 4, 5, 6, 7] and exact,
		"CB18-01 · sept profils FX neufs, tous sur le tick d'impact")
	t.check(anchored, "CB18-01 · traces monde sur le mannequin, non sur le centre de la zone")
	GameSettings.effects_mode = game_mode
	await t._cleanup(world)


func _heavy_chains(t: Node) -> void:
	var ctt: Dictionary = await DRIVER.play(t, SABREUR, "CTT")
	t.check(_damage(ctt["hits"]) == [8, 20, 24] and _ids(ctt["hits"]) == [
		"sabreur_slash", "sabreur_combo_launch", "sabreur_combo_slam"],
		"CB17-01 · CTT : léger, projection et frappe au sol, sans doublon")
	var roofed: Dictionary = await DRIVER.play(t, SABREUR, "CTT", _roof)
	t.check(_damage(roofed["hits"]) == [8, 20, 24] and _ids(roofed["hits"]).back() == "sabreur_combo_slam",
		"CB17-01 · CTT sous une plateforme traversable (Refuge) : le salto la traverse et plante au sol %s" % [_damage(roofed["hits"])])
	var trajectory: Dictionary = await DRIVER.play_timed(t, SABREUR, {0: "C", 12: "T", 29: "T"}, 110)
	var height := 0.0
	for frame: Dictionary in trajectory["frames"]:
		height = maxf(height, 320.0 - float(frame["after"]["y"]))
	t.check(height >= 125.0 and height <= 165.0,
		"CB17-01 · CTT : envol d'environ 3–4 blocs (%d px)" % roundi(height))
	var ccct: Dictionary = await DRIVER.play(t, SABREUR, "CCCT")
	t.check(_damage(ccct["hits"]) == [8, 9, 5, 5, 38] and _ids(ccct["hits"]).back() == "sabreur_crescent",
		"CB17-01 · CCCT : quatre contacts d'ouverture, un croissant")
	var plain: Dictionary = await DRIVER.play(t, SABREUR, "T")
	t.check(_damage(plain["hits"]) == [20] and _ids(plain["hits"]) == ["sabreur_heavy"],
		"CB17-01 · Triangle seul conserve sa lourde libre")


func _real_targets(t: Node) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, SABREUR)
	var enemy: Grunt = preload("res://scenes/enemies/grunt.tscn").instantiate()
	enemy.position = Vector2(129, 320)
	enemy.max_hp = 200
	enemy.move_speed = 0.0
	enemy.poise = 0
	world.add_child(enemy)
	enemy._rest = 1.0e9
	await t._frames(5)
	var enemy_start: float = enemy.position.y
	hero.intent.attack_pressed = true
	await t._frames(13)
	hero.intent.heavy_pressed = true
	await t._frames(22)
	t.check(enemy.position.y < enemy_start - 30.0 and enemy.health.hp < 200,
		"CB17-01 · un vrai ennemi ayant pris le lanceur s'élève")
	await t._cleanup(world)

	# Mesure (pas un critère) : Grunt réglé comme en jeu (équilibre et PV d'origine), immobile pour viser juste.
	world = t._make_world()
	hero = t._spawn_hero(world, SABREUR)
	enemy = preload("res://scenes/enemies/grunt.tscn").instantiate()
	enemy.position = Vector2(129, 320)
	enemy.move_speed = 0.0
	world.add_child(enemy)
	enemy._rest = 1.0e9
	await t._frames(5)
	enemy_start = enemy.position.y
	var top: float = enemy_start
	hero.intent.attack_pressed = true
	await t._frames(13)
	hero.intent.heavy_pressed = true
	for _f: int in 40:
		await t._frames(1)
		if is_instance_valid(enemy):
			top = minf(top, enemy.position.y)
	print("MESURE CB17-01 lanceur sur Grunt d'origine : poise %d, élévation %d px, PV %s" % [
		enemy.poise if is_instance_valid(enemy) else -1, roundi(enemy_start - top),
		str(enemy.health.hp) + "/" + str(enemy.max_hp) if is_instance_valid(enemy) else "mort"])
	await t._cleanup(world)

	world = t._make_world()
	hero = t._spawn_hero(world, SABREUR)
	var far: TrainingDummy = t._spawn_dummy(world, 240.0)
	var hit_ids: Array[StringName] = []
	far.health.damaged.connect(func(info: DamageInfo, _hp: int) -> void: hit_ids.append(info.ability_id))
	await t._frames(5)
	for _c: int in range(3):
		hero.intent.attack_pressed = true
		await t._frames(18)
	hero.intent.heavy_pressed = true
	await t._frames(60)
	t.check(hit_ids == [&"sabreur_crescent"], "CB17-01 · cible à 140 px : seul le croissant touche")
	await t._cleanup(world)


func _ids(hits: Array) -> Array:
	return hits.map(func(hit: Array) -> String: return str(hit[2]))


func _damage(hits: Array) -> Array:
	return hits.map(func(hit: Array) -> int: return int(hit[1]))


## Plateforme traversable 70 px au-dessus du sol, comme le balcon au-dessus du mannequin du Refuge.
func _roof(hero: Hero) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = Combat.PLATFORM_MASK
	var shape := RectangleShape2D.new()
	shape.size = Vector2(240, 8)
	var collision := CollisionShape2D.new()
	collision.shape = shape
	collision.one_way_collision = true
	body.add_child(collision)
	body.position = hero.position + Vector2(20, -70)
	hero.get_parent().add_child(body)
