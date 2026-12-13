extends RefCounted
## Mesure la version native B4 à 60 images/s sur les vrais Hero/Kits et mannequin.
const HEROES: Array[HeroData] = [
	preload("res://data/heroes/sabreur.tres"), preload("res://data/heroes/mage.tres"),
	preload("res://data/heroes/faucheuse.tres"),
]
const PATHS: Array[String] = ["duelliste", "pyromancien", "moissonneuse"]
const DEFENSE: Array[String] = ["G", "D", "Z", "U"]
const STEPS: int = 150


func run(t: Node) -> void:
	var old := [SabreurKit.pilot_p04, SabreurKit.pilot_b04, MageKit.pilot_p04,
		MageKit.pilot_b04, FaucheuseKit.pilot_p04, FaucheuseKit.pilot_b04]
	for data: HeroData in HEROES:
		_flags(data.kind, false, false)
		var off := await _probe(t, data, {0: "T", 1: "G"})
		t.check(off["guards"] == [1] and off["heavy"].is_empty(), "%s OFF : garde annule la lourde à l’image 2" % data.hero_id)
		_flags(data.kind, true, false)
		t.check(not Hero.b4_heavy_enabled(data.kind), "%s : le seul pilot_p04 ne suffit pas" % data.hero_id)
		_flags(data.kind, false, true)
		t.check(not Hero.b4_heavy_enabled(data.kind), "%s : le seul pilot_b04 ne suffit pas" % data.hero_id)
		_flags(data.kind, true, true)
		t.check(Hero.b4_heavy_enabled(data.kind) and not Hero.b4_heavy_enabled(data.kind, true),
			"%s : les deux activent en natif, jamais dans le profil Web simulé" % data.hero_id)
		await _run_on(t, data)
		await _roundtrip(t, data)
	SabreurKit.pilot_p04 = old[0]
	SabreurKit.pilot_b04 = old[1]
	MageKit.pilot_p04 = old[2]
	MageKit.pilot_b04 = old[3]
	FaucheuseKit.pilot_p04 = old[4]
	FaucheuseKit.pilot_b04 = old[5]


func _flags(kind: int, p04: bool, b04: bool) -> void:
	match kind:
		HeroData.Kind.SABREUR:
			SabreurKit.pilot_p04 = p04
			SabreurKit.pilot_b04 = b04
		HeroData.Kind.MAGE:
			MageKit.pilot_p04 = p04
			MageKit.pilot_b04 = b04
		HeroData.Kind.FAUCHEUSE:
			FaucheuseKit.pilot_p04 = p04
			FaucheuseKit.pilot_b04 = b04


func _run_on(t: Node, data: HeroData) -> void:
	for frame: int in [1, 5, 9]:
		for id: int in DEFENSE.size():
			var dose: String = DEFENSE[id]
			var run := await _probe(t, data, {0: "T", frame: dose})
			var snapshot: Dictionary = run["trace"][frame]
			t.check(snapshot["before"][0] == Hero.Act.CHARGE and snapshot["before"][1] == 10 - frame
				and snapshot["after"][3][id] == 6 and run["trace"][frame + 7]["after"][3][id] == 0
				and run["guards"].is_empty() and run["dodges"].is_empty() and run["zones"].is_empty()
				and run["ultimates"].is_empty() and run["heavy"].size() == 1 and _last_heavy_damage(run) > 0,
				"%s : %s refus à préparation %d ; lourde réelle, mémoire bornée, aucune défense retardée" % [data.hero_id, dose, frame + 1])
			print("B4PREP ", JSON.stringify({"hero": str(data.hero_id), "action": dose, "frame_1_based": frame + 1,
				"attack_tick": run["heavy"][0] if not run["heavy"].is_empty() else -1, "hit": _last_heavy_damage(run),
				"state": snapshot, "fresh_after": [run["guards"], run["dodges"], run["zones"], run["ultimates"]]}))
	for input: String in ["G", "D", "Z", "U"]:
		var run := await _probe(t, data, {0: "H", 39: input}, "", 50)
		var snapshot: Dictionary = run["trace"][39]
		var cancel := input in ["G", "D"]
		t.check(snapshot["before"][0] == Hero.Act.CHARGE and snapshot["before"][1] == 0
			and float(snapshot["before"][4]) >= 0.6
			and (run["heavy"].is_empty() if cancel else run["heavy"] == [50])
			and (run["guards"] == [39] if input == "G" else run["guards"].is_empty())
			and (run["dodges"] == [39] if input == "D" else run["dodges"].is_empty())
			and run["zones"].is_empty() and run["ultimates"].is_empty(),
			"%s : charge déjà forte, %s %s, une annulation ne relâche évidemment aucun coup" %
			[data.hero_id, input, "annule" if cancel else "reste refusé"])
		print("B4HELD ", JSON.stringify({"hero": str(data.hero_id), "action": input, "probe": 39,
			"before": snapshot["before"], "after": snapshot["after"], "heavy": run["heavy"]}))
	for action: String in ["G", "D"]:
		for tick: int in [9, 10]:
			var held := await _probe(t, data, {0: "H", tick: action}, "", 30)
			var starts: Array = held["guards"] if action == "G" else held["dodges"]
			t.check(starts == ([] if tick == 9 else [10]) and held["heavy"] == ([30] if tick == 9 else []),
				"%s : charge tenue, %s %s à l’image %d" %
				[data.hero_id, action, "refusé" if tick == 9 else "annule", tick + 1])
	for frame: int in [2, 4]:
		var light := await _probe(t, data, {0: "C", frame: "G"})
		t.check(light["light"] == [0] and light["guards"] == [frame],
			"%s : garde toujours disponible à l’image %d après léger" % [data.hero_id, frame + 1])
	var limit: int = 8 if data.kind == HeroData.Kind.MAGE else 11
	var plain := await _probe(t, data, {0: "H"}, "", 30)
	t.check(plain["heavy"] == [30] and _last_heavy_damage(plain) > 0,
		"%s : relâchement à 30, départ réel du coup à 30" % data.hero_id)
	var impact: int = int(plain["hits"].back()[0]) if not plain["hits"].is_empty() else 30
	for add: int in [1, limit - 1, limit]:
		var run := await _probe(t, data, {0: "H", impact + add: "G"}, "", 30)
		t.check(run["heavy"] == [30] and run["guards"] == ([impact + add] if add == limit else []),
			"%s : garde %s à impact + %d" % [data.hero_id, "acceptée" if add == limit else "refusée", add])
		if add == limit - 1:
			print("B4RECOVERY ", JSON.stringify({"hero": str(data.hero_id), "case": "relache_a_30",
				"strike": 30, "impact": impact, "last_refusal": impact + add, "first_allowed": impact + limit, "hits": run["hits"]}))
	for sequence: String in ["CT", "CTT", "CCCT"]:
		var control := await _probe(t, data, {}, sequence)
		var heavy: Array = control["heavy"]
		var last: int = int(heavy.back()) if not heavy.is_empty() else -1
		t.check(last >= 0 and heavy.size() == (2 if sequence == "CTT" else 1),
			"%s %s : départs réels des lourdes : %s" % [data.hero_id, sequence, heavy])
		if last < 0:
			continue
		var last_impact: int = int(control["hits"].back()[0]) if not control["hits"].is_empty() else last
		for add: int in [limit - 1, limit]:
			var sample := await _probe(t, data, {last_impact + add: "G"}, sequence)
			t.check(sample["heavy"] == heavy and sample["guards"] == ([last_impact + add] if add == limit else []),
				"%s %s : garde %s à impact + %d" % [data.hero_id, sequence, "acceptée" if add == limit else "refusée", add])
		print("B4RECOVERY ", JSON.stringify({"hero": str(data.hero_id), "case": sequence,
			"strike": last, "impact": last_impact, "last_refusal": last_impact + limit - 1,
			"first_allowed": last_impact + limit, "hits": control["hits"]}))


func _roundtrip(t: Node, data: HeroData) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, data)
	var replica: Hero = t._spawn_hero(world, data, 500.0)
	await t._frames(5)
	hero.intent.heavy_pressed = true
	hero.intent.heavy_held = true
	await t.get_tree().physics_frame
	hero.intent.guard_pressed = true
	await t.get_tree().physics_frame
	var movement: Array = bytes_to_var(var_to_bytes(hero.movement_state()))
	var links: Dictionary = movement[33]
	var b4: Array = links.get("b4_heavy", [])
	replica.set_movement_state(movement)
	t.check(b4.size() == 3 and b4[0] == 8 and b4[2] == Vector4i(6, 0, 0, 0)
		and replica._b4_links() == b4,
		"%s : horloge de préparation et refus traversent l’instantané Variant" % data.hero_id)
	links.erase("b4_heavy")
	replica.set_movement_state(movement)
	t.check(replica._b4_links().is_empty(), "%s : ancien instantané sans B4 accepté" % data.hero_id)
	await t._cleanup(world)


func _last_heavy_damage(trial: Dictionary) -> int:
	for hit: Array in trial["hits"]:
		if str(hit[1]).contains("heavy") or str(hit[1]).contains("guillotine") or str(hit[1]).contains("charged"):
			return int(hit[2])
	return 0


func _stamp(hero: Hero) -> Array:
	return [hero.act, hero._b4_preparation, hero._b4_recovery,
		[hero._b4_refused.x, hero._b4_refused.y, hero._b4_refused.z, hero._b4_refused.w], hero.act_time]


func _probe(t: Node, data: HeroData, schedule: Dictionary,
		sequence: String = "", release_tick: int = -1) -> Dictionary:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, data)
	hero.facing = 1
	hero.progress_summary["path"] = PATHS[data.kind]
	hero.ultimate_charge = Hero.ULTIMATE_CHARGE_MAX
	var dummy: TrainingDummy = t._spawn_dummy(world, hero.position.x + 34.0)
	var frame: Array[int] = [-1]
	var hits: Array = []
	dummy.health.damaged.connect(func(info: DamageInfo, _hp: int) -> void:
		hits.append([frame[0], String(info.ability_id), info.amount]))
	var heavy: Array[int] = []
	var light: Array[int] = []
	hero.gesture.connect(func(id: StringName) -> void:
		if id == &"heavy":
			heavy.append(frame[0])
		elif id == &"attack":
			light.append(frame[0]))
	var trace: Array = []
	var guards: Array[int] = []
	var dodges: Array[int] = []
	var zones: Array[int] = []
	var ultimates: Array[int] = []
	await t._frames(5)
	var cursor: int = 0
	for tick: int in STEPS:
		frame[0] = tick
		var letter: String = schedule.get(tick, "")
		if letter.is_empty() and cursor < sequence.length() and hero.state == Hero.State.NORMAL and hero.act == Hero.Act.NONE:
			if sequence[cursor] != "C" or hero.primary_cd.is_ready():
				letter = sequence[cursor]
				cursor += 1
		var before := _stamp(hero)
		var before_cds: Array[float] = [hero.guard_cd.remaining, hero.dodge_cd.remaining,
			hero.zone_cd.remaining, hero.ultimate_cd.remaining]
		hero.intent.attack_pressed = letter == "C"
		hero.intent.attack_held = letter == "C"
		hero.intent.heavy_pressed = letter == "T" or letter == "H"
		hero.intent.heavy_held = letter == "T" or (release_tick > tick)
		hero.intent.guard_pressed = letter == "G"
		hero.intent.dodge_pressed = letter == "D"
		hero.intent.zone_pressed = letter == "Z"
		hero.intent.ultimate_pressed = letter == "U"
		hero.intent.shoot = HeroIntent.encode_aim(Vector2.RIGHT)
		await t.get_tree().physics_frame
		var after_cds: Array[float] = [hero.guard_cd.remaining, hero.dodge_cd.remaining,
			hero.zone_cd.remaining, hero.ultimate_cd.remaining]
		for n: int in after_cds.size():
			if after_cds[n] > before_cds[n]:
				var events: Array = [guards, dodges, zones, ultimates][n]
				events.append(tick)
		trace.append({"before": before, "after": _stamp(hero)})
	await t._cleanup(world)
	return {"guards": guards, "dodges": dodges, "zones": zones,
		"ultimates": ultimates, "heavy": heavy, "hits": hits, "light": light, "trace": trace}
