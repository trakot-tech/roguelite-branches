extends RefCounted
## J8-b 7b : « montagne creusée », aucune plateforme flottante (décision [V] du joueur). Normalise une
## grille sculptée : blocs détachés supprimés, dalles et corniches minces épaissies vers le bas, rebords
## libres trop longs raccourcis. Les règles sont celles de SectorValidator.audit_masses (qui reste l'arbitre).
## Déterministe, sans hasard : même grille -> même résultat.

const PASSES: int = 8
## Tests : 1 = blocs, 2 = épaississement, 4 = raccourcissement.
static var mask: int = 7


static func apply(g: TerrainGrid) -> int:
	var changed: int = 0
	for _p: int in PASSES:
		var rep: Dictionary = SectorValidator.audit_masses(g)
		var bad: int = 0
		for k: String in rep:
			if k != "massifs entre galeries":
				bad += int(rep[k])
		if bad == 0:
			break
		var runs: Array[Dictionary] = SectorValidator.last_runs.duplicate()
		var edits: int = 0
		for r: Dictionary in runs:
			if r["bad"] == "bloc detache" and mask & 1:
				edits += _fix(g, r)
		for r2: Dictionary in runs:
			if r2["bad"] != "bloc detache" and ((mask & 4) if r2["bad"] == "rebord libre trop long" else (mask & 2)):
				# Les dessus d'un bloc qu'on vient de supprimer ne sont plus à corriger.
				var c0: Vector2i = (r2["run"] as Array)[0]
				if g.get_cell(c0.x, c0.y) == TerrainGrid.SOLID:
					edits += _fix(g, r2)
		changed += edits
		if edits == 0:
			break
	return changed


static func _fix(g: TerrainGrid, r: Dictionary) -> int:
	var n: int = 0
	var kind: String = r["bad"]
	if kind == "bloc detache":
		for c: Vector2i in r["cells"]:
			g.set_cell(c.x, c.y, TerrainGrid.AIR)
			n += 1
		return n
	var run: Array = r["run"]
	var depth: Array = r["depth"]
	if kind == "rebord libre trop long":
		var from_right: bool = bool(r["right"]) and not bool(r["left"])
		var cut: int = run.size() - SectorValidator.free_allowance(int(depth[0]) if bool(r["left"]) else int(depth[depth.size() - 1]))
		if not (bool(r["left"]) or bool(r["right"])):
			cut = run.size()  # collé à rien : disparaît
			from_right = false
		for i: int in maxi(cut, 0):
			var idx: int = i if not from_right else run.size() - 1 - i
			# libre à droite si attaché à gauche : on rogne par la droite
			if bool(r["left"]) and not bool(r["right"]):
				idx = run.size() - 1 - i
			elif bool(r["right"]) and not bool(r["left"]):
				idx = i
			var c: Vector2i = run[idx]
			for d: int in int(depth[idx]):
				g.set_cell(c.x, c.y + d, TerrainGrid.AIR)
				n += 1
		return n
	var want: int = SectorValidator.BRIDGE_MIN if (bool(r["left"]) and bool(r["right"])) else SectorValidator.LEDGE_MIN
	for i2: int in run.size():
		var c2: Vector2i = run[i2]
		var need: int = want - int(depth[i2])
		if need <= 0:
			continue
		# On épaissit vers le haut si la hauteur libre le permet (le dessous, souvent une galerie, reste intact).
		var free: int = 0
		while free < 9 and g.get_cell(c2.x, c2.y - 1 - free) != TerrainGrid.SOLID:
			free += 1
		if free - need >= 7:
			for k: int in need:
				g.set_cell(c2.x, c2.y - 1 - k, TerrainGrid.SOLID)
				n += 1
		else:
			for d2: int in range(int(depth[i2]), want):
				if g.in_bounds(c2.x, c2.y + d2) and g.get_cell(c2.x, c2.y + d2) != TerrainGrid.SOLID:
					g.set_cell(c2.x, c2.y + d2, TerrainGrid.SOLID)
					n += 1
	return n


## Les repères (départ, sortie, ennemis, trouvailles, sources) ont été posés avant l'épaississement :
## chacun est ramené au sol praticable le plus proche (même colonne d'abord).
static func resnap_spawns(g: TerrainGrid, spawns: Dictionary) -> void:
	for k: String in spawns:
		var v: Variant = spawns[k]
		if v is Vector2:
			spawns[k] = resnap(g, v)
		elif v is Array:
			var out: Array[Vector2] = []
			for p: Variant in v:
				out.append(resnap(g, p))
			spawns[k] = out


static func resnap(g: TerrainGrid, p: Vector2) -> Vector2:
	var cx: int = floori((p.x - g.origin.x) / TerrainGrid.CELL)
	var row: int = roundi((p.y - g.origin.y) / TerrainGrid.CELL)
	if _standable(g, cx, row):
		return p
	for dx: int in [0, -1, 1, -2, 2, -3, 3, -4, 4]:
		for dy: int in [0, -1, 1, -2, 2, -3, 3, -4, 4, -5, 5, -6, 6, -7, 7, -8, 8]:
			if _standable(g, cx + dx, row + dy):
				return g.origin + Vector2((cx + dx) * TerrainGrid.CELL + 4, (row + dy) * TerrainGrid.CELL)
	return p


## Sol plein sous les pieds sur trois colonnes, cinq cases libres au-dessus.
static func _standable(g: TerrainGrid, x: int, row: int) -> bool:
	for dx: int in [-1, 0, 1]:
		if not g.is_floor(x + dx, row):
			return false
		for j: int in range(1, 6):
			if g.get_cell(x + dx, row - j) == TerrainGrid.SOLID:
				return false
	return true
