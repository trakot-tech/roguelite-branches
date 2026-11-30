extends Node
## Audit « montagne creusée » (7b) : aucune plateforme flottante. Sur le réservoir ou sur des graines (sans validation).
## godot --headless --path . res://tests/j8_mass_audit.tscn -- --pool=a1,b1 | --route=b1 --seeds=300000-300019 [--quiet]
func _ready() -> void:
	var quiet: bool = false
	var bad: int = 0
	var total: int = 0
	var route: String = ""
	var seeds: String = ""
	var pool: PackedStringArray = []
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--pool="): pool = a.substr(7).split(",")
		elif a.begins_with("--route="): route = a.substr(8)
		elif a.begins_with("--seeds="): seeds = a.substr(8)
		elif a == "--quiet": quiet = true
		elif a.begins_with("--form="): SculptBassesTerres.force_form = a.substr(7)
	var sums: Dictionary = {}
	var byform: Dictionary = {}
	if OS.get_cmdline_user_args().has("--raw"):
		SectorGenerator.SOLID_MASSES = false
	for id: String in pool:
		for i: int in MapPool.size(StringName(id)):
			var def: Dictionary = MapPool.load_def(StringName(id), i)
			var r: Dictionary = SectorValidator.audit_masses(def["terrain"])
			total += 1
			bad += _report("%s_%02d" % [id, i], r, sums, quiet)
	if route != "":
		var p := seeds.split("-")
		var plan: Dictionary = SectorPlans.PLANS[route]
		var gen := SectorGenerator.new(plan)
		for s: int in range(int(p[0]), int(p[1]) + 1):
			var res: Dictionary = gen.generate_attempt(s, 0)
			if res.is_empty():
				continue
			total += 1
			var rr: Dictionary = SectorValidator.audit_masses(res["grid"])
			bad += _report("%s s%d" % [route, s], rr, sums, quiet)
			if OS.get_cmdline_user_args().has("--byform"):
				var spans: Array = (res["layout"] as Dictionary).get("spans", [])
				for q: Dictionary in SectorValidator.last_runs:
					var qx: int = (q["cells"] as Array)[0].x if q["bad"] == "bloc detache" else (q["run"] as Array)[0].x
					var nm: String = "?"
					for sp: Array in spans:
						if qx >= int(sp[1]) and qx < int(sp[2]):
							nm = String(sp[0])
					if OS.get_cmdline_user_args().has("--detail"):
						print("  DEF s", s, " ", nm, " ", q["bad"], " ", ((q["cells"] as Array)[0] if q["bad"] == "bloc detache" else q["run"][0]), " n=", ((q["cells"] as Array).size() if q["bad"] == "bloc detache" else (q["run"] as Array).size()), " ", q.get("depth", ""), " ", q.get("left", ""), q.get("right", ""))
					byform[nm + ":" + String(q["bad"])] = int(byform.get(nm + ":" + String(q["bad"]), 0)) + 1
	if not byform.is_empty():
		var ks: Array = byform.keys()
		ks.sort()
		for k2: String in ks:
			print("  FORME ", k2, " ", byform[k2])
	print("AUDIT : %d cartes, %d avec defaut ; cumul %s" % [total, bad, sums])
	get_tree().quit(1 if bad > 0 else 0)


func _report(label: String, r: Dictionary, sums: Dictionary, quiet: bool) -> int:
	var any: bool = false
	for k: String in r:
		if int(r[k]) > 0 and k != "massifs entre galeries":
			any = true
			sums[k] = int(sums.get(k, 0)) + int(r[k])
	sums["massifs entre galeries"] = int(sums.get("massifs entre galeries", 0)) + int(r["massifs entre galeries"])
	if any and not quiet:
		print(label, " ", r)
		for q: Dictionary in SectorValidator.last_runs:
			if q["bad"] == "bloc detache":
				print("   bloc ", (q["cells"] as Array).size(), " cellules, ex. ", (q["cells"] as Array)[0])
			else:
				print("   ", q["bad"], " x=", (q["run"] as Array)[0], " long ", (q["run"] as Array).size(), " ep ", q["depth"], " g/d ", q["left"], q["right"])
	return 1 if any else 0
