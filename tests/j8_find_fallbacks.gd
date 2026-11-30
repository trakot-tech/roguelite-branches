extends Node
## Cherche des graines de repli : valides (validateur complet) dès l'essai 0, avec tracés de phénomène.
## -- --route=a1 --from=7770000 --want=6
func _ready() -> void:
	var id: String = "a1"
	var from: int = 7770000
	var want: int = 6
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--route="): id = a.substr(8)
		elif a.begins_with("--from="): from = int(a.substr(7))
		elif a.begins_with("--want="): want = int(a.substr(7))
	var plan: Dictionary = SectorPlans.PLANS[StringName(id)]
	var found: Array = []
	var s: int = from
	while found.size() < want and s < from + 400:
		var gen := SectorGenerator.new(plan)
		var res := gen.generate_attempt(s, 0)
		if not res.is_empty():
			var v := SectorValidator.new(res["grid"], res["spawns"])
			v.solid_masses_only = SectorGenerator.SOLID_MASSES
			v.zones.assign(res.get("zones", []))
			v.min_loops = int(plan.get("min_loops", 0))
			var rep := v.run()
			if (rep["errors"] as Array).is_empty():
				var ph := PhenomenonPlanner.plan(StringName(id), res["grid"], res["spawns"], v, s)
				if ph.size() >= 1:
					found.append(s)
					print("FALLBACK ", id, " ", s, " chemin ", rep["path_len"], " boucles ", rep["bypassable"], " phénomènes ", ph.size())
		s += 1
	print("RESULT ", id, " ", found)
	get_tree().quit(0)
