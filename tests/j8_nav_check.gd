extends Node
## J8 : traversée d'un secteur généré par un bot (navigation seule, sans combat), avec diagnostic.
## godot --headless --path . --fixed-fps 60 res://tests/j8_nav_check.tscn -- --sector=a1 --hero=mage --expeditions=1,2,3
## --seeds=… : graines directes au lieu des expéditions ; --loops : parcourt AUSSI chaque boucle trouvée
## par le validateur (le bot passe par ses points, dans l'ordre). Une blessure (ronces) = échec.

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")

var _fails: int = 0
var _miss: int = 0
var _loops: int = 0


func _ready() -> void:
	var sector: StringName = &"a1"
	var hero_id: StringName = &"mage"
	var exps: Array[int] = [1]
	var verbose: bool = false
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--sector="):
			sector = StringName(a.substr(9))
		elif a.begins_with("--hero="):
			hero_id = StringName(a.substr(7))
		elif a.begins_with("--expeditions="):
			exps.clear()
			for s: String in a.substr(14).split(","):
				exps.append(int(s))
		elif a == "--verbose":
			verbose = true
	var direct: bool = false
	var loops: bool = OS.get_cmdline_user_args().has("--loops")
	for a2: String in OS.get_cmdline_user_args():
		if a2.begins_with("--seeds="):
			direct = true
			exps.clear()
			for s2: String in a2.substr(8).split(","):
				exps.append(int(s2))
	for ex: int in exps:
		if not direct and not loops:
			await _cross(sector, hero_id, ex, verbose)
			continue
		var sd: int = ex if direct else SectorBuilder.sector_seed(0, ex, sector)
		var res := SectorGenerator.new(SectorPlans.PLANS[sector]).generate(sd)
		if not res["ok"]:
			print("ECHEC génération ", sector, " ", sd)
			_fails += 1
			continue
		await _cross(sector, hero_id, 1, verbose, res)
		if loops:
			var v: SectorValidator = res["validator"]
			if v.loops.is_empty():
				print("ECHEC ", sector, " ", sd, " : aucune boucle")
				_fails += 1
			for lp: Dictionary in v.loops:
				var pts: Array[Vector2] = []
				for k: Vector2i in lp["points"]:
					pts.append(v.sim.spots[k])
				_loops += 1
				await _cross(sector, hero_id, 1, verbose, res, pts)
	print("NAVIGATION J8 : %d échec(s), %d mouvement(s) raté(s), %d boucle(s) parcourue(s)" % [_fails, _miss, _loops])
	get_tree().quit(1 if _fails > 0 else 0)


func _cross(sector: StringName, hero_id: StringName, expedition: int, verbose: bool, res: Dictionary = {}, points: Array[Vector2] = []) -> void:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.generated_routes = true
	var h: Hero = arena.get_node("Hero")
	h.data = TestArena.hero_data_by_id(hero_id)
	h.use_device_input = false
	add_child(arena)
	for i: int in 3:
		await get_tree().physics_frame
	arena.run["expedition"] = expedition
	if not res.is_empty():
		var sd: int = SectorBuilder.sector_seed(arena.world.world_seed, expedition, sector)
		arena._gen_cache["%s|%d" % [sector, sd]] = SectorBuilder._to_def(sector, SectorDefs.SECTORS[sector], res, SectorPlans.PLANS[sector])
	arena.load_sector(sector)
	for e: Node in get_tree().get_nodes_in_group(&"enemies"):
		e.queue_free()
	var bot := HeroBot.new()
	bot.hero = arena.hero
	bot.offense_enabled = false
	bot.defense_enabled = false
	bot.nav_arena = arena
	bot.debug_nav = verbose
	arena.add_child(bot)
	var gate: Dictionary = arena.sector_def()["gates"][0]
	bot.set_plan(points, gate["id"])
	var hurt: Array[int] = [0]
	arena.hero.hurt.connect(func(_i: DamageInfo) -> void: hurt[0] += 1)
	if not arena.sector_def().has("gen"):
		print("ECHEC ", sector, " expédition ", expedition, " : secteur de repli J7")
		_fails += 1
	var t: int = 0
	var reached: bool = false
	var last := arena.hero.global_position
	var still: int = 0
	while t < 60 * 120:
		await get_tree().physics_frame
		t += 1
		if arena.encounter != sector:
			# Une mort renvoie au refuge : seule la destination de la porte compte.
			reached = String(arena.encounter) == String(gate["to"])
			break
		if arena.hero.global_position.distance_to(last) < 1.0:
			still += 1
		else:
			still = 0
		last = arena.hero.global_position
		if verbose and t % 120 == 0:
			print("  t=%ds %s %s edge=%s" % [t / 60, arena.hero.global_position, bot.last_action, bot._edge.get("kind", "-")])
		if still > 60 * 8:
			break
	var gen: Dictionary = arena.current_gen if arena.encounter == sector else {"s": "?"}
	var ok: bool = reached and hurt[0] == 0
	if hurt[0] > 0:
		print("  BLESSÉ sans ennemi : ", hurt[0], " fois (ronces)")
	if not ok and verbose:
		var sim := arena.nav_sim()
		var cur := bot._spot_under(sim, arena.hero.global_position)
		var goal := sim.nearest_spot(RunGraph.gate_foot(gate))
		var es: Array = []
		for e: Dictionary in sim.edges.get(cur, []):
			es.append("%s:%s" % [e["kind"], e["to"]])
		print("  diag : appui %s (pieds %s), but %s, chemin sûr %d, chemin quelconque %d, mouvements %s" % [cur, sim.spots.get(cur, "?"), goal,
			sim.path(cur, goal, true).size(), sim.path(cur, goal, false).size(), es])
	if not ok:
		_fails += 1
	_miss += bot.nav_misses.size()
	for m: Variant in bot.nav_misses:
		print("  raté : ", m)
	print("%s %s expédition %d (graine %s) : %s en %.1f s%s" % ["ok   " if ok else "ECHEC", sector, expedition, gen.get("s", "?"), hero_id,
		t / 60.0, (" [boucle]" if not points.is_empty() else "") if ok else " — bloqué en %s, action « %s »" % [arena.hero.global_position, bot.last_action]])
	arena.queue_free()
	for i: int in 3:
		await get_tree().physics_frame
