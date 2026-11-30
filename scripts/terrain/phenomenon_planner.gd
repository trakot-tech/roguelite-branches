class_name PhenomenonPlanner
extends RefCounted
## Tracés du phénomène « affleurement » pour un secteur GÉNÉRÉ (J8), au format de PhenomenaDefs
## (zone, ghosts, fading, trace), calculés et VÉRIFIÉS par le simulateur de déplacement :
## - sous un plafond haut, deux structures de l'empreinte (planches spectrales, traversables par
##   dessous) forment un escalier vers une TRACE (récompense) ; la trace n'est accessible que
##   pendant l'affleurement (jamais sans l'empreinte), et l'est avec ;
## - des planches du présent de la zone s'effacent : jamais sur le chemin principal, jamais sous
##   un emplacement, et un héros qui s'y tenait retombe sur un appui sans danger ;
## - un héros sur l'empreinte quand elle s'efface retombe sur un appui sans danger.
## L'hôte calcule ; le tracé voyage dans l'état réseau de l'empreinte (l'invité ne recalcule rien).

const HEADROOM_MIN: int = 12


static func plan(id: StringName, grid: TerrainGrid, spawns: Dictionary, v: SectorValidator, seed_value: int) -> Dictionary:
	var st := plan_begin(id, grid, spawns, v, seed_value)
	while not plan_step(st):
		pass
	return st["out"]


## Même calcul par tranches (génération anticipée) : plan_begin(), puis plan_step(état) jusqu'à true
## (un candidat par appel) ; état["out"] est le résultat de plan().
static func plan_begin(id: StringName, grid: TerrainGrid, spawns: Dictionary, v: SectorValidator, seed_value: int) -> Dictionary:
	var out: Dictionary = {}
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value * 7 + 3
	var cands: Array[Vector2i] = []
	var avoid: Array[Vector2] = [spawns["entry"], spawns["exit"]]
	for kind: String in ["grunts", "lanceurs", "trouvailles", "sources"]:
		for p: Vector2 in spawns.get(kind, []):
			avoid.append(p)
	var path_set: Dictionary = {}
	for k: Vector2i in v.main_path:
		path_set[k] = true
	for k: Vector2i in v.reachable_set:
		if v.sim.hazard_spots.has(k) or k.x < 6 or k.x > grid.width - 8:
			continue
		if grid.headroom(k.x, k.y - 1) < HEADROOM_MIN or grid.headroom(k.x + 3, k.y - 1) < HEADROOM_MIN:
			continue
		var ok: bool = true
		for dx: int in range(-1, 5):
			if not v.sim.spots.has(Vector2i(k.x + dx, k.y)):
				ok = false
		var feet: Vector2 = v.sim.spots[k]
		for a: Vector2 in avoid:
			if a.distance_to(feet) < 72.0:
				ok = false
		if ok:
			cands.append(k)
	# Ordre stable puis mélange par la graine.
	cands.sort()
	for i: int in range(cands.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var t: Vector2i = cands[i]
		cands[i] = cands[j]
		cands[j] = t
	return {"id": id, "grid": grid, "spawns": spawns, "v": v, "path_set": path_set, "cands": cands, "i": 0,
		"used": [] as Array[Vector2i], "out": out, "strict": true, "cols": _path_columns(path_set)}


static func plan_step(st: Dictionary) -> bool:
	var cands: Array[Vector2i] = st["cands"]
	var out: Dictionary = st["out"]
	var used: Array[Vector2i] = st["used"]
	while true:
		if int(st["i"]) >= cands.size():
			if out.is_empty() and bool(st["strict"]):
				# Aucune introduction possible sur le chemin principal : on accepte une zone hors chemin (jamais observé).
				st["strict"] = false
				st["i"] = 0
				continue
			return true
		if out.size() >= 2:
			return true
		var k2: Vector2i = cands[int(st["i"])]
		st["i"] = int(st["i"]) + 1
		# L'introduction (premier tracé) doit être sur le chemin principal : la zone qui la déclenche est franchie par
		# l'équipe, sans quoi la première manifestation, promise « inratable », n'a pas lieu (J8-b u3).
		if out.is_empty() and bool(st["strict"]) and not _zone_on_path(k2, st["cols"]):
			continue
		var far: bool = true
		for u: Vector2i in used:
			if absi(u.x - k2.x) < 24:
				far = false
		if not far:
			continue
		var lay := _try_layout(st["id"], st["grid"], st["v"], k2, st["path_set"], st["spawns"])
		if not lay.is_empty():
			out["intro" if out.is_empty() else "alt"] = lay
			used.append(k2)
		return int(st["i"]) >= cands.size() and not (out.is_empty() and bool(st["strict"])) or out.size() >= 2
	return true


## Cellules du chemin principal par colonne : {x: [y, ...]}.
static func _path_columns(path_set: Dictionary) -> Dictionary:
	var cols: Dictionary = {}
	for k: Variant in path_set:
		var c: Vector2i = k
		if not cols.has(c.x):
			cols[c.x] = [] as Array[int]
		(cols[c.x] as Array[int]).append(c.y)
	return cols


## Le chemin principal traverse la zone de déclenchement de la disposition ancrée en `f` (cellules de la zone).
static func _zone_on_path(f: Vector2i, cols: Dictionary) -> bool:
	for x: int in range(f.x - 14, f.x + 18):
		if cols.has(x):
			for y: int in (cols[x] as Array[int]):
				if y >= f.y - 16 and y <= f.y + 1:
					return true
	return false


static func _try_layout(id: StringName, grid: TerrainGrid, v: SectorValidator, f: Vector2i, path_set: Dictionary, spawns: Dictionary) -> Dictionary:
	var c := TerrainGrid.CELL
	# Escalier : G1 à 5 rangées au-dessus du sol, décalée à droite ; G2 à 10 rangées, revenue à gauche.
	var g1 := Rect2i(f.x + 2, f.y - 5, 4, 1)
	var g2 := Rect2i(f.x - 2, f.y - 10, 4, 1)
	for g: Rect2i in [g1, g2]:
		for x: int in range(g.position.x, g.end.x):
			for y: int in range(g.position.y - 4, g.position.y + 1):
				if grid.get_cell(x, y) != TerrainGrid.AIR:
					return {}
	var trace := grid.origin + Vector2((g2.position.x + 2) * c, g2.position.y * c)
	# Avec l'empreinte : la trace est atteignable depuis l'appui de départ (simulation locale).
	var on := grid.duplicate_grid()
	for g3: Rect2i in [g1, g2]:
		for x2: int in range(g3.position.x, g3.end.x):
			on.set_cell(x2, g3.position.y, TerrainGrid.ONE_WAY)
	var region := Rect2i(f.x - 10, f.y - 16, 24, 18)
	var sim_on := ReachSim.new(on)
	sim_on.run_speed = 130.0
	sim_on.build(region)
	var tk := sim_on.nearest_spot(trace)
	if tk.x < 0 or not sim_on.spots.has(f) or sim_on.path(f, tk, true).is_empty():
		return {}
	# Sans l'empreinte : aucune surface sous la trace dans le présent (la trace serait accessible).
	if v.sim.nearest_spot(trace).x >= 0:
		return {}
	# Retour au présent : depuis l'empreinte, on retombe sur un appui sans danger.
	for g4: Rect2i in [g1, g2]:
		for x3: int in [g4.position.x, g4.end.x - 1]:
			var land := _landing_below(grid, x3, g4.position.y)
			if land.x < 0 or v.sim.hazard_spots.has(land) or not v.sim.spots.has(land):
				return {}
	var ghosts: Array = []
	for g5: Rect2i in [g1, g2]:
		ghosts.append(Rect2(grid.origin + Vector2(g5.position.x * c, g5.position.y * c), Vector2(g5.size.x * c, c)))
	var zone := Rect2(grid.origin + Vector2((f.x - 14) * c, (f.y - 16) * c), Vector2(32 * c, 18 * c))
	# Présent qui s'efface : planches de la zone hors chemin principal et sans emplacement.
	var fading: Array = []
	for r: Rect2 in grid.one_way_rects():
		if fading.size() >= 2 or not zone.intersects(r):
			continue
		var cell := grid.to_cell(r.position + Vector2(0.5, 0.5))
		var bad: bool = false
		for x4: int in range(cell.x, cell.x + int(r.size.x / c)):
			if path_set.has(Vector2i(x4, cell.y)):
				bad = true
			var land2 := _landing_below(grid, x4, cell.y + 1)
			if land2.x < 0 or v.sim.hazard_spots.has(land2):
				bad = true
		for kind: String in ["grunts", "lanceurs", "trouvailles", "sources"]:
			for p: Vector2 in spawns.get(kind, []):
				if absf(p.y - r.position.y) < 2.0 and p.x >= r.position.x - 2.0 and p.x <= r.end.x + 2.0:
					bad = true
		if not bad:
			fading.append(r)
	return {"sector": id, "zone": zone, "ghosts": ghosts, "fading": fading, "trace": trace}


## Appui (clé du simulateur) sur lequel on retombe en chutant depuis la cellule (x, y).
static func _landing_below(grid: TerrainGrid, x: int, y: int) -> Vector2i:
	for yy: int in range(y + 1, grid.height):
		if grid.is_floor(x, yy):
			return Vector2i(x, yy)
	return Vector2i(-1, -1)
