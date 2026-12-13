extends RefCounted

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")


func run(t: Node) -> void:
	var previous := EnemyTactics.pressure_pilot
	EnemyTactics.pressure_pilot = true
	var far := await _run_queue(t, false)
	var flight := await _run_queue(t, true)
	print("CB23TICKET hors_portee ", JSON.stringify(far))
	print("CB23TICKET fuite_naturelle ", JSON.stringify(flight))
	t.check(far["old_ticket_exists"] and far["older_ready_initially"] == false and far["newer_turn_initially"]
		and far["windup_newer"] >= 0 and far["old_ticket_retained_when_overtaken"]
		and far["windup_older"] > far["windup_newer"],
		"CB23 B05 : une vraie annonce dépasse l’ancien ticket lorsque son rat est hors de portée")
	t.check(far["newer_announced_before_older_reach"] and far["attackable_old"] >= 0
		and far["delay_to_own_windup"] >= 0,
		"CB23 B05 : après retour de l’attaquabilité, le rat récupère un vrai tour en %d ticks" % far["delay_to_own_windup"])
	t.check(flight["physically_able_flight"] and flight["newer_eventually_attacks"] and flight["older_eventually_attacks"],
		"CB23 B05 : témoin de fuite naturelle réellement déclenchée et deux bêtes actives ensuite")
	EnemyTactics.pressure_pilot = previous


func _run_queue(t: Node, natural_flight: bool) -> Dictionary:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, SABREUR, 400.0)
	hero.health.max_hp = 100000
	hero.health.reset()
	var older := Bestiary.create(&"rat_geant") as RatGeant
	var newer := Bestiary.create(&"rat_geant") as RatGeant
	older.position = Vector2(385.0 if natural_flight else 360.0, t.FLOOR_Y)
	newer.position = Vector2(414.0, t.FLOOR_Y)
	for rat: RatGeant in [older, newer]:
		world.add_child(rat)
		rat.set_physics_process(false)
	await t._frames(3)
	for rat: RatGeant in [older, newer]:
		rat.velocity = Vector2.DOWN * 60.0
		rat.move_and_slide()
		rat.velocity = Vector2.ZERO
		rat.target = hero
		rat._pressure_target = hero
		rat._pressure_frame = Engine.get_physics_frames()
		rat._advance_pressure_wait()
	# Les tickets seuls figurent deux arrivées successives. L’IA réelle décide tous les coups.
	older.pressure_queue_since -= 1
	older.pressure_wait_frames += 1
	var initial_older_ticket := older.pressure_queue_since
	var r := {"old_ticket_exists": older.pressure_queue_since >= 0 and older.pressure_queue_since < newer.pressure_queue_since,
		"older_ready_initially": older.pressure_ready_spec() != null, "newer_turn_initially": EnemyTactics.turn_free(newer),
		"physically_able_flight": false, "flight_priority_block_ticks": 0, "flight_start": -1, "flight_end": -1,
		"windup_newer": -1, "windup_older": -1, "attackable_old": -1, "delay_to_own_windup": -1,
		"newer_announced_before_older_reach": false, "old_ticket_retained_when_overtaken": false,
		"newer_eventually_attacks": false, "older_eventually_attacks": false}
	if natural_flight:
		older.health.hp -= 1  # vraie décision de fuite de l’IA ; aucun forçage de phase ou d’intention
	older.set_physics_process(true)
	newer.set_physics_process(true)
	for tick: int in 420:
		await t.get_tree().physics_frame
		hero.health.reset()
		hero.intent.move = clampf((400.0 - hero.global_position.x) / 8.0, -1.0, 1.0)
		var d := hero.global_position - older.global_position
		var physically_can_attack := older.is_on_floor() and older._pressure_spec_at(d) != null
		var fleeing := older._fleeing
		if fleeing and r["flight_start"] < 0:
			r["flight_start"] = tick
		if not fleeing and r["flight_start"] >= 0 and r["flight_end"] < 0:
			r["flight_end"] = tick
		if fleeing and physically_can_attack and older.pressure_queue_since >= 0:
			r["physically_able_flight"] = true
			if older.pressure_ready_spec() != null and not EnemyTactics.turn_free(newer) \
					and EnemyTactics.melee_busy_on(hero, newer) < EnemyTactics.MAX_MELEE_PER_HERO:
				r["flight_priority_block_ticks"] += 1
		if r["attackable_old"] < 0 and not fleeing and (not natural_flight or r["flight_end"] >= 0) \
				and physically_can_attack and (older.phase == Enemy.Phase.WINDUP or (older.phase == Enemy.Phase.IDLE and older._rest <= 0.000001)):
			r["attackable_old"] = tick
		if newer.phase == Enemy.Phase.WINDUP and r["windup_newer"] < 0:
			r["windup_newer"] = tick
			r["old_ticket_retained_when_overtaken"] = older.pressure_queue_since == initial_older_ticket
			r["newer_announced_before_older_reach"] = r["attackable_old"] < 0
		if older.phase == Enemy.Phase.WINDUP and r["windup_older"] < 0:
			r["windup_older"] = tick
			if r["attackable_old"] >= 0:
				r["delay_to_own_windup"] = tick - int(r["attackable_old"])
		if newer.phase == Enemy.Phase.ACTIVE:
			r["newer_eventually_attacks"] = true
		if older.phase == Enemy.Phase.ACTIVE:
			r["older_eventually_attacks"] = true
		if r["newer_eventually_attacks"] and r["older_eventually_attacks"]:
			break
	await t._cleanup(world)
	return r
