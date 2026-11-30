extends Node
## Raisons de rejet des tentatives et coût (unité 6). -- --routes=a1 --seeds=1000-1029
func _ready() -> void:
	var routes: Array = ["a1", "b1"]
	var s0: int = 1000
	var s1: int = 1029
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--routes="):
			routes = a.substr(9).split(",")
		elif a.begins_with("--seeds="):
			var p := a.substr(8).split("-")
			s0 = int(p[0])
			s1 = int(p[1])
	for id: String in routes:
		var plan: Dictionary = SectorPlans.PLANS[StringName(id)]
		var reasons: Dictionary = {}
		var ms: Dictionary = {}
		for seed_value: int in range(s0, s1 + 1):
			var gen := SectorGenerator.new(plan)
			for attempt: int in SectorGenerator.MAX_ATTEMPTS:
				var res := gen.generate_attempt(seed_value, attempt)
				if res.is_empty():
					reasons["assemblage"] = int(reasons.get("assemblage", 0)) + 1
					continue
				var v := SectorValidator.new(res["grid"], res["spawns"])
				v.zones.assign(res.get("zones", []))
				v.min_loops = int(plan.get("min_loops", 0))
				var t: int = Time.get_ticks_usec()
				var rep := v.run()
				var d: float = (Time.get_ticks_usec() - t) / 1000.0
				var errs: Array = rep["errors"]
				var key: String = "OK" if errs.is_empty() else String(errs[0]).substr(0, 22)
				reasons[key] = int(reasons.get(key, 0)) + 1
				ms[key] = float(ms.get(key, 0.0)) + d
				if errs.is_empty():
					break
		print("RAISONS ", id, " ", reasons)
		print("   ms cumulées ", ms)
	get_tree().quit(0)
