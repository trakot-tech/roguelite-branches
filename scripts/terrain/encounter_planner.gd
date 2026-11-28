class_name EncounterPlanner
extends RefCounted
## PROPOSITION de rencontres pour un secteur généré (J8-a) : calculée à part, APRÈS la validation, et
## utilisée par aucun code de jeu (captures et mesures seulement). Les effectifs réels restent ceux du
## plan (J7) tant que le joueur n'a pas tranché. Aucune statistique de combat n'est touchée : seuls des
## ennemis existants (fantassin, lanceur) sont placés.
## Principe : le parcours est découpé en étapes ; chaque étape reçoit UN groupe sur le meilleur terrain
## qu'elle traverse, et les compositions alternent (tension, répit, point fort). Les voies secondaires
## sont gardées légèrement : elles mènent à la trouvaille ou évitent un groupe du chemin principal.

## Pas et rythme par route : A serrée et au contact, B plus longue, tenue par des tireurs.
const STEP_PX: Dictionary = {&"escarpement": 620.0, &"basses_terres": 1050.0}
const RHYTHM: Dictionary = {&"escarpement": [0, 2, 1, 0, 2], &"basses_terres": [2, 1, 2, 0, 2]}  # 0 duo, 1 couverture, 2 patrouille (point fort : à part)
const MAX_TOTAL: Dictionary = {&"escarpement": 8, &"basses_terres": 7}
const SIDE_MAX: Dictionary = {&"escarpement": 2, &"basses_terres": 0}
const CLEAR_START: float = 300.0
const CLEAR_END: float = 220.0


## Renvoie [{kind: &"grunt"|&"lanceur", pos, group, label}].
static func propose(res: Dictionary) -> Array:
	var v: SectorValidator = res["validator"]
	var sp: Dictionary = res["spawns"]
	var out: Array = []
	var path := v.main_path
	if path.is_empty():
		return out
	var dist := progress(v)
	var total: float = dist[path.size() - 1]
	var steps: int = maxi(3, roundi((total - CLEAR_START - CLEAR_END) / float(STEP_PX[v.grid.style])))
	var rhythm: Array = RHYTHM[v.grid.style]
	var spots := _grounds(v)
	var used: Array[Vector2] = []
	var group: int = 0
	# Point fort : le meilleur terrain du dernier tiers, réservé d'avance (au plus un par secteur).
	var strong: Dictionary = {}
	for g0: Dictionary in spots:
		if g0["main"] and g0["at"] > total * 0.6 and g0["at"] < total - CLEAR_END - 160.0 and g0["len"] >= PAIR_MIN \
				and (strong.is_empty() or _score(g0) > _score(strong)):
			strong = g0
	for i: int in steps:
		var lo: float = CLEAR_START + (total - CLEAR_START - CLEAR_END) * i / steps
		var hi: float = CLEAR_START + (total - CLEAR_START - CLEAR_END) * (i + 1) / steps
		var best: Dictionary = {}
		var score: float = 0.0
		for g1: Dictionary in spots:
			if not g1["main"] or g1["at"] < lo or g1["at"] >= hi or _near(g1["pos"], used, 260.0):
				continue
			if (g1["pos"] as Vector2).distance_to(sp["entry"]) < 260.0 or (g1["pos"] as Vector2).distance_to(sp["exit"]) < 200.0:
				continue
			if not strong.is_empty() and g1 != strong and (g1["pos"] as Vector2).distance_to(strong["pos"]) < 420.0:
				continue
			var resting: bool = false
			for src: Vector2 in sp.get("sources", []):
				resting = resting or src.distance_to(g1["pos"]) < 160.0
			if resting:
				continue  # la source reste un lieu de répit
			var sc: float = 1000.0 if g1 == strong else _score(g1)
			if sc > score:
				score = sc
				best = g1
		if best.is_empty():
			continue  # étape trop exiguë : elle sert de répit
		group += 1
		used.append(best["pos"])
		var kind: int = int(rhythm[(group - 1) % rhythm.size()])
		if best == strong:
			kind = 3
		var wide: bool = best["len"] >= PAIR_MIN  # deux fantassins seulement s'ils peuvent s'écarter
		match kind:
			0:
				_place(v, best, 2 if wide else 1, group, "duo" if wide else "isolé", out)
			1:
				var post: bool = _shooter(v, best, sp, group, "couverture", out)
				_place(v, best, 1 if post or not wide else 2, group, "couverture" if post else "duo" if wide else "isolé", out)
			2:
				_place(v, best, 1, group, "patrouille", out)
			3:
				_place(v, best, 2 if wide else 1, group, "point fort", out)
				_shooter(v, best, sp, group, "point fort", out)
	# Route B : toujours au moins un tireur (identité de la route).
	if v.grid.style == &"basses_terres" and not out.any(func(e: Dictionary) -> bool: return e["kind"] == &"lanceur"):
		for g2: Dictionary in spots:
			if g2["main"] and g2["at"] > CLEAR_START and g2["at"] < total - CLEAR_END and not _near(g2["pos"], used, 260.0) and _shooter(v, g2, sp, group + 1, "couverture", out):
				group += 1
				used.append(g2["pos"])
				_place(v, g2, 1, group, "couverture", out)
				break
	# Voies secondaires : un garde près de la trouvaille ou sur une boucle (jamais un recoin sans intérêt).
	var on_loop: Dictionary = {}
	for lp: Dictionary in v.loops:
		for k: Vector2i in lp["alt"]:
			on_loop[v.sim.runs[k]] = true
	var side: Array = spots.filter(func(s: Dictionary) -> bool:
		var keeps: bool = on_loop.has(s["run"])
		for t: Vector2 in sp.get("trouvailles", []):
			keeps = keeps or t.distance_to(s["pos"]) < 320.0
		return not s["main"] and keeps)
	side.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _treasure(a, sp) < _treasure(b, sp))
	var n_side: int = 0
	for s2: Dictionary in side:
		if n_side < int(SIDE_MAX[v.grid.style]) and not _near(s2["pos"], used, 300.0):
			n_side += 1
			group += 1
			used.append(s2["pos"])
			_place(v, s2, 1, group, "voie secondaire", out)
	# Plafond par route (B : 6 à 7, décision du joueur) : on retire d abord les fantassins isolés les plus
	# proches d un autre groupe (là où la densité est déjà là), jamais un tireur ni le point fort.
	while out.size() > int(MAX_TOTAL[v.grid.style]):
		var drop: int = -1
		var crowd: float = INF
		for i3: int in out.size():
			if out[i3]["kind"] != &"grunt" or out[i3]["label"] == "point fort":
				continue
			for j3: int in out.size():
				if j3 != i3 and out[j3]["group"] != out[i3]["group"] and (out[j3]["pos"] as Vector2).distance_to(out[i3]["pos"]) < crowd:
					crowd = (out[j3]["pos"] as Vector2).distance_to(out[i3]["pos"])
					drop = i3
		if drop < 0:
			break
		out.remove_at(drop)
	return out


## Longueur de sol (cellules) à partir de laquelle deux fantassins s'écartent vraiment.
const PAIR_MIN: int = 24


static func _score(g: Dictionary) -> float:
	return minf(g["len"], 34) + 1.5 * minf(g["head"], 14)


static func _treasure(g: Dictionary, sp: Dictionary) -> float:
	var d: float = INF
	for t: Vector2 in sp.get("trouvailles", []):
		d = minf(d, t.distance_to(g["pos"]))
	return d


## Distance parcourue (px) à chaque appui du chemin principal.
static func progress(v: SectorValidator) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var sum: float = 0.0
	for i: int in v.main_path.size():
		if i > 0:
			sum += (v.sim.spots[v.main_path[i]] as Vector2).distance_to(v.sim.spots[v.main_path[i - 1]])
		out.append(sum)
	return out


## Sols de combat : bandes d'au moins 14 cellules sous 8 rangées libres, accessibles par mouvements
## tolérants, sans ronces ; une longue bande est découpée en morceaux de 40 cellules au plus.
static func _grounds(v: SectorValidator) -> Array:
	var out: Array = []
	var ok := v.sim.human_runs(v.entry_key)
	var back := v.sim.human_runs(v.exit_key, true)
	var dist := progress(v)
	var first: Dictionary = {}
	for i: int in v.main_path.size():
		var r: int = v.sim.runs[v.main_path[i]]
		if not first.has(r):
			first[r] = []
		(first[r] as Array).append(i)
	for rid: int in v.sim.run_spots.size():
		var cells: Array = v.sim.run_spots[rid]
		if not ok.has(rid) or not back.has(rid) or v.sim.hazard_spots.has(cells[0]):
			continue
		var start: int = 0
		for i2: int in cells.size() + 1:
			var fine: bool = i2 < cells.size() and v.grid.headroom(cells[i2].x, cells[i2].y - 1, 20) >= 8
			if fine and i2 - start < 40:
				continue
			if i2 - start >= 10:
				var mid: Vector2i = cells[(start + i2) / 2]
				var head: int = 99
				for j: int in range(start, i2):
					head = mini(head, v.grid.headroom(cells[j].x, cells[j].y - 1, 20))
				var at: float = 0.0
				var way: float = 1.0  # sens du parcours sur ce sol
				var main: bool = first.has(rid)
				if main:
					var bi: int = first[rid][0]
					for k: int in first[rid]:
						if absi(v.main_path[k].x - mid.x) < absi(v.main_path[bi].x - mid.x):
							bi = k
					main = absi(v.main_path[bi].x - mid.x) <= 12
					at = dist[bi]
					way = signf(v.main_path[mini(bi + 12, v.main_path.size() - 1)].x - v.main_path[maxi(0, bi - 12)].x)
				out.append({"run": rid, "from": cells[start], "to": cells[i2 - 1], "len": i2 - start, "head": head, "pos": v.sim.spots[mid], "main": main, "at": at, "way": way})
			start = i2 if fine else i2 + 1
	return out


static func _near(p: Vector2, list: Array[Vector2], d: float) -> bool:
	for q: Vector2 in list:
		if p.distance_to(q) < d:
			return true
	return false


static func _place(v: SectorValidator, g: Dictionary, n: int, group: int, label: String, out: Array) -> void:
	var a: Vector2i = g["from"]
	var b: Vector2i = g["to"]
	for i: int in n:
		var k := Vector2i(roundi(lerpf(a.x + 3, b.x - 3, 0.5 if n == 1 else lerpf(0.2, 0.8, float(i) / (n - 1)))), a.y)
		if v.sim.spots.has(k):
			out.append({"kind": &"grunt", "pos": v.sim.spots[k], "group": group, "label": label})


## Poste de tir : un appui accessible, 2 à 7 rangées plus haut, à 90-200 px, ligne de vue dégagée (à portée de
## riposte des deux héros : mesuré, un tireur à 300 px et 70 px plus haut bloque le Mage).
static func _shooter(v: SectorValidator, g: Dictionary, sp: Dictionary, group: int, label: String, out: Array) -> bool:
	var ok := v.sim.human_runs(v.entry_key)
	var back := v.sim.human_runs(v.exit_key, true)
	var c: Vector2 = g["pos"]
	var best := Vector2.INF
	var score: float = -1.0
	for k: Vector2i in v.sim.spots:
		var p: Vector2 = v.sim.spots[k]
		var dy: float = c.y - p.y
		var dx: float = absf(p.x - c.x)
		if dy < -1.0 or dy > 56.0 or dx < 90.0 or dx > 200.0 or not ok.has(v.sim.runs[k]) or not back.has(v.sim.runs[k]):
			continue
		if (v.sim.run_spots[v.sim.runs[k]] as Array).size() < 4 or v.grid.headroom(k.x, k.y - 1, 8) < 5 or p.distance_to(sp["entry"]) < 260.0:
			continue
		var clear: bool = true
		for i: int in 20:
			var cell := v.grid.to_cell((p + Vector2(0, -18)).lerp(c + Vector2(0, -14), i / 19.0))
			clear = clear and not v.grid.is_solid(cell.x, cell.y)
		# De préférence en hauteur, et AU-DELÀ du groupe : on rencontre les fantassins avant le tireur.
		var ahead: bool = (p.x - c.x) * g["way"] > 0.0
		var s: float = 100.0 - absf(dx - 150.0) * 0.3 + minf(dy, 60.0) * 0.4 + (60.0 if ahead else 0.0)
		if clear and s > score:
			score = s
			best = p
	if best != Vector2.INF:
		out.append({"kind": &"lanceur", "pos": best, "group": group, "label": label})
	return best != Vector2.INF
