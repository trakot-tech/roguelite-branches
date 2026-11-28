extends SceneTree
## Profil de la génération J8 : temps par phase, causes de rejet des tentatives, et empreinte du graphe
## (pour vérifier qu'une optimisation du simulateur ne change AUCUN résultat).
## godot --headless --path . --script res://tests/j8_profile.gd -- --plan=b1 --n=8 [--digest] [--only-digest]
func _init() -> void:
	var from: int = 1000
	var n: int = 8
	var which: String = "all"
	var digest: bool = false
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--n="):
			n = int(a.substr(4))
		elif a.begins_with("--from="):
			from = int(a.substr(7))
		elif a.begins_with("--plan="):
			which = a.substr(7)
		elif a == "--digest":
			digest = true
	for id: StringName in SectorPlans.PLANS:
		if which != "all" and String(id) != which:
			continue
		var fails: Dictionary = {}
		var times: Array = []
		var ph: Dictionary = {"sculpt": 0, "build": 0, "links": 0, "reste": 0}
		for s: int in range(from, from + n):
			var gen := SectorGenerator.new(SectorPlans.PLANS[id])
			var t_all: int = Time.get_ticks_msec()
			var used: int = 0
			for at: int in SectorGenerator.MAX_ATTEMPTS:
				used += 1
				var t0: int = Time.get_ticks_msec()
				var res := gen.generate_attempt(s, at)
				var t1: int = Time.get_ticks_msec()
				ph["sculpt"] += t1 - t0
				if res.is_empty():
					fails["assemblage"] = int(fails.get("assemblage", 0)) + 1
					continue
				if digest:
					var sim := ReachSim.new(res["grid"])
					sim.run_speed = 130.0
					sim.build()
					var t2: int = Time.get_ticks_msec()
					sim.build_links()
					var t3: int = Time.get_ticks_msec()
					ph["build"] += t2 - t1
					ph["links"] += t3 - t2
					var ek: Array = []
					for k: Vector2i in sim.edges:
						for e: Dictionary in sim.edges[k]:
							ek.append([k, e["to"], e["kind"], e["hazard"], (e["variants"] as Array).size()])
					var lk: Array = []
					for i: int in sim.links.size():
						var ks: Array = (sim.links[i] as Dictionary).keys()
						ks.sort()
						lk.append(ks)
					print("DIGEST %s %d/%d appuis %d arêtes %s liaisons %s" % [id, s, at, sim.spots.size(), str(ek).md5_text().left(10), str(lk).md5_text().left(10)])
					break
				var v := SectorValidator.new(res["grid"], res["spawns"])
				v.zones.assign(res.get("zones", []))
				v.min_loops = int(SectorPlans.PLANS[id].get("min_loops", 0))
				var rep := v.run()
				ph["reste"] += Time.get_ticks_msec() - t1
				if (rep["errors"] as Array).is_empty():
					break
				for er: String in rep["errors"]:
					var key: String = er.get_slice("(", 0).left(34)
					fails[key] = int(fails.get(key, 0)) + 1
				print("  rejet %s %d/%d %s : %s" % [id, s, at, res.get("layout", {}), (rep["errors"] as Array).slice(0, 2)])
			times.append(Time.get_ticks_msec() - t_all)
		times.sort()
		print("%s : total %s ms ; phases %s ; rejets %s" % [id, times, ph, fails])
	quit()
