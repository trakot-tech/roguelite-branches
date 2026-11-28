extends Node
## Régressions J8 : grilles qui ont bloqué les bots (générateur v1), traversées par de VRAIS héros.
## Ces terrains sont d'ANCIENNES géométries : le test vérifie qu'aucun héros n'y reste bloqué quand
## le validateur y trouve un chemin tolérant, et affiche pourquoi quand il n'en trouve pas.
const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")


func _ready() -> void:
	var verbose: bool = OS.get_cmdline_user_args().has("--verbose")
	var fails: int = 0
	for file: String in DirAccess.get_files_at("res://tests/fixtures_j8"):
		if not file.ends_with(".json"):
			continue
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures_j8/" + file))
		var grid := grid_from(d)
		var sp: Dictionary = {}
		for k: String in d["spawns"]:
			var v: Array = d["spawns"][k]
			if k == "entry" or k == "exit":
				sp[k] = Vector2(v[0], v[1])
			else:
				var a: Array[Vector2] = []
				for p: Array in v:
					a.append(Vector2(p[0], p[1]))
				sp[k] = a
		var val := SectorValidator.new(grid, sp)
		val.structure_checks = false
		val.full_report = true
		var rep := val.run()
		print("%s : chemin tolérant %s" % [file, "oui (%d étapes)" % val.main_plan.size() if not val.main_path.is_empty() else "NON"])
		for e: String in rep["errors"]:
			print("      - ", e)
		for hid: StringName in [&"sabreur", &"mage"]:
			var r := await cross(d, grid, sp, val, hid, verbose)
			print("      %s : %s en %.0f s, mouvements ratés %d, blessures %d" % [hid, "traversé" if r["ok"] else "BLOQUÉ en %s (%s)" % [r["pos"], r["act"]], r["t"], r["miss"], r["hurt"]])
			if verbose or r["hurt"] > 0:
				for m: Dictionary in r["misses"]:
					print("        raté : %s %s -> %s, réel %s" % [m["kind"], val.sim.spots[m["from"]], val.sim.spots[m["to"]], m["reel"]])
			if not r["ok"] or (r["hurt"] > 0 and file.begins_with("b1")):
				fails += 1
	fails += pit_rule()
	print("REGRESSIONS J8 : %d blocage(s)" % fails)
	get_tree().quit(1 if fails > 0 else 0)


## Le défaut des expéditions 14 et 15 (v2) : fosse à ronces affleurant la rive. Les grilles fautives
## n'ayant pas été figées, on RECONSTRUIT le défaut : rive droite de chaque fosse abaissée au niveau des
## ronces. La règle du validateur doit refuser la grille abîmée et accepter la grille saine.
static func pit_rule() -> int:
	var bad: int = 0
	for file: String in ["b1_v2_exp14_1141086061.json", "b1_v2_exp15_1836158044.json"]:
		var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures_j8/" + file))
		var sound: int = SectorValidator.new(grid_from(d), {}).check_hazard_pits().size()
		var g := grid_from(d)
		var cuts: int = 0
		for y: int in range(2, g.height):
			for x: int in range(1, g.width - 8):
				if g.get_cell(x, y) == TerrainGrid.HAZARD and g.get_cell(x + 1, y) == TerrainGrid.SOLID:
					cuts += 1
					for dx: int in range(1, 8):
						for dy: int in range(1, 4):
							if g.is_solid(x + dx, y - dy):
								g.set_cell(x + dx, y - dy, TerrainGrid.AIR)
		var found: int = SectorValidator.new(g, {}).check_hazard_pits().size()
		var ok: bool = sound == 0 and cuts > 0 and found >= cuts
		print("%s : règle des fosses %s (saine : %d erreur ; %d rives abaissées, %d détectées)" % [file, "ok" if ok else "ECHEC", sound, cuts, found])
		if not ok:
			bad += 1
	return bad


static func grid_from(d: Dictionary) -> TerrainGrid:
	var rows: Array = d["rows"]
	var g := TerrainGrid.new((rows[0] as String).length(), rows.size())
	g.origin = Vector2(d["origin"][0], d["origin"][1])
	g.style = StringName(d["style"])
	for y: int in g.height:
		for x: int in g.width:
			g.set_cell(x, y, ".#=^".find((rows[y] as String)[x]))
	return g


func cross(d: Dictionary, grid: TerrainGrid, sp: Dictionary, val: SectorValidator, hid: StringName, verbose: bool) -> Dictionary:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.generated_routes = true
	var h: Hero = arena.get_node("Hero")
	h.data = TestArena.hero_data_by_id(hid)
	h.use_device_input = false
	add_child(arena)
	for i: int in 3:
		await get_tree().physics_frame
	var sec := StringName(d.get("sector", "a1"))
	var res: Dictionary = {"grid": grid, "spawns": sp, "seed": int(d["seed"]), "attempt": 0, "checksum": grid.checksum()}
	var def := SectorBuilder._to_def(sec, SectorDefs.SECTORS[sec], res, SectorPlans.PLANS[sec])
	def["nav"] = val.sim
	def["grunts"] = []
	def["lanceurs"] = []  # seules les ronces peuvent blesser ici
	var sd := SectorBuilder.sector_seed(arena.world.world_seed, int(arena.run["expedition"]), sec)
	arena._gen_cache["%s|%d" % [sec, sd]] = def
	arena.load_sector(sec)
	var hurt: Array[int] = [0]
	var bot_box: Array = []
	arena.hero.hurt.connect(func(i2: DamageInfo) -> void:
		hurt[0] += 1
		print("        blessure (", i2.ability_id, ") en ", arena.hero.global_position, " ; ", bot_box[0].last_action if not bot_box.is_empty() else ""))
	var bot := HeroBot.new()
	bot.hero = arena.hero
	bot.offense_enabled = false
	bot.defense_enabled = false
	bot.nav_arena = arena
	bot.debug_nav = verbose
	arena.add_child(bot)
	bot_box.append(bot)
	bot.set_plan([], def["gates"][0]["id"])
	var t: int = 0
	while t < 60 * 90 and arena.encounter == sec:
		await get_tree().physics_frame
		t += 1
	var out: Dictionary = {"ok": String(arena.encounter) == String(def["gates"][0]["to"]), "pos": arena.hero.global_position, "act": bot.last_action, "t": t / 60.0, "miss": bot.nav_misses.size(), "hurt": hurt[0], "misses": bot.nav_misses}
	arena.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame
	return out
