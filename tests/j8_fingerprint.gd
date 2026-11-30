extends Node
## J8-b unité 6 : empreinte complète (grille, placements, nav, phénomène) pour chaque route et graine.
## godot --headless --path . res://tests/j8_fingerprint.tscn -- [--sync|--sliced] [--ranges=1000-1059,50000-50059] [--routes=a1,b1]
## Une ligne par carte : « FP route graine tentatives empreinte ». Comparer deux sorties avec diff.
func _ready() -> void:
	var ranges: Array = ["1000-1059", "50000-50059"]
	var routes: Array = ["a1", "b1"]
	var sliced: bool = false
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--ranges="):
			ranges = a.substr(9).split(",")
		elif a.begins_with("--routes="):
			routes = a.substr(9).split(",")
		elif a == "--sliced":
			sliced = true
	for id: String in routes:
		for r: String in ranges:
			var p := r.split("-")
			for s: int in range(int(p[0]), int(p[1]) + 1):
				var t0: int = Time.get_ticks_usec()
				var def: Dictionary
				if sliced:
					var job = SectorBuilder.job(StringName(id), s)
					while not job.step(3000):
						pass
					def = job.result()
				else:
					def = SectorBuilder.build(StringName(id), s)
				print("FP %s %d %s %s  [%d ms]" % [id, s, def.get("gen", {}).get("a", -1) + 1, def_fingerprint(def), (Time.get_ticks_usec() - t0) / 1000])
	get_tree().quit(0)


static func def_fingerprint(def: Dictionary) -> String:
	var parts: Array = [def.get("gen", {}).get("c", "repli")]
	parts.append(var_to_str(def.get("spawns", {})))
	parts.append(var_to_str(def.get("phenomena", {})))
	parts.append(var_to_str(def.get("solid", [])))
	parts.append(var_to_str(def.get("platforms", [])))
	parts.append(var_to_str(def.get("hazards", [])))
	parts.append(var_to_str(def.get("gates", [])))
	# La version d'identité est neutralisée à 8 : la v9 ne change que la suite d'essais (plafond), pas les cartes.
	var gen_id: Dictionary = (def.get("gen", {}) as Dictionary).duplicate()
	if gen_id.has("v"):
		gen_id["v"] = 8
	parts.append(var_to_str(gen_id))
	var sim: ReachSim = def.get("nav")
	if sim != null:
		parts.append(str(sim.spots.size()) + "/" + str(sim.run_spots.size()) + "/" + str(sim.sims_run))
		parts.append(var_to_str(sim.links.size()))
		var lk: Array = []
		for l: Dictionary in sim.links:
			var ks: Array = l.keys()
			ks.sort()
			lk.append(ks)
		parts.append(var_to_str(lk))
	return ("%x" % "|".join(parts).hash())
