extends RefCounted
## godot --headless --path . --fixed-fps 60 res://tests/test_runner.tscn -- --only=res://tests/suite_cb18_b3_input_queue.gd
const HEROES: Array[HeroData] = [
	preload("res://data/heroes/sabreur.tres"),
	preload("res://data/heroes/mage.tres"),
	preload("res://data/heroes/faucheuse.tres"),
]
const TOTAL: int = 102
const DRIVER := preload("res://tests/p04_combat_driver.gd")


func run(t: Node) -> void:
	for data: HeroData in HEROES:
		CombatPreview.set_enabled(false)
		var mash: Dictionary = {}
		for tick: int in range(0, 30, 2):
			mash[tick] = "C"
		var native := await play(t, data, mash)
		CombatPreview.set_enabled(true)
		var sample := await play(t, data, {0: "C"})
		var unlock := free_tick(sample)
		t.check(unlock > 2, "B3 %s vraie fenêtre de récupération" % data.hero_id)
		var order_a := await play(t, data, {0: "C", unlock - 3: "C", unlock - 2: "T"}, unlock - 2)
		var order_b := await play(t, data, {0: "C", unlock - 3: "T", unlock - 2: "C"}, unlock - 2)
		var together := await play(t, data, {0: "C", unlock - 2: "CT"})
		# CB20 : la fin du blocage compte désormais dans les douze vrais pas.
		var c_then_t := ["C", "C", "T"] if data.hero_id == &"faucheuse" else ["C", "C"]
		t.check(actions(order_a) == c_then_t, "CB20 %s C puis T, le second expire s'il reste bloqué %s"
			% [data.hero_id, order_a["starts"]])
		t.check(actions(order_b) == ["C", "T"], "CB20 %s T puis C : C expire avant la fin de lourde %s"
			% [data.hero_id, order_b["starts"]])
		var departure: int = order_b["starts"][1][0]
		t.check(order_b["queue"].get(departure) == 12 and order_b["queue"].get(departure + 1) == 11
			and order_b["queue"].get(departure + 11) == 1 and not order_b["queue"].has(departure + 12),
			"CB20 %s départ T=%d : deuxième appui expire exactement à T+12 alors que le héros est bloqué" % [data.hero_id, departure])
		t.check(actions(together) == c_then_t, "B3 %s fronts simultanés : C avant T" % data.hero_id)
		t.check(order_a["snap"] and order_b["snap"], "B3 %s snapshot copié complet, ancien sans clé = vide" % data.hero_id)
		var capped := await play(t, data, mash)
		t.check(native["peak"] == 0, "B3 %s drapeaux OFF : état réseau historique inchangé" % data.hero_id)
		t.check(capped["starts"].size() <= native["starts"].size(), "B3 %s 15 coups <= rythme natif %s / %s"
			% [data.hero_id, capped["starts"], native["starts"]])
		var heavy := await play(t, data, {0: "H"})
		# Sur la récup lourde, _tick_timers ouvre l'action avant la sélection
		# dans l'image même, alors que le premier état NORMAL s'observe au signal suivant.
		var heavy_free := free_tick(heavy) - 1
		t.check(heavy_free > 40 and actions(heavy) == ["T"], "B3 %s lourde de référence >40 images" % data.hero_id)
		var heavy_mash: Dictionary = {0: "H"}
		for tick: int in range(heavy_free - 31, heavy_free - 1, 2):
			heavy_mash[tick] = "C" if tick % 4 < 2 else "T"
		var one := await play(t, data, heavy_mash)
		t.check(one["peak_heavy"] == 1 and one["starts"].size() <= 2,
			"B3 %s 15 coups pendant lourde, file max 1 et au plus un nouveau départ %s" % [data.hero_id, one["starts"]])
		for advance: int in [12, 24, 40]:
			var early := await play(t, data, {0: "H", heavy_free - advance: "C"})
			t.check(actions(early) == ["T"], "B3 %s C %d images en avance expire" % [data.hero_id, advance])
		var at_limit := await play(t, data, {0: "H", heavy_free - 11: "C"})
		t.check(actions(at_limit) == ["T", "C"] and at_limit["starts"][1][0] == heavy_free,
			"B3 %s C 11 images en avance part à la première image possible %d : %s"
			% [data.hero_id, heavy_free, at_limit["starts"]])
		var guard := await play(t, data, {0: "C", unlock - 4: "C", unlock - 3: "T", unlock - 2: "G"})
		t.check(guard["guards"] == 1 and actions(guard) == ["C"], "B3 %s annulation par garde vide la file" % data.hero_id)
		t.check(sample["m02"] == (data.hero_id != &"mage"), "B3 %s périmètre M02" % data.hero_id)
		var heavy_8 := await play(t, data, {0: "H", heavy_free - 8: "T"})
		var heavy_7 := await play(t, data, {0: "H", heavy_free - 7: "T"})
		t.check(actions(heavy_8) == (["T"] if data.hero_id == &"mage" else ["T", "T"])
			and actions(heavy_7) == ["T", "T"], "CB20 %s lourde : 8/7 images, le Mage garde sa limite native"
			% data.hero_id)
		var early_exit := await play(t, data, {0: "D", 1: "C"}, 1)
		var first_free: int = free_tick(early_exit)
		var native_exit := await play(t, data, {0: "D", first_free: "C"})
		var pose: String = {"sabreur": "dash_exit", "mage": "shot_dash_exit", "faucheuse": "reap_dash_exit"}[data.hero_id]
		t.check(early_exit["dodge_snap"] and early_exit["early_dodge"], "CB20 %s un vrai C au premier pas verrouillé, répliqué ; ancien snapshot = vide" % data.hero_id)
		t.check(early_exit["starts"] == [[first_free, "C"]] and early_exit["details"] == native_exit["details"]
			and early_exit["details"][0][0] == pose and early_exit["hits"] == native_exit["hits"]
			and not early_exit["hits"].is_empty(), "CB20 %s vraie sortie au tick %d %s, mêmes dégâts/CD que le front natif : %s"
			% [data.hero_id, first_free, pose, early_exit["hits"]])
	var held: Dictionary = {}
	for tick: int in 24:
		held[tick] = "held"
	var mage := await play(t, HEROES[1], held)
	var dodge_held := await play(t, HEROES[1], {0: "D", 1: "held", 2: "held", 3: "held"})
	t.check(dodge_held["starts"].is_empty() and dodge_held["peak"] == 0,
		"CB20 Mage : maintenir pendant l'esquive, relâcher avant sortie, aucun tir mémorisé")
	t.check(mage["peak"] == 0 and not mage["starts"].is_empty()
		and mage["starts"].all(func(x: Array) -> bool: return x[0] < 24),
		"B3 Mage : tir maintenu fonctionnel, aucun appui mis en file, rien après relâchement")
	# CB22 : le C d'esquive encore en recharge ne garde pas le tour du T.
	var mixed := await play(t, HEROES[1], {0: "C", 3: "D", 7: "T", 8: "C"})
	var just_heavy := await play(t, HEROES[1], {0: "C", 3: "D", 7: "T"})
	t.check(mixed["starts"] == [[0, "C"], [9, "T"]] and mixed["starts"] == just_heavy["starts"],
		"CB22 Mage : sans faux C, la lourde commence au même pas que le témoin T seul")
	CombatPreview.set_enabled(false)


func play(t: Node, data: HeroData, schedule: Dictionary, snap_tick: int = -1) -> Dictionary:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, data)
	var dummy: TrainingDummy = t._spawn_dummy(world, hero.position.x + DRIVER.DUMMY_OFFSET)
	var is_dodge: bool = schedule.get(0) == "D"
	if is_dodge:
		dummy.position.x = hero.position.x + data.dodge_speed * data.dodge_duration + 20
	var hits: Array[int] = []
	dummy.health.damaged.connect(func(info: DamageInfo, _hp: int) -> void: hits.append(info.amount))
	await t._frames(5)
	var frame_ref: Array[int] = [-1]
	var starts: Array = []
	var details: Array = []
	var queue: Dictionary = {}
	var dodge_snap := false
	var early_dodge := false
	hero.gesture.connect(func(id: StringName) -> void:
		if id == &"attack":
			starts.append([frame_ref[0], "C"])
			details.append([String(hero.kit.locked_pose), hero.primary_cd.remaining]))
	var peak := 0
	var peak_heavy := 0
	var guards := 0
	var snap := false
	var hold_until := -1
	var free: Array[int] = []
	await t.get_tree().physics_frame
	for tick: int in TOTAL:
		frame_ref[0] = tick
		var letter: String = schedule.get(tick, "")
		hero.intent.attack_pressed = letter in ["C", "CT"]
		hero.intent.attack_held = hero.intent.attack_pressed or letter == "held"
		hero.intent.heavy_pressed = letter in ["T", "H", "CT"]
		hero.intent.guard_pressed = letter == "G"
		hero.intent.dodge_pressed = letter == "D"
		if is_dodge:
			hero.intent.move = 1.0 if letter == "D" else 0.0
		if hero.is_dodging() and hero.intent.attack_pressed:
			early_dodge = true
		var was_dodging := hero.is_dodging()
		hero.intent.shoot = HeroIntent.encode_aim(Vector2.RIGHT)
		if letter == "H":
			hold_until = tick + DRIVER.HOLD
		hero.intent.heavy_held = tick < hold_until or hero.intent.heavy_pressed
		var before := hero.act
		var guard_before := hero.guard_cd.remaining
		await t.get_tree().physics_frame
		if is_dodge and was_dodging and not hero.is_dodging():
			dummy.global_position.x = hero.global_position.x + 23.0
		if hero.guard_cd.remaining > guard_before:
			guards += 1
		if before != Hero.Act.CHARGE and hero.act == Hero.Act.CHARGE:
			starts.append([tick, "T"])
		if hero.state == Hero.State.NORMAL and hero.act == Hero.Act.NONE:
			free.append(tick + 1)
		var movement := hero.movement_state()
		var links: Dictionary = movement[33] if movement.size() > 33 else {}
		var payload: Array = links.get("b3_input", [[], 0, false, false])
		if not payload[0].is_empty():
			queue[tick] = payload[1]
		if tick == snap_tick and links.get("b3_dodge_c", false):
			var remote: Array = bytes_to_var(var_to_bytes(movement))
			var old := remote.duplicate(true)
			old[33].erase("b3_dodge_c")
			hero.set_movement_state(old)
			var empt := hero.movement_state()
			var old_cleared: bool = empt.size() <= 33 or not empt[33].has("b3_dodge_c")
			hero.set_movement_state(remote)
			var restored := hero.movement_state()
			dodge_snap = old_cleared and restored.size() > 33 and restored[33].get("b3_dodge_c", false)
		peak = maxi(peak, payload[0].size())
		if payload[2]:
			peak_heavy = maxi(peak_heavy, payload[0].size())
		if tick == snap_tick and payload[0].size() == 2:
			# Le même codec Variant que le réseau : pas de partage d'Array avec
			# l'émetteur, l’ancien état ne contient jamais la clé facultative.
			var remote: Array = bytes_to_var(var_to_bytes(movement))
			var old := remote.duplicate(true)
			old[33].erase("b3_input")
			hero.set_movement_state(old)
			var empt := hero.movement_state()
			var old_cleared: bool = empt.size() <= 33 or not empt[33].has("b3_input")
			hero.set_movement_state(remote)
			var restored := hero.movement_state()
			snap = old_cleared and restored.size() > 33 and restored[33].get("b3_input") == payload
	var m02: bool = hero._m02_on()
	await t._cleanup(world)
	return {"starts": starts, "peak": peak, "peak_heavy": peak_heavy, "snap": snap, "free": free, "m02": m02,
		"guards": guards, "queue": queue, "dodge_snap": dodge_snap, "early_dodge": early_dodge, "details": details, "hits": hits}


func actions(trace: Dictionary) -> Array:
	return trace["starts"].map(func(x: Array) -> String: return x[1])


func free_tick(trace: Dictionary) -> int:
	return trace["free"][0] if not trace["free"].is_empty() else -1
