extends Node
## J8-b u3 : un bot (avec combat) traverse une route générée, du refuge au carrefour, pour des cartes PRÉCISES du
## réservoir. La carte est tirée par le chargement NORMAL (graine du monde choisie pour que `MapPool.pick` la désigne).
## godot --headless --path . --fixed-fps 60 res://tests/j8_route_bot.tscn -- --plan=a1 --hero=mage --cards=0-47 [--timeout=150] [--verbose]
## Code de sortie 0 = toutes les cartes traversées (arrivée au carrefour) sans repli J7.

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")

var _verbose: bool = false
## --intro : l'expédition est la n°2 avec l'introduction surnaturelle programmée ; on vérifie qu'elle SURVIENT devant le bot.
var _intro: bool = false


func _ready() -> void:
	var plan: StringName = &"a1"
	var hero_id: StringName = &"mage"
	var cards: Array[int] = []
	var timeout_s: float = 150.0
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--plan="):
			plan = StringName(a.substr(7))
		elif a.begins_with("--hero="):
			hero_id = StringName(a.substr(7))
		elif a.begins_with("--timeout="):
			timeout_s = float(a.substr(10))
		elif a == "--intro":
			_intro = true
		elif a == "--verbose":
			_verbose = true
		elif a.begins_with("--cards="):
			for part: String in a.substr(8).split(","):
				if part.contains("-"):
					var ab: PackedStringArray = part.split("-")
					for i: int in range(int(ab[0]), int(ab[1]) + 1):
						cards.append(i)
				else:
					cards.append(int(part))
	var fails: Array[String] = []
	var okn: int = 0
	for idx: int in cards:
		var r: Dictionary = await _one(plan, hero_id, idx, timeout_s)
		print("%s %s #%d %s : %s" % ["ok   " if r["ok"] else "ECHEC", plan, idx, hero_id, r["msg"]])
		if r["ok"]:
			okn += 1
		else:
			fails.append("%s#%d" % [plan, idx])
	print("ROUTE BOT %s %s : %d/%d cartes traversees ; echecs : %s" % [plan, hero_id, okn, cards.size(), str(fails)])
	get_tree().quit(1 if not fails.is_empty() else 0)


func _seed_for(plan: StringName, idx: int) -> int:
	for s: int in range(1, 100000):
		if MapPool.pick(s, 2 if _intro else 1, plan) == idx:
			return s
	return -1


func _one(plan: StringName, hero_id: StringName, idx: int, timeout_s: float) -> Dictionary:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.generated_routes = true
	arena.auto_respawn = true
	var h: Hero = arena.get_node("Hero")
	h.data = TestArena.hero_data_by_id(hero_id)
	h.use_device_input = false
	add_child(arena)
	for i: int in 3:
		await get_tree().physics_frame
	arena.world.world_seed = _seed_for(plan, idx)
	if _intro:
		arena.world.supernatural_intro_pending = true
		arena.load_sector(SectorDefs.START)  # nouvelle expédition (n°2) avec l'introduction programmée
		await get_tree().physics_frame
	var bot := HeroBot.new()
	bot.hero = arena.hero
	bot.noise_seed = idx
	bot.collect_rewards = false
	bot.debug_nav = _verbose
	arena.add_child(bot)
	var runner := RouteRunner.new()
	runner.route = "A" if plan == &"a1" else "B"
	arena.add_child(runner)
	var bots: Array[HeroBot] = [bot]
	runner.start(arena, bots)
	var t: int = 0
	var foes: int = 0
	var min_left: int = 99999
	var rec: Dictionary = {"ident": {}, "wipes": 0}
	arena.encounter_outcome.connect(func(o: Dictionary) -> void:
		if o["result"] == "defeat":
			rec["wipes"] = int(rec["wipes"]) + 1)
	var seen_route: bool = false
	var still: int = 0
	var last: Vector2 = Vector2.ZERO
	var ok: bool = false
	var msg: String = ""
	while t < int(timeout_s * 60.0):
		await get_tree().physics_frame
		t += 1
		if arena.encounter == plan:
			if not seen_route:
				seen_route = true
				rec["ident"] = arena.map_identity()
				foes = arena._remaining
				var dd: Dictionary = arena.sector_def()
				rec["zone"] = dd["phenomena"]["intro"]["zone"] if dd.has("phenomena") and (dd["phenomena"] as Dictionary).has("intro") else Rect2()
				rec["imprint"] = arena.imprint != null and is_instance_valid(arena.imprint)
				rec["intro_flag"] = arena.imprint != null and is_instance_valid(arena.imprint) and arena.imprint.intro
				if _verbose:
					var d: Dictionary = arena.sector_def()
					print("   entree %s portes %s largeur %s origine %s" % [d["entries"], d["gates"].map(func(g: Dictionary) -> Rect2: return g["rect"]), d["width"], (d["terrain"] as TerrainGrid).origin])
			min_left = mini(min_left, arena._remaining)
		if _verbose and arena.encounter == plan and t % 30 == 0 and absf(arena.hero.global_position.x - (rec.get("zone", Rect2()) as Rect2).get_center().x) < 300.0:
			print("   zone? %s" % arena.hero.global_position)
		if arena.encounter == plan and (rec.get("zone", Rect2()) as Rect2).has_point(arena.hero.global_position):
			rec["entered"] = true
		if arena.imprint != null and is_instance_valid(arena.imprint) and arena.imprint.surfacings > 0:
			rec["surfaced"] = true
		if arena.encounter == SectorDefs.CONVERGENCE:
			ok = true
			break
		if _verbose and t % 300 == 0:
			var en: Array[String] = []
			for e: Node in get_tree().get_nodes_in_group(&"enemies"):
				en.append("%s@%s" % [e.name, (e as Node2D).global_position])
			print("   t=%ds %s %s pv %d restants %d : %s" % [t / 60, arena.hero.global_position, bot.last_action, arena.hero.health.hp, arena._remaining, ", ".join(en)])
	var ident: Dictionary = rec["ident"]
	if not seen_route:
		ok = false
		msg = "route jamais atteinte (secteur %s)" % arena.encounter
	elif ident.is_empty() or int(ident["index"]) != idx:
		ok = false
		msg = "identite de carte inattendue %s (repli J7 ?)" % str(ident)
	elif ok and _intro and not bool(rec.get("surfaced", false)):
		ok = false
		msg = "INTRODUCTION ABSENTE : le phenomene n'a jamais affleure devant le bot (zone %s, franchie par le bot : %s, imprint cree %s, intro %s)" % [rec.get("zone"), rec.get("entered", false), rec.get("imprint"), rec.get("intro_flag")]
	elif ok:
		msg = "carrefour en %.0f s, ennemis %d tues sur %d, equipe vaincue %d fois" % [t / 60.0, foes - min_left, foes, rec["wipes"]]
	else:
		msg = "BLOQUE %s, action « %s », secteur %s, pv %d, ennemis restants %d/%d, vaincue %d fois" % [arena.hero.global_position, bot.last_action,
			arena.encounter, arena.hero.health.hp, arena._remaining, foes, rec["wipes"]]
	bot.queue_free()
	runner.queue_free()
	arena.queue_free()
	for i: int in 3:
		await get_tree().physics_frame
	return {"ok": ok, "msg": msg, "killed": foes - min_left, "foes": foes}
