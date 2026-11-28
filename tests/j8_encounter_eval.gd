extends Node
## J8-a, point 4 : densité des rencontres. Compare, sur les mêmes graines, les effectifs ACTUELS (plan J7)
## et la PROPOSITION (EncounterPlanner), avec des bots qui combattent. Mesure comparative seulement : un bot
## n'est pas un joueur, et aucune valeur de combat n'est modifiée.
## godot --headless --path . --fixed-fps 60 res://tests/j8_encounter_eval.tscn -- --seeds=1000,1001 [--sector=b1] [--only-count]
const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")


func _ready() -> void:
	var seeds: Array[int] = [1000, 1001, 1002, 1003]
	var sectors: Array[StringName] = [&"a1", &"b1"]
	var count_only: bool = false
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--seeds="):
			seeds.clear()
			for s: String in a.substr(8).split(","):
				seeds.append(int(s))
		elif a.begins_with("--sector="):
			sectors = [StringName(a.substr(9))]
		elif a == "--only-count":
			count_only = true
	for id: StringName in sectors:
		var agg: Dictionary = {}
		for s2: int in seeds:
			var res := SectorGenerator.new(SectorPlans.PLANS[id]).generate(s2)
			if not res["ok"]:
				continue
			var v: SectorValidator = res["validator"]
			var prog := EncounterPlanner.progress(v)
			var length: float = prog[prog.size() - 1]
			var prop := EncounterPlanner.propose(res)
			var pg: Array[Vector2] = []
			var pl: Array[Vector2] = []
			var names: Dictionary = {}
			for e: Dictionary in prop:
				(pg if e["kind"] == &"grunt" else pl).append(e["pos"])
				names[e["group"]] = e["label"]
			var cg: Array = res["spawns"]["grunts"]
			var cl: Array = res["spawns"]["lanceurs"]
			print("%s graine %d : parcours %.0f px ; actuel %d fantassins + %d lanceurs, plus long vide %.0f px ; proposé %d + %d en %d groupes %s, plus long vide %.0f px" % [
				id, s2, length, cg.size(), cl.size(), _gap(v, prog, cg + cl), pg.size(), pl.size(), names.size(), names.values(), _gap(v, prog, pg + pl)])
			_add(agg, "longueur", length)
			_add(agg, "actuel ennemis", cg.size() + cl.size())
			_add(agg, "actuel vide", _gap(v, prog, cg + cl))
			_add(agg, "proposé ennemis", prop.size())
			_add(agg, "proposé vide", _gap(v, prog, pg + pl))
			if count_only:
				continue
			for hid: StringName in [&"sabreur", &"mage"]:
				for mode: String in ["actuel", "proposé"]:
					var r := await _fight(id, res, hid, cg if mode == "actuel" else pg, cl if mode == "actuel" else pl)
					print("    %s %s : %s en %.0f s, PV perdus %d %%, ennemis vaincus %d/%d" % [hid, mode, "sortie" if r["ok"] else "non sorti (%s)" % r["why"], r["t"], roundi(r["lost"] * 100.0), r["kills"], r["n"]])
					for key: String in ["t", "lost", "kills"]:
						_add(agg, "%s %s %s" % [hid, mode, key], r[key])
					_add(agg, "%s %s sorties" % [hid, mode], 1.0 if r["ok"] else 0.0)
		for k: String in agg:
			print("MOYENNE %s %s : %.2f" % [id, k, agg[k][0] / agg[k][1]])
	get_tree().quit()


func _add(d: Dictionary, k: String, x: float) -> void:
	var e: Array = d.get(k, [0.0, 0.0])
	d[k] = [e[0] + x, e[1] + 1.0]


## Plus longue distance du chemin principal sans ennemi à moins de 180 px.
func _gap(v: SectorValidator, prog: PackedFloat32Array, pos: Array) -> float:
	var last: float = 0.0
	var worst: float = 0.0
	for i: int in v.main_path.size():
		var p: Vector2 = v.sim.spots[v.main_path[i]]
		for q: Vector2 in pos:
			if p.distance_to(q) < 180.0:
				worst = maxf(worst, prog[i] - last)
				last = prog[i]
				break
	return maxf(worst, prog[prog.size() - 1] - last)


func _fight(sec: StringName, res: Dictionary, hid: StringName, grunts: Array, lanceurs: Array) -> Dictionary:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.generated_routes = true
	var h: Hero = arena.get_node("Hero")
	h.data = TestArena.hero_data_by_id(hid)
	h.use_device_input = false
	add_child(arena)
	for i: int in 3:
		await get_tree().physics_frame
	var def := SectorBuilder._to_def(sec, SectorDefs.SECTORS[sec], res, SectorPlans.PLANS[sec])
	def["grunts"] = grunts
	def["lanceurs"] = lanceurs
	var sd := SectorBuilder.sector_seed(arena.world.world_seed, int(arena.run["expedition"]), sec)
	arena._gen_cache["%s|%d" % [sec, sd]] = def
	arena.load_sector(sec)
	await get_tree().physics_frame
	var bot := HeroBot.new()
	bot.hero = arena.hero
	bot.nav_arena = arena
	arena.add_child(bot)
	bot.set_plan([], def["gates"][0]["id"])
	var n: int = _alive()
	var alive: int = n
	var lost: Array[int] = [0]
	arena.hero.hurt.connect(func(info: DamageInfo) -> void: lost[0] += info.amount)
	var t: int = 0
	var mhp: float = arena.hero.health.max_hp
	while t < 60 * 180 and arena.encounter == sec and arena.hero.health.hp > 0:
		await get_tree().physics_frame
		t += 1
		if t % 10 == 0 and arena.encounter == sec:
			alive = _alive()
			if OS.get_cmdline_user_args().has("--trace") and t % 60 == 0 and t > 60 * 40:
				var ne := bot._nearest_enemy()
				print("      t=%d %s %s ; ennemi %s %s" % [t / 60, arena.hero.global_position.round(), bot.last_action, ne.global_position.round() if ne != null else Vector2.ZERO, ne.get_script().get_global_name() if ne != null else ""])
	var out: Dictionary = {"ok": String(arena.encounter) == String(def["gates"][0]["to"]), "t": t / 60.0, "lost": lost[0] / mhp, "kills": n - alive, "n": n,
		"why": "mort" if arena.hero.health.hp <= 0 else String(arena.encounter) if arena.encounter != sec else bot.last_action}
	arena.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame
	return out


func _alive() -> int:
	var n: int = 0
	for e: Node in get_tree().get_nodes_in_group(&"enemies"):
		if not e.is_queued_for_deletion() and e is Enemy and (e as Enemy).health.hp > 0:
			n += 1
	return n
