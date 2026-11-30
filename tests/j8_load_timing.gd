extends Node
## J8-b unité 1 : temps de génération et de chargement d'un secteur généré, à froid (cache vidé).
## - « génération » = SectorBuilder.build (génération validée + tracés du phénomène), sans nœud ;
## - « chargement » = TestArena.load_sector complet (génération + TerrainSkin + collisions + apparitions).
## godot --headless --path . --fixed-fps 60 res://tests/j8_load_timing.tscn -- --n=60 [--from=1]
## Les graines sont celles du jeu (monde 0, expéditions from..from+n-1).

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")


func _ready() -> void:
	var n: int = 60
	var from: int = 1
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--n="):
			n = int(a.substr(4))
		elif a.begins_with("--from="):
			from = int(a.substr(7))
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.generated_routes = true
	arena.use_pool = false  # ces mesures portent sur le GÉNÉRATEUR (le réservoir : tests/j8_pool_timing)
	add_child(arena)
	for i: int in 3:
		await get_tree().physics_frame
	arena.world.world_seed = 0
	for id: StringName in [&"a1", &"b1"]:
		var gen_ms: Array = []
		var load_ms: Array = []
		var skin_ms: Array = []
		var attempts: Array = []
		var fallbacks: int = 0
		for ex: int in range(from, from + n):
			arena.run["expedition"] = ex
			arena._gen_cache.clear()
			var sd: int = SectorBuilder.sector_seed(0, ex, id)
			# Génération seule.
			var t0: int = Time.get_ticks_usec()
			var def := SectorBuilder.build(id, sd)
			gen_ms.append((Time.get_ticks_usec() - t0) / 1000.0)
			if not def.has("gen"):
				fallbacks += 1
			else:
				attempts.append(1 + int(def["gen"]["a"]))
			# Habillage + collisions + apparitions seuls (génération déjà en cache).
			arena._gen_cache["%s|%d" % [id, sd]] = def
			var t2: int = Time.get_ticks_usec()
			arena.load_sector(id)
			skin_ms.append((Time.get_ticks_usec() - t2) / 1000.0)
			await get_tree().physics_frame
			arena._gen_cache.clear()
			# Chargement complet (cache vidé : la génération est refaite dedans).
			var t1: int = Time.get_ticks_usec()
			arena.load_sector(id)
			load_ms.append((Time.get_ticks_usec() - t1) / 1000.0)
			if not arena.sector_def().has("gen"):
				print("REPLI J7 pour ", id, " expédition ", ex)
			await get_tree().physics_frame
		gen_ms.sort()
		load_ms.sort()
		skin_ms.sort()
		attempts.sort()
		print("TEMPS %s : %d graines, replis %d" % [id, n, fallbacks])
		print("  génération  : min %.0f  médiane %.0f  p90 %.0f  pire %.0f ms" % [gen_ms[0], gen_ms[n / 2], gen_ms[int(n * 0.9)], gen_ms[n - 1]])
		print("  chargement  : min %.0f  médiane %.0f  p90 %.0f  pire %.0f ms" % [load_ms[0], load_ms[n / 2], load_ms[int(n * 0.9)], load_ms[n - 1]])
		print("  hors génération (habillage, collisions, apparitions) : min %.0f  médiane %.0f  p90 %.0f  pire %.0f ms" % [skin_ms[0], skin_ms[n / 2], skin_ms[int(n * 0.9)], skin_ms[n - 1]])
		print("  tentatives  : médiane %d  pire %d" % [attempts[attempts.size() / 2], attempts[attempts.size() - 1]])
		print("  brut génération : ", gen_ms.map(func(x: float) -> int: return int(x)))
		print("  brut chargement : ", load_ms.map(func(x: float) -> int: return int(x)))
	get_tree().quit(0)
