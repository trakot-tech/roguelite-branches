extends Node
## Outil : une tentative précise, validation complète, erreurs en clair.
## godot --headless --path . res://tests/j8_try.tscn -- --route=b1 --seeds=1000-1005 [--attempt=0]
func _ready() -> void:
	var route: String = "b1"
	var seeds: String = "1000-1000"
	var att: int = 0
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--route="): route = a.substr(8)
		elif a.begins_with("--seeds="): seeds = a.substr(8)
		elif a.begins_with("--attempt="): att = int(a.substr(10))
	var plan: Dictionary = SectorPlans.PLANS[route]
	var gen := SectorGenerator.new(plan)
	var p := seeds.split("-")
	for s: int in range(int(p[0]), int(p[1]) + 1):
		for at: int in range(att, att + 1):
			var res: Dictionary = gen.generate_attempt(s, at)
			var v := SectorValidator.new(res["grid"], res["spawns"])
			v.solid_masses_only = true
			v.zones.assign(res.get("zones", []))
			v.min_loops = int(plan.get("min_loops", 0))
			var rep: Dictionary = v.run()
			if OS.get_cmdline_user_args().has("--detail"):
				for sp: Array in (res["layout"] as Dictionary).get("spans", []):
					var ymin: int = 999
					var ymax: int = 0
					for k: Vector2i in v.main_path:
						if k.x >= int(sp[1]) and k.x < int(sp[2]):
							ymin = mini(ymin, k.y)
							ymax = maxi(ymax, k.y)
					print("   forme ", sp[0], " ", sp[1], "-", sp[2], " chemin y ", ymin, "..", ymax)
				print("   boucles ", v.loops.size(), " zones ", v.zones.size())
			print("TRY ", route, " ", s, " a", at, " ", rep["errors"], " ", res["grid"].width, "x", res["grid"].height)
	get_tree().quit(0)
