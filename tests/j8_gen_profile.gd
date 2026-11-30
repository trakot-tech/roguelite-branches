extends Node
## J8-b unité 6 : profil de la génération, par phase (sculpture, validateur, ReachSim, phénomène).
## godot --headless --path . res://tests/j8_profile.tscn -- --routes=a1,b1 --seeds=1000-1011

func _ready() -> void:
	var routes: Array = ["a1", "b1"]
	var s0: int = 1000
	var s1: int = 1011
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--routes="):
			routes = a.substr(9).split(",")
		elif a.begins_with("--seeds="):
			var p := a.substr(8).split("-")
			s0 = int(p[0])
			s1 = int(p[1])
	for id: String in routes:
		var plan: Dictionary = SectorPlans.PLANS[StringName(id)]
		var tot: Dictionary = {"sculpt": 0, "struct": 0, "simbuild": 0, "rest": 0, "pheno": 0, "n": 0}
		for seed_value: int in range(s0, s1 + 1):
			var gen := SectorGenerator.new(plan)
			for attempt: int in SectorGenerator.MAX_ATTEMPTS:
				var t0: int = Time.get_ticks_usec()
				var res := gen.generate_attempt(seed_value, attempt)
				tot["sculpt"] += Time.get_ticks_usec() - t0
				if res.is_empty():
					continue
				tot["n"] += 1
				var v := SectorValidator.new(res["grid"], res["spawns"])
				v.zones.assign(res.get("zones", []))
				v.min_loops = int(plan.get("min_loops", 0))
				var t1: int = Time.get_ticks_usec()
				var e: Array[String] = v.check_one_way_anchors()
				e.append_array(v.check_floating_solids())
				e.append_array(v.check_hazard_pits())
				tot["struct"] += Time.get_ticks_usec() - t1
				var t2: int = Time.get_ticks_usec()
				var v2 := SectorValidator.new(res["grid"], res["spawns"])
				v2.zones.assign(res.get("zones", []))
				v2.min_loops = int(plan.get("min_loops", 0))
				var rep := v2.run()
				var full: int = Time.get_ticks_usec() - t2
				# part de ReachSim.build seul
				var t3: int = Time.get_ticks_usec()
				var sim := ReachSim.new(res["grid"])
				sim.run_speed = 130.0
				sim.build()
				tot["simbuild"] += Time.get_ticks_usec() - t3
				tot["rest"] += full
				if (rep["errors"] as Array).is_empty():
					var t4: int = Time.get_ticks_usec()
					PhenomenonPlanner.plan(StringName(id), res["grid"], res["spawns"], v2, seed_value)
					tot["pheno"] += Time.get_ticks_usec() - t4
					break
		print("PROFIL %s seeds %d-%d : attempts %d | sculpt %.0f ms | struct %.0f | validateur complet %.0f (dont ReachSim.build ~%.0f, mesure à part) | phénomène %.0f" % [id, s0, s1, tot["n"], tot["sculpt"] / 1000.0, tot["struct"] / 1000.0, tot["rest"] / 1000.0, tot["simbuild"] / 1000.0, tot["pheno"] / 1000.0])
	get_tree().quit(0)
