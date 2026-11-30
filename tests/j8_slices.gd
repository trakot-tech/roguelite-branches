extends Node
## Plus longue étape insécable de la génération par tranches, par étape. -- --routes=a1,b1 --seeds=1000-1009
func _ready() -> void:
	var routes: Array = ["a1", "b1"]
	var s0: int = 1000
	var s1: int = 1009
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--routes="): routes = a.substr(9).split(",")
		elif a.begins_with("--seeds="):
			var p := a.substr(8).split("-")
			s0 = int(p[0])
			s1 = int(p[1])
	for id: String in routes:
		var agg: Dictionary = {}
		for s: int in range(s0, s1 + 1):
			var job := SectorBuilder.job(StringName(id), s)
			job.with_skin = true
			while not job.step(4000):
				pass
			for k: String in job.slice_max:
				agg[k] = maxi(int(agg.get(k, 0)), int(job.slice_max[k]))
		var keys: Array = agg.keys()
		keys.sort()
		var out: String = ""
		for k: String in keys:
			out += "%s %d ms | " % [k, agg[k] / 1000]
		print("ETAPES ", id, " (pire sur ", s1 - s0 + 1, " graines) : ", out)
	get_tree().quit(0)
