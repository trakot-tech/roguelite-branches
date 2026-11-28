class_name ModuleTester
extends RefCounted
## Banc d'essai des MODULES (J8) : chaque module est posé au centre d'une grille 3 × 3, entouré
## d'ADAPTATEURS standard (couloir au bon niveau à gauche/droite, chambre avec corniches au-dessus,
## chambre avec corniches et sol au-dessous) branchés sur ses prises. Le simulateur de déplacement
## vérifie que chaque prise mène à chaque autre, dans les deux sens. Un module qui échoue n'est pas
## « validé » et ne doit pas entrer dans l'assemblage.

var set_id: StringName
var size: Vector2i
var sock: Dictionary


func _init(p_set: StringName) -> void:
	set_id = p_set
	sock = ModuleLibrary.SOCKETS[set_id]
	size = sock["size"]


## Teste un module avec un type de prise par côté (combinaisons fournies ou première de chaque côté).
## Renvoie {ok, errors, combos}.
func test_module(m: Dictionary, mirror: bool = false) -> Dictionary:
	var errors: Array[String] = []
	# Prises de la variante testée (le miroir échange gauche et droite).
	var socks: Dictionary = {}
	for side0: String in m["sockets"]:
		var s0: String = side0
		if mirror and (side0 == "L" or side0 == "R"):
			s0 = SectorGenerator.OPPOSITE[side0]
		socks[s0] = m["sockets"][side0]
	var sides: Array = socks.keys()
	if sides.is_empty():
		return {"ok": true, "errors": errors, "combos": 0}
	# Tous les sous-ensembles de côtés ouverts (un côté inutilisé est refermé par l'assembleur : le
	# chemin intérieur ne doit pas en dépendre), puis toutes les combinaisons de types (plafonnées).
	var combos: Array = []
	var min_sides: int = mini(2, sides.size())
	for mask: int in range(1, 1 << sides.size()):
		var subset: Array = []
		for i: int in sides.size():
			if mask & (1 << i):
				subset.append(sides[i])
		if subset.size() < min_sides:
			continue
		var partial: Array = [{}]
		for side: String in subset:
			var next: Array = []
			for c: Dictionary in partial:
				for t: StringName in socks[side]:
					var c2: Dictionary = c.duplicate()
					c2[side] = t
					next.append(c2)
			partial = next
		combos.append_array(partial)
	if combos.size() > 48:
		combos = combos.slice(0, 48)
	for combo: Dictionary in combos:
		errors.append_array(_test_combo(m, mirror, combo))
	return {"ok": errors.is_empty(), "errors": errors, "combos": combos.size()}


func _test_combo(m: Dictionary, mirror: bool, combo: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var plan: Dictionary = {"id": &"banc", "set": set_id, "cols": 3, "rows": 3, "ground_row": 0}
	var gen := SectorGenerator.new(plan)
	var W: int = size.x
	var H: int = size.y
	var grid := TerrainGrid.new(3 * W, 3 * H, TerrainGrid.SOLID)
	grid.style = set_id
	var center := Vector2i(1, 1)
	var v: Dictionary = gen._variant(m, mirror)
	var link_type: Dictionary = {}
	var need: Dictionary = {}
	var anchors: Dictionary = {}
	for side: String in combo:
		var n: Vector2i = center + SectorGenerator.DIRS[side]
		need[side] = n
		link_type[gen._link_key(center, n)] = combo[side]
	gen._stamp_one(grid, center, v, need, link_type)
	for side: String in combo:
		var n: Vector2i = center + SectorGenerator.DIRS[side]
		var adapter := _adapter(side, combo[side])
		var opp: String = SectorGenerator.OPPOSITE[side]
		gen._stamp_one(grid, n, adapter, {opp: center}, link_type)
		anchors[side] = _anchor(side, combo[side], n)
	var sim := ReachSim.new(grid)
	sim.run_speed = 130.0
	sim.build()
	var keys: Dictionary = {}
	for side: String in anchors:
		var k := sim.nearest_spot(anchors[side])
		if k.x < 0:
			errors.append("%s%s %s : appui d'essai introuvable côté %s" % [m["id"], " (miroir)" if mirror else "", combo, side])
			return errors
		keys[side] = k
	# Marqueurs du module (ennemis, trouvaille, soin, entrée, sortie) : un appui, atteignable.
	var first_reach := sim.reachable(keys[keys.keys()[0]])
	var rows_txt: Array = v["rows"]
	for y: int in H:
		for x: int in W:
			var ch: String = (rows_txt[y] as String)[x]
			if "glthEX".contains(ch):
				var feet := gen._feet_below(grid, W + x, H + y)
				var k := sim.nearest_spot(feet) if feet.x >= 0.0 else Vector2i(-1, -1)
				if k.x < 0:
					errors.append("%s%s : marqueur '%s' (%d, %d) sans appui" % [m["id"], " (miroir)" if mirror else "", ch, x, y])
				elif not first_reach.has(k):
					errors.append("%s%s : marqueur '%s' (%d, %d) inaccessible" % [m["id"], " (miroir)" if mirror else "", ch, x, y])
					if verbose and dump.is_empty():
						dump = _dump(grid, sim, first_reach, keys, keys.keys()[0])
	for a: String in keys:
		var reach := sim.reachable(keys[a])
		for b: String in keys:
			if a != b and not reach.has(keys[b]):
				errors.append("%s%s %s : %s -> %s impossible" % [m["id"], " (miroir)" if mirror else "", combo, a, b])
				if verbose and dump.is_empty():
					dump = _dump(grid, sim, reach, keys, a)
	return errors


var verbose: bool = false
var dump: Array[String] = []


## Vue ASCII du banc : # roche, = planche, ^ ronce, A appui de départ, o appui atteint, x non atteint.
func _dump(grid: TerrainGrid, sim: ReachSim, reach: Dictionary, keys: Dictionary, from: String) -> Array[String]:
	var out: Array[String] = ["départ : côté %s" % from]
	var y0: int = size.y - 4 if keys.has("T") else size.y
	var y1: int = 2 * size.y + 4 if keys.has("B") else 2 * size.y
	var x0: int = size.x - 6 if keys.has("L") else size.x
	var x1: int = 2 * size.x + 6 if keys.has("R") else 2 * size.x
	for y: int in range(y0, y1):
		var line: String = "%3d " % (y - size.y)
		for x: int in range(x0, x1):
			var k := Vector2i(x, y + 1)
			var ch: String = "."
			var c: int = grid.get_cell(x, y)
			if c == TerrainGrid.SOLID: ch = "#"
			elif c == TerrainGrid.ONE_WAY: ch = "="
			elif c == TerrainGrid.HAZARD: ch = "^"
			if sim.spots.has(k) and c != TerrainGrid.SOLID:
				ch = "A" if k == keys[from] else ("o" if reach.has(k) else "x")
			line += ch
		out.append(line)
	return out


## Adaptateur standard pour un côté donné du module testé.
func _adapter(side: String, t: StringName) -> Dictionary:
	var W: int = size.x
	var H: int = size.y
	var rows: Array = []
	for y: int in H:
		rows.append("#".repeat(W))
	var opp: String = SectorGenerator.OPPOSITE[side]
	if side == "L" or side == "R":
		# Couloir : vide au niveau de chaque fenêtre, sol juste dessous, sur toute la largeur.
		for w: Vector2i in sock["h"][t]:
			for y2: int in range(maxi(0, w.y - 6), w.y + 1):
				rows[y2] = "." .repeat(W)
	elif side == "T":
		# Chambre au-dessus : corniches de part et d'autre de la fenêtre basse, pour y prendre pied.
		for y3: int in range(2, H - 2):
			rows[y3] = "##" + ".".repeat(W - 4) + "##"
		rows[H - 3] = "#######" + ".".repeat(W - 14) + "#######"  # pire cas : corniches 2–6 et 13–17
	else:
		# Chambre au-dessous : sol, corniche droite (rangée 8) puis corniche gauche haute (rangée 3)
		# sous la fenêtre, pour remonter vers le module.
		# Règle : appui de départ au MILIEU (colonnes 7–10), sur une colonne de roche avec épaule.
		for y4: int in range(2, H - 2):
			rows[y4] = "##" + ".".repeat(W - 4) + "##"
		rows[3] = "##.....####.......##"
		rows[4] = "##.....####.......##"
		rows[5] = "##.......##.......##"
		rows[6] = "##.......##.......##"
		for y5: int in range(7, 11):
			rows[y5] = "##.......####.....##"
		for y6: int in range(11, 14):
			rows[y6] = "##.......####.##..##"
	return {"id": &"adaptateur", "mirror": false, "rows": rows, "sockets": {opp: [t]}, "tags": []}


## Appui d'essai dans l'adaptateur (pieds).
func _anchor(side: String, t: StringName, slot: Vector2i) -> Vector2:
	var W: int = size.x
	var H: int = size.y
	var c := TerrainGrid.CELL
	var ox: float = slot.x * W * c
	var oy: float = slot.y * H * c
	if side == "L" or side == "R":
		var w: Vector2i = sock["h"][t][0]
		var x: float = ox + (W * 0.5) * c
		return Vector2(x, oy + (w.y + 1) * c)
	if side == "T":
		return Vector2(ox + 3.5 * c, oy + (H - 3) * c)
	return Vector2(ox + 8.5 * c, oy + 3 * c)
