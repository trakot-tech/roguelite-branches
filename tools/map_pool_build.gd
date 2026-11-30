extends Node
## Outil HORS LIGNE du réservoir de cartes (J8-b unité 6b). Deux phases, reprenables :
##  1. candidats : génère (générateur v9 actuel, validation complète) des cartes pour une plage de graines
##     et écrit, dans --dir, un fichier .card (enregistrement), .nav (graphe des bots) et .feat (forme).
##     godot --headless --path . res://tools/map_pool_build.tscn -- --mode=candidates --route=a1 --seeds=300000-300024 --dir=/tmp/x
##  3. rephase : regénère les MÊMES cartes (graines du manifeste actuel) avec le planificateur de phénomène courant :
##     la grille ne change pas (vérifié), seuls les tracés du phénomène changent ; manifeste réécrit en --version=N.
##     godot --headless --path . res://tools/map_pool_build.tscn -- --mode=rephase --version=2 [--only=a1]
##  2. sélection : retient --count cartes DISTINCTES par route en maximisant la variété (farthest-point sur
##     l'occupation de la grille, le tracé du chemin principal, les repères et des métriques de forme) et écrit
##     data/map_pool/ (manifest.res + <plan>_<index>.res) et tests/map_pool_nav/ (hors export).
##     godot --headless --path . res://tools/map_pool_build.tscn -- --mode=select --dir=/tmp/x --count=48 [--version=1] [--exclude=a1:300001,...]
## Les cartes écartées par la vérification (tests/j8_pool_check) se retirent avec --exclude puis on resélectionne.

const OCC: Vector2i = Vector2i(16, 16)
const PATH_PTS: int = 16


func _ready() -> void:
	var args: Dictionary = {}
	for a: String in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	var mode: String = args.get("mode", "")
	var dir: String = args.get("dir", "")
	DirAccess.make_dir_recursive_absolute(dir)
	if mode == "candidates":
		_candidates(StringName(args["route"]), String(args["seeds"]), dir)
	elif mode == "rephase":
		_rephase(int(args.get("version", 2)), String(args.get("only", "")))
	elif mode == "select":
		_select(dir, int(args.get("count", 48)), int(args.get("version", 1)), String(args.get("exclude", "")), String(args.get("keep", "")))
	get_tree().quit(0)


func _candidates(id: StringName, seeds: String, dir: String) -> void:
	var p := seeds.split("-")
	var base: Dictionary = SectorDefs.SECTORS[id]
	var plan: Dictionary = SectorPlans.PLANS[base["generated"]]
	var gen := SectorGenerator.new(plan)
	for s: int in range(int(p[0]), int(p[1]) + 1):
		var stem: String = "%s/%s_%d" % [dir, id, s]
		if FileAccess.file_exists(stem + ".feat"):
			continue
		var t0: int = Time.get_ticks_msec()
		var res := gen.generate(s)
		if not res.get("ok", false):
			print("INVALIDE %s %d" % [id, s])
			continue
		var def := SectorBuilder.finish(id, base, res, plan)
		var v: SectorValidator = res["validator"]
		var feat: Dictionary = {"vec": features(def, v), "c": String(res["checksum"]), "attempts": int(res["attempts"]),
			"path": v.main_path.size(), "loops": v.loops.size(), "ms": Time.get_ticks_msec() - t0}
		_write(stem + ".card", MapPool.encode(def))
		_write(stem + ".nav", MapPool.nav_bytes(v.sim, v.main_plan))
		_write(stem + ".feat", var_to_bytes(feat))
		print("CAND %s %d essais=%d %d ms carte=%d o nav=%d o" % [id, s, feat["attempts"], feat["ms"], FileAccess.get_file_as_bytes(stem + ".card").size(), FileAccess.get_file_as_bytes(stem + ".nav").size()])


func _rephase(version: int, only: String) -> void:
	var old := MapPool.manifest()
	var mf := MapPoolManifest.new()
	mf.pool_version = version
	mf.schema_version = MapPool.SCHEMA
	mf.generator_version = SectorGenerator.VERSION
	for plan_id: StringName in [&"a1", &"b1"]:
		if only != "" and only != String(plan_id):
			mf.routes[String(plan_id)] = old.routes[String(plan_id)]
			continue
		var base: Dictionary = SectorDefs.SECTORS[plan_id]
		var plan: Dictionary = SectorPlans.PLANS[base["generated"]]
		var gen := SectorGenerator.new(plan)
		var entries: Array = []
		for e: Dictionary in (old.routes[String(plan_id)] as Array):
			var i: int = int(e["index"])
			var res := gen.generate(int(e["seed"]))
			if not res.get("ok", false):
				push_error("REPHASE %s %d : generation invalide" % [plan_id, i])
				get_tree().quit(1)
				return
			var def := SectorBuilder.finish(plan_id, base, res, plan)
			var old_rec := MapPool.decode_record((load(MapPool.card_path(plan_id, i)) as MapPoolCard).data)
			var rec := MapPool.record_from_def(def)
			if rec["cells"] != old_rec["cells"] or int(rec["s"]) != int(old_rec["s"]) or int(rec["a"]) != int(old_rec["a"]):
				push_error("REPHASE %s %d : la grille a change" % [plan_id, i])
				get_tree().quit(1)
				return
			var blob := MapPool.encode(def)
			var card := MapPoolCard.new()
			card.data = blob
			ResourceSaver.save(card, MapPool.card_path(plan_id, i), ResourceSaver.FLAG_COMPRESS)
			var lays: Dictionary = def.get("phenomena", {})
			var on_path: bool = false
			if lays.has("intro"):
				var v: SectorValidator = res["validator"]
				var zone: Rect2 = lays["intro"]["zone"]
				for k: Vector2i in v.main_path:
					if zone.has_point(v.sim.spots[k]):
						on_path = true
						break
			print("REPHASE %s %02d seed %d : intro %s sur le chemin %s, alt %s" % [plan_id, i, int(e["seed"]), lays.has("intro"), on_path, lays.has("alt")])
			entries.append({"index": i, "seed": int(e["seed"]), "gseed": int(rec["s"]), "attempt": int(rec["a"]), "fp": MapPool.fingerprint(MapPool.decode_record(blob))})
		mf.routes[String(plan_id)] = entries
	ResourceSaver.save(mf, MapPool.MANIFEST_PATH, ResourceSaver.FLAG_COMPRESS)
	MapPool.reset_cache()
	print("MANIFESTE rephase écrit : version %d" % version)


func _write(path: String, data: PackedByteArray) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(data)
	f.close()


## Vecteur de forme (PackedFloat32Array) : occupation 3 canaux (roche / planches+ronces / vide ouvert) en
## OCC cases, tracé du chemin principal échantillonné, repères, métriques scalaires. Les poids égalisent les groupes.
static func features(def: Dictionary, v: SectorValidator) -> PackedFloat32Array:
	var g: TerrainGrid = def["terrain"]
	var out := PackedFloat32Array()
	for by: int in OCC.y:
		for bx: int in OCC.x:
			var x0: int = bx * g.width / OCC.x
			var x1: int = (bx + 1) * g.width / OCC.x
			var y0: int = by * g.height / OCC.y
			var y1: int = (by + 1) * g.height / OCC.y
			var solid: float = 0.0
			var thin: float = 0.0
			var n: float = maxf(1.0, float((x1 - x0) * (y1 - y0)))
			for y: int in range(y0, y1):
				for x: int in range(x0, x1):
					var c: int = g.get_cell(x, y)
					if c == TerrainGrid.SOLID:
						solid += 1.0
					elif c != TerrainGrid.AIR:
						thin += 1.0
			out.append(solid / n * 0.5)
			out.append(thin / n * 1.0)
	var mp: Array[Vector2i] = v.main_path
	for i: int in PATH_PTS:
		var k: Vector2i = mp[mini(mp.size() - 1, i * mp.size() / PATH_PTS)]
		out.append(float(k.x) / g.width * 4.0)
		out.append(float(k.y) / g.height * 4.0)
	var sp: Dictionary = def["spawns"]
	for kind: String in ["grunts", "lanceurs", "trouvailles", "sources"]:
		var pts: Array = (sp.get(kind, []) as Array).duplicate()
		pts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		for i: int in 3:
			if i < pts.size():
				out.append((pts[i].x - g.origin.x) / (g.width * 8.0) * 2.0)
				out.append((pts[i].y - g.origin.y) / (g.height * 8.0) * 2.0)
			else:
				out.append(-1.0)
				out.append(-1.0)
	out.append(float(mp.size()) / g.width * 2.0)
	out.append(float(v.loops.size()) * 0.5)
	out.append(float(v.reachable_set.size()) / float(g.width * g.height) * 20.0)
	out.append(float(g.merged_rects(TerrainGrid.SOLID).size()) / 150.0)
	return out


static func dist(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var s: float = 0.0
	for i: int in a.size():
		var d: float = a[i] - b[i]
		s += d * d
	return sqrt(s)


func _select(dir: String, count: int, version: int, exclude: String, keep: String) -> void:
	var excluded: Dictionary = {}
	for e: String in exclude.split(",", false):
		excluded[e] = true
	var mf := MapPoolManifest.new()
	mf.pool_version = version
	mf.schema_version = MapPool.SCHEMA
	mf.generator_version = SectorGenerator.VERSION
	for plan_id: StringName in [&"a1", &"b1"]:
		var cands: Array = []
		var seen_c: Dictionary = {}
		for fn: String in DirAccess.get_files_at(dir):
			if not fn.begins_with("%s_" % plan_id) or not fn.ends_with(".feat"):
				continue
			var s: int = int(fn.get_basename().get_slice("_", 1))
			if excluded.has("%s:%d" % [plan_id, s]):
				continue
			var f: Dictionary = bytes_to_var(FileAccess.get_file_as_bytes("%s/%s" % [dir, fn]))
			if seen_c.has(f["c"]):
				continue
			seen_c[f["c"]] = true
			cands.append({"seed": s, "vec": f["vec"], "c": f["c"]})
		cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["seed"] < b["seed"])
		print("%s : %d candidats distincts" % [plan_id, cands.size()])
		# Départ : le candidat le plus central (médoïde), puis farthest-point (max du min des distances).
		var chosen: Array = []
		var mind: Array[float] = []
		var best_i: int = 0
		var best_sum: float = INF
		for i: int in cands.size():
			var sum: float = 0.0
			for j: int in cands.size():
				sum += dist(cands[i]["vec"], cands[j]["vec"])
			if sum < best_sum:
				best_sum = sum
				best_i = i
		chosen.append(cands[best_i])
		for j: int in cands.size():
			mind.append(dist(cands[best_i]["vec"], cands[j]["vec"]))
		while chosen.size() < mini(count, cands.size()):
			var bi: int = -1
			var bd: float = -1.0
			for j: int in cands.size():
				if mind[j] > bd:
					bd = mind[j]
					bi = j
			chosen.append(cands[bi])
			for j: int in cands.size():
				mind[j] = minf(mind[j], dist(cands[bi]["vec"], cands[j]["vec"]))
		# Métriques de variété de la sélection.
		var pair: Array[float] = []
		var nearest: Array[float] = []
		for i: int in chosen.size():
			var nn: float = INF
			for j: int in chosen.size():
				if i != j:
					var d: float = dist(chosen[i]["vec"], chosen[j]["vec"])
					nn = minf(nn, d)
					if j > i:
						pair.append(d)
			nearest.append(nn)
		pair.sort()
		nearest.sort()
		print("%s : %d retenues ; distance entre cartes : plus proche voisin min %.2f / médiane %.2f ; toutes paires médiane %.2f" % [plan_id, chosen.size(), nearest[0], nearest[nearest.size() / 2], pair[pair.size() / 2]])
		var entries: Array = []
		for i: int in chosen.size():
			var s: int = chosen[i]["seed"]
			var stem := "%s/%s_%d" % [dir, plan_id, s]
			var blob := FileAccess.get_file_as_bytes(stem + ".card")
			var rec := MapPool.decode_record(blob)
			var fp := MapPool.fingerprint(rec)
			var card := MapPoolCard.new()
			card.data = blob
			ResourceSaver.save(card, MapPool.card_path(plan_id, i), ResourceSaver.FLAG_COMPRESS)
			DirAccess.make_dir_recursive_absolute(MapPool.NAV_DIR)
			_write(MapPool.nav_path(plan_id, i), FileAccess.get_file_as_bytes(stem + ".nav"))
			entries.append({"index": i, "seed": s, "gseed": int(rec["s"]), "attempt": int(rec["a"]), "fp": fp})
		mf.routes[String(plan_id)] = entries
	ResourceSaver.save(mf, MapPool.MANIFEST_PATH, ResourceSaver.FLAG_COMPRESS)
	print("MANIFESTE écrit : version %d, schéma %d" % [mf.pool_version, mf.schema_version])
