extends Node
## J8-b unité 6 : attente perçue au changement de secteur (refuge -> route générée), à froid, 1 vCPU.
## - « anticipé » : la génération par tranches a eu le temps de finir au refuge ; on mesure le chargement seul
##   (load_sector) et la plus longue image pendant la préparation ;
## - « arrivée immédiate » : l'équipe part avant la fin (génération restante synchrone dans le chargement) ;
## - « synchrone » : sans anticipation (référence : génération + habillage dans le chargement).
## godot --headless --path . --fixed-fps 60 res://tests/j8_wait_timing.tscn -- --ranges=1000-1059,50000-50059 [--mode=anticipe|immediat|sync]
const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")


func _ready() -> void:
	var ranges: Array = ["1000-1059", "50000-50059"]
	var modes: Array = ["anticipe", "immediat", "sync"]
	var routes: Array = [&"a1", &"b1"]
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--ranges="):
			ranges = a.substr(9).split(",")
		elif a.begins_with("--mode="):
			modes = a.substr(7).split(",")
		elif a.begins_with("--routes="):
			routes = []
			for r: String in a.substr(9).split(","):
				routes.append(StringName(r))
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.generated_routes = true
	arena.use_pool = false  # ces mesures portent sur le GÉNÉRATEUR (le réservoir : tests/j8_pool_timing)
	add_child(arena)
	for i: int in 3:
		await get_tree().physics_frame
	arena.world.world_seed = 0
	var seeds: Array = []
	for r: String in ranges:
		var p := r.split("-")
		for s: int in range(int(p[0]), int(p[1]) + 1):
			seeds.append(s)
	for mode: String in modes:
		for id: StringName in routes:
			var waits: Array = []
			var frames_max: Array = []
			var prep: Array = []
			var sync_attempts: Array = []
			for ex: int in seeds:
				arena.run["expedition"] = ex
				arena._gen_cache.clear()
				arena._free_pregen()
				arena._pregen_queue.clear()
				var worst_frame: float = 0.0
				var t_prep: int = Time.get_ticks_usec()
				if mode != "sync":
					arena.prefetch_routes()
				if mode == "anticipe":
					var last: int = Time.get_ticks_usec()
					while not arena._pregen_queue.is_empty():
						await get_tree().process_frame
						var now: int = Time.get_ticks_usec()
						# l'image comprend _step_pregen (5 ms de budget + l'étape insécable la plus longue)
						worst_frame = maxf(worst_frame, (now - last) / 1000.0)
						last = now
				prep.append((Time.get_ticks_usec() - t_prep) / 1000.0)
				frames_max.append(worst_frame)
				var t0: int = Time.get_ticks_usec()
				arena.load_sector(id)
				waits.append((Time.get_ticks_usec() - t0) / 1000.0)
				if arena.current_gen.is_empty():
					print("REPLI J7 ", id, " ", ex)
				else:
					sync_attempts.append(1 + int(arena.current_gen["a"]))
				await get_tree().physics_frame
				arena.load_sector(SectorDefs.START)
				await get_tree().physics_frame
			var n: int = waits.size()
			waits.sort()
			frames_max.sort()
			prep.sort()
			print("ATTENTE %s %s : %d cartes | chargement : min %.0f médiane %.0f p90 %.0f pire %.0f ms | préparation au refuge (mur) médiane %.0f pire %.0f ms | image la plus longue pendant la préparation : médiane %.0f pire %.0f ms" % [
				mode, id, n, waits[0], waits[n / 2], waits[int(n * 0.9)], waits[n - 1], prep[n / 2], prep[n - 1], frames_max[n / 2], frames_max[n - 1]])
			print("  brut chargement : ", waits.map(func(x: float) -> int: return int(x)))
	get_tree().quit(0)
