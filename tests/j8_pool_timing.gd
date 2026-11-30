extends Node
## J8-b u6b : attente au changement de secteur avec le RÉSERVOIR (VM 1 vCPU, headless), sur les 96 cartes
## (expéditions 1..48 = chaque carte de chaque route une fois).
##  - « immédiat » : l'équipe part sans préparation (décodage + habillage dans le chargement) ;
##  - « anticipé » : préparation au refuge (décodage + habillage par tranches de 8 ms), puis chargement seul ;
##    on relève aussi la plus longue image pendant la préparation.
## godot --headless --path . --fixed-fps 60 res://tests/j8_pool_timing.tscn
const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")


func _ready() -> void:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.generated_routes = true
	add_child(arena)
	for i: int in 3:
		await get_tree().physics_frame
	arena.world.world_seed = 0
	var g0: int = SectorGenerator.attempts_made + SectorValidator.started + ReachSim.builds
	for mode: String in ["immediat", "anticipe"]:
		var waits: Dictionary = {&"a1": [], &"b1": []}
		var decodes: Array = []
		var frames: Array = []
		var preps: Array = []
		for ex: int in range(1, 49):
			arena.run["expedition"] = ex
			arena._gen_cache.clear()
			arena._free_pregen()
			arena._pregen_queue.clear()
			var worst: float = 0.0
			var t_prep: int = Time.get_ticks_usec()
			if mode == "anticipe":
				arena.prefetch_routes()
				var last: int = Time.get_ticks_usec()
				while not arena._pregen_queue.is_empty():
					await get_tree().process_frame
					var now: int = Time.get_ticks_usec()
					worst = maxf(worst, (now - last) / 1000.0)
					last = now
				frames.append(worst)
				preps.append((Time.get_ticks_usec() - t_prep) / 1000.0)
			for id: StringName in [&"a1", &"b1"]:
				if mode == "immediat":
					arena._gen_cache.clear()
					arena._free_pregen()
					arena._pregen_queue.clear()
					var td: int = Time.get_ticks_usec()
					MapPool.load_def(id, arena.pool_index_for(id))
					decodes.append((Time.get_ticks_usec() - td) / 1000.0)
				var t0: int = Time.get_ticks_usec()
				arena.load_sector(id)
				waits[id].append((Time.get_ticks_usec() - t0) / 1000.0)
				if arena.map_identity().is_empty():
					print("REPLI J7 ", id, " ", ex)
				await get_tree().physics_frame
			# Retour au refuge (le refuge ouvre l'expédition suivante : on refixe l'expédition mesurée au tour d'après).
			arena.load_sector(SectorDefs.START)
			await get_tree().physics_frame
		for id: StringName in [&"a1", &"b1"]:
			var w: Array = waits[id]
			w.sort()
			print("CHARGEMENT %s %s : %d cartes | min %.0f médiane %.0f p90 %.0f pire %.0f ms" % [mode, id, w.size(), w[0], w[w.size() / 2], w[int(w.size() * 0.9)], w[w.size() - 1]])
		if mode == "immediat":
			decodes.sort()
			print("DÉCODAGE seul (lecture .res + Zstd + empreinte + définition) : %d cartes | médiane %.1f pire %.1f ms" % [decodes.size(), decodes[decodes.size() / 2], decodes[decodes.size() - 1]])
		else:
			frames.sort()
			preps.sort()
			print("PRÉPARATION au refuge (a1+b1) : %d refuges | durée murale médiane %.0f pire %.0f ms | image la plus longue : médiane %.0f pire %.0f ms" % [frames.size(), preps[preps.size() / 2], preps[preps.size() - 1], frames[frames.size() / 2], frames[frames.size() - 1]])
	var g1: int = SectorGenerator.attempts_made + SectorValidator.started + ReachSim.builds
	print("APPELS générateur+validateur+ReachSim pendant les mesures : %d" % [g1 - g0])
	get_tree().quit(0)
