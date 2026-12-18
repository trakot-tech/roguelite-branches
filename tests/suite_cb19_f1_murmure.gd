extends RefCounted
## Mesure CB19-F1 (pas un test d'équilibrage prescriptif). Ennemis et kits réels.
## godot --headless --path . --fixed-fps 60 res://tests/test_runner.tscn -- --only=res://tests/suite_cb19_f1_murmure.gd
const HEROES: Array[HeroData] = [
	preload("res://data/heroes/sabreur.tres"), preload("res://data/heroes/mage.tres"),
	preload("res://data/heroes/faucheuse.tres"),
]
const TARGET := preload("res://scenes/enemies/grunt.tscn")
const GEOMETRY := 28.0
const TARGET_HP := 200
const BUDGET := 96
const EARLY_HANDS := 46
const ARMS: Array[String] = ["C", "CCC", "T", "H"]


func run(t: Node) -> void:
	t.check(not SabreurKit.pilot_p04 and not MageKit.pilot_p04 and not FaucheuseKit.pilot_p04,
		"CB19-F1 : contrôles natifs ordinaires, pilotes P04 OFF")
	print("F1MANIFEST ", JSON.stringify({
		"rev": "84f191d", "godot": Engine.get_version_info()["string"], "target": "grunt.tscn",
		"distance_px": GEOMETRY, "hp": TARGET_HP, "timebase_hz": Engine.physics_ticks_per_second,
		"budget_ticks": BUDGET, "default": "aucune voie, aucun talent, aucune relique, arme au rang mesure",
		"arms": {"C": "premier leger solo", "CCC": "trois nouveaux fronts au premier retour effectif",
			"T": "lourde neutre en appui d’une image", "H": "lourde neutre maintenue 46 ticks"},
		"crits": "conditionnes sur vrai tirage moteur par cible identique, n’estime pas une frequence",
		"game": "P04 OFF, visee horizontale, sans mouvement, IA cible coupee pour reproduire exactement la position",
	}))
	for data: HeroData in HEROES:
		for arm: String in ARMS:
			var base := await _probe(t, data, arm, 0)
			_emit(t, base)
			var live := await _probe(t, data, arm, 3, 0, false, false, base["hits"], "non_crit")
			_emit(t, live)
			if data.kind == HeroData.Kind.FAUCHEUSE:
				for souls: int in [25, 50, 100]:
					_emit(t, await _probe(t, data, arm, 0, souls))
					_emit(t, await _probe(t, data, arm, 3, souls))
			elif arm != "CCC":
				_emit(t, await _probe(t, data, arm, 3, 0, false, false, base["hits"], "crit"))
				_emit(t, await _probe(t, data, arm, 3, 0, true, false, base["hits"], "non_crit"))
				_emit(t, await _probe(t, data, arm, 3, 0, true, false, base["hits"], "crit"))
		for arm: String in ["C", "T"]:
			var base := await _probe(t, data, arm, 0, 0, false, true)
			_emit(t, base)
			_emit(t, await _probe(t, data, arm, 3, 0, false, true, base["hits"], "non_crit"))


func _emit(t: Node, result: Dictionary) -> void:
	var hits: Array = result["hits"]
	var direct: Array = hits.filter(func(hit: Dictionary) -> bool: return not hit["derived"])
	var derived: Array = hits.filter(func(hit: Dictionary) -> bool: return hit["derived"])
	result["direct"] = direct.reduce(func(total: int, hit: Dictionary) -> int: return total + int(hit["amount"]), 0)
	result["derived"] = derived.reduce(func(total: int, hit: Dictionary) -> int: return total + int(hit["amount"]), 0)
	print("F1TRACE ", JSON.stringify(result))
	var expected := _expected_direct(str(result["hero"]), str(result["arm"]))
	var label := "%s %s rang %d âme=%d %s %s" % [result["hero"], result["arm"], result["rank"],
		result["souls"], result["talent"], result["branch"]]
	t.check(result["matched"] and direct.size() == expected and (result["total"] > 0 or expected == 0)
		and result["total"] == result["direct"] + result["derived"]
		and derived.all(func(hit: Dictionary) -> bool: return hit["tag"] == "double")
		and result["hero_hp_before"] == result["hero_hp_after"] and result["target_pos"] == [128.0, 320.0],
		"CB19-F1 %s : vrais coups directs, doubles identifiés, mêmes position/PV" % label)


## Coups directs attendus (combos du 17/12, CB-20261217-01/02/03) : trois appuis C donnent 1+1+2 contacts au
## Sabreur et 1+1+2 tirs au Mage ; le Triangle bref seul du Mage ne fait rien ; le Triangle seul de la
## Faucheuse (bref ou maintenu) est la Tornade, deux contacts. Les autres bras gardent un coup (trois pour CCC).
func _expected_direct(hero: String, arm: String) -> int:
	if arm == "CCC":
		return 4 if hero in ["sabreur", "mage"] else 3
	if hero == "mage" and arm == "T":
		return 0
	if hero == "faucheuse" and arm in ["T", "H"]:
		return 2
	return 1


func _spawn_target(world: Node2D, guarded: bool) -> Grunt:
	var enemy: Grunt = TARGET.instantiate()
	enemy.position = Vector2(100.0 + GEOMETRY, 320.0)
	enemy.max_hp = TARGET_HP
	enemy.facing = -1
	world.add_child(enemy)
	enemy.set_physics_process(false)
	enemy.guard_until = 10.0 if guarded else -1.0
	return enemy


func _choose_target(world: Node2D, hero: Hero, guarded: bool, base: Array, branch: String) -> Array:
	if float(hero.stats[&"crit"]) <= 0.0 or base.is_empty():
		return [_spawn_target(world, guarded), true]
	for attempt: int in range(512):
		var candidate := _spawn_target(world, guarded)
		var good := true
		for hit: Dictionary in base:
			var info := DamageInfo.from_player(hero.player_slot, int(hit["amount"]), StringName(hit["ability"]),
				Vector2.ZERO)
			info.tag = StringName(hit["tag"])
			var critical := ProgressEffects._roll(candidate, info, 1) < float(hero.stats[&"crit"])
			if critical != (branch == "crit"):
				good = false
				break
			candidate.health.hp -= ProgressEffects.scale_hit(candidate, info, hero).amount
		candidate.health.hp = TARGET_HP
		if good:
			return [candidate, true]
		world.remove_child(candidate)
		candidate.free()
	return [_spawn_target(world, guarded), false]


func _probe(t: Node, data: HeroData, arm: String, rank: int, souls: int = 0, talent: bool = false,
		guarded: bool = false, base: Array = [], branch: String = "") -> Dictionary:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, data)
	var nodes: Array[StringName] = []
	if talent:
		nodes.append(&"maitrise_katana" if data.kind == HeroData.Kind.SABREUR else &"maitrise_grimoire")
	hero.progress_summary = {"weapon": rank, "nodes": nodes}
	hero.mastery_active = false
	hero.refresh_stats()
	hero.facing = 1
	var kit := hero.kit as FaucheuseKit
	if kit != null and souls > 0:
		kit.soul_gauge().add(souls)
	var selected: Array = _choose_target(world, hero, guarded, base, branch)
	var target: Grunt = selected[0]
	await t._frames(5)
	var before := hero.health.hp
	var state := "—" if kit == null else SoulGauge.stage_label(kit.soul_gauge().stage())
	var tick_ref: Array[int] = [-1]
	var hits: Array = []
	target.damaged.connect(func(info: DamageInfo) -> void:
		hits.append({"tick": tick_ref[0], "ability": str(info.ability_id), "amount": info.amount,
			"tag": str(info.tag), "edge": info.edge, "derived": info.derived,
			"hp_after": target.health.hp, "conditions": target.status_bits()}))
	var taps := 0
	var inputs: Array[int] = []
	for tick: int in BUDGET:
		tick_ref[0] = tick
		var simple: bool = arm in ["C", "CCC"]
		var ready: bool = hero.act == Hero.Act.NONE and hero.state == Hero.State.NORMAL and hero.primary_cd.is_ready()
		var press: bool = simple and taps < arm.length() and ready
		hero.intent.attack_pressed = press
		hero.intent.attack_held = press
		hero.intent.heavy_pressed = not simple and tick == 0
		hero.intent.heavy_held = hero.intent.heavy_pressed or (arm == "H" and tick < EARLY_HANDS)
		hero.intent.shoot = HeroIntent.encode_aim(Vector2.RIGHT)
		if press or hero.intent.heavy_pressed:
			inputs.append(tick)
			taps += 1
		await t.get_tree().physics_frame
	var total := TARGET_HP - target.health.hp
	var result := {"hero": str(data.hero_id), "arm": arm, "rank": rank + 1, "souls": souls, "state": state,
		"weapon_stated_power": hero.stats[&"power"], "guard_power": hero.stats[&"guard_power"], "crit_chance": hero.stats[&"crit"],
		"talent": str(nodes), "target_guard_initial": guarded, "target_guard_final": target.is_guarding(),
		"target_pos": [target.position.x, target.position.y], "hero_hp_before": before, "hero_hp_after": hero.health.hp,
		"branch": "sans_crit_equipe" if float(hero.stats[&"crit"]) == 0.0 else branch,
		"matched": bool(selected[1]), "input_ticks": inputs, "hits": hits, "total": total}
	await t._cleanup(world)
	return result
