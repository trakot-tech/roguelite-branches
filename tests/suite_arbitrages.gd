extends RefCounted

const Arena := preload("res://scenes/arena/test_arena.tscn")
const Weights := preload("res://data/loot/sector_weights.gd")
const Trames := preload("res://tests/recette_trames.gd")


func run(t: Node) -> void:
	var probe := Trames.new()
	for i: int in 120:
		probe.add_frame(87.0 if i >= 118 else 65.0, i < 30)  # 2 images à la borne p99 (hors effets), le reste à la borne p95
	t.check(probe.result()["ok"], "T-20 : bornes inclusives, y compris pendant les effets")
	var slow := Trames.new()
	for i: int in 120:
		slow.add_frame(66.0 if i < 7 else 20.0, i < 30)
	t.check(not slow.result()["ok"] and slow.result()["p95_ms"] == 66.0,
		"T-20 : refus d'une régression p95 sous la borne p99")
	slow.cpu = "AMD EPYC 7763 64-Core Processor"
	t.check(slow.result()["ok"], "T-20 : limites élargies sur un processeur GitHub lent connu")
	slow.cpu = "Processeur inconnu"
	t.check(not slow.result()["ok"], "T-20 : limites strictes sur tout autre processeur")
	var worse := Trames.new()
	worse.cpu = "AMD EPYC 7763 64-Core Processor"
	for i: int in 120:
		worse.add_frame(103.0, i < 30)
	t.check(not worse.result()["ok"], "T-20 : régression refusée même sur un processeur lent")

	t.check(Weights.weight(&"b1", &"pas_de_vent", &"lanceur") == 3
		and Weights.weight(&"b1", &"lentille_du_puits", &"lanceur") == 3
		and Weights.weight(&"training", &"lentille_du_puits", &"lanceur") == 0,
		"Arbitrages : poids plancher sans cumul ni élargissement du catalogue")

	var arena: TestArena = Arena.instantiate()
	arena.start_encounter = &"refuge"
	arena.auto_respawn = false
	var hero: Hero = arena.get_node("Hero")
	hero.use_device_input = false
	t.add_child(arena)
	var guest := arena.spawn_guest(&"mage")
	var gate := arena.gate_by_id(&"exit_b")
	hero.global_position = RunGraph.gate_foot(gate.data)
	guest.global_position = hero.global_position - Vector2(90, 0)
	arena._process_gates(5.0)
	t.check(arena.encounter == &"refuge" and gate.hold == 0.0 and arena.gate_hint.contains("attend"),
		"Arbitrages : après cinq secondes seul à la porte, le duo attend encore")

	arena.load_sector(&"b1")
	_check_clear_reward(t, arena, hero, &"lanceur")
	arena.run["brume"] = ["b1"]
	arena.load_sector(&"b1")
	_check_clear_reward(t, arena, hero, &"")
	arena.queue_free()
	await t._frames(2)


func _check_clear_reward(t: Node, arena: TestArena, hero: Hero, elite: StringName) -> void:
	arena.loot_rng.seed = hash([arena.world.expeditions_started, String(arena.encounter), arena.sector_version])
	var expected := arena.roll_offer(hero, elite)
	for node: Node in arena.actors.get_children():
		var enemy := node as Enemy
		if enemy != null:
			enemy.defeated.emit(enemy)
	var rewards := 0
	var actual := {}
	for node: Node in arena.actors.get_children():
		var pedestal := node as RewardPedestal
		if pedestal != null and pedestal.owner_slot == hero.player_slot and pedestal.offer_kind != &"upgrade":
			actual = {"kind": pedestal.offer_kind, "id": pedestal.offer_id}
			rewards += 1
	t.check(arena._route_reward_elite == elite and rewards == 1 and actual == expected,
		"Arbitrages : un piédestal de nettoyage par héros, profil « %s »" % elite)
