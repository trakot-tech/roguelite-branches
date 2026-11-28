extends SceneTree
## Répartition des variantes RETENUES (après rejets) : structures, boucles réellement trouvées, trouvaille,
## formes et sous-sols ; plus quasi-doublons (grilles réduites par blocs de 4 cellules, ressemblance > 92 %).
## godot --headless --path . --script res://tests/j8_variety.gd -- --n=60 [--from=1000]
func _init() -> void:
	var n: int = 60
	var from: int = 1000
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--n="):
			n = int(a.substr(4))
		elif a.begins_with("--from="):
			from = int(a.substr(7))
	for id: StringName in SectorPlans.PLANS:
		var c: Dictionary = {}
		var small: Array = []
		var missing: int = 0
		var fails: int = 0
		var times: Array = []
		for s: int in range(from, from + n):
			var t0: int = Time.get_ticks_msec()
			var res := SectorGenerator.new(SectorPlans.PLANS[id]).generate(s)
			times.append(Time.get_ticks_msec() - t0)
			if not res["ok"]:
				fails += 1
				print("%s %d : ECHEC %s" % [id, s, res["report"]["errors"]])
				continue
			if (res["spawns"]["grunts"] as Array).size() < int(SectorPlans.PLANS[id]["spawns"]["grunts"]) or (res["spawns"]["lanceurs"] as Array).size() < int(SectorPlans.PLANS[id]["spawns"]["lanceurs"]):
				missing += 1
			var lay: Dictionary = res["layout"]
			for k: String in lay:
				if lay[k] is Dictionary:
					for b: String in lay[k]:
						_count(c, "%s %s" % [k, b], 1 if lay[k][b] else 0)
				elif lay[k] is Array:
					for f: String in lay[k]:
						_count(c, f, 1)
				else:
					_count(c, "%s=%s" % [k, lay[k]], 1)
			_count(c, "boucles distinctes %d" % res["report"]["bypassable"], 1)
			if id == &"a1":
				var high: bool = false
				for lp: Dictionary in res["report"]["loops"]:
					high = high or (lp["zone"] as Rect2i).end.y <= 94
				_count(c, "boucle au-dessus du niveau bas", 1 if high else 0)
			small.append([s, _reduce(res["grid"])])
		var twins: Array = []
		for i: int in small.size():
			for j: int in range(i + 1, small.size()):
				var r: float = _like(small[i][1], small[j][1])
				if r > 0.92:
					twins.append("%d/%d %.0f %%" % [small[i][0], small[j][0], r * 100.0])
		times.sort()
		var sum: int = 0
		for t: int in times:
			sum += t
		print("%s : %d graines, %d échec(s), %d effectif(s) incomplet(s), temps moyen %d ms, pire %d ms" % [id, n, fails, missing, sum / n, times[-1]])
		print("   ", c)
		print("   quasi-doublons : ", twins)
	quit()


func _count(c: Dictionary, k: String, n: int) -> void:
	c[k] = int(c.get(k, 0)) + n


func _reduce(g: TerrainGrid) -> Dictionary:
	var w: int = g.width / 4
	var h: int = g.height / 4
	var out := PackedByteArray()
	for y: int in h:
		for x: int in w:
			out.append(1 if g.is_solid(x * 4 + 2, y * 4 + 2) else 0)
	return {"w": w, "h": h, "d": out}


## Part des blocs identiques sur la largeur commune (0 si les largeurs diffèrent de plus de 8 %).
func _like(a: Dictionary, b: Dictionary) -> float:
	var w: int = mini(a["w"], b["w"])
	if absi(a["w"] - b["w"]) > w * 0.08:
		return 0.0
	var same: int = 0
	for y: int in a["h"]:
		for x: int in w:
			same += 1 if a["d"][y * a["w"] + x] == b["d"][y * b["w"] + x] else 0
	return float(same) / (w * int(a["h"]))
