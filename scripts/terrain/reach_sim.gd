class_name ReachSim
extends RefCounted
## Validateur d'accessibilité J8 : simule le DÉPLACEMENT RÉEL du héros (règles de Hero._process_move)
## image par image (60 Hz) contre la grille logique, murs, plafonds et planches compris.
## Graphe d'appuis : marche, chutes, descentes, sauts. Chaque mouvement garde PLUSIEURS séquences
## d'entrées ; human_path() n'emprunte que des mouvements qui tolèrent les imprécisions d'un joueur.

const DT: float = 1.0 / 60.0
const HALF_W: float = 6.0
const BODY_H: float = 28.0
const MAX_FRAMES: int = 140
const ONE_WAY_MARGIN: float = 1.0
const MAX_VARIANTS: int = 6

var grid: TerrainGrid
var run_speed: float = 130.0
var ground_accel: float = 1400.0
var air_accel: float = 1000.0
var gravity: float = 900.0
var fall_mult: float = 1.5
var low_jump_mult: float = 2.2
var max_fall: float = 380.0
var jump_velocity: float = 345.0

## clé Vector2i(cellule x, rangée du sol) -> pieds (px)
var spots: Dictionary = {}
## clé -> Array de {to, kind, moves, vx0, hold, drop, hazard, variants}
var edges: Dictionary = {}
var hazard_spots: Dictionary = {}
## clé -> identifiant de la bande d'appui continue (même rangée, cellules consécutives)
var runs: Dictionary = {}
var run_spots: Array = []

var _keys: Array = []
var _results: Array = []
var _has_hazard: bool = false
var _near_hazard := PackedByteArray()
var _w: int = 0
var _h: int = 0
var _ox: float = 0.0
var _oy: float = 0.0
var _cells: PackedByteArray
## Copie bordée de roche (hors grille = roche) : lectures sans test de bornes dans la boucle chaude.
const PAD: int = 16
var _pw: int = 0
var _pad := PackedByteArray()
## Bande d'appui par cellule (-1 : aucune), même indexation que `cells`.
var _run_at := PackedInt32Array()
var sims_run: int = 0


func _init(p_grid: TerrainGrid, data: HeroData = null) -> void:
	grid = p_grid
	if data != null:
		run_speed = data.run_speed
		ground_accel = data.ground_accel
		air_accel = data.air_accel
		gravity = data.gravity
		fall_mult = data.fall_gravity_mult
		low_jump_mult = data.low_jump_gravity_mult
		max_fall = data.max_fall_speed
		jump_velocity = data.jump_velocity
	_cache_grid()


func _cache_grid() -> void:
	_w = grid.width
	_h = grid.height
	_ox = grid.origin.x
	_oy = grid.origin.y
	_cells = grid.cells
	_has_hazard = _cells.has(TerrainGrid.HAZARD)
	_pw = _w + PAD * 2
	_pad = PackedByteArray()
	_pad.resize(_pw * (_h + PAD * 2))
	_pad.fill(TerrainGrid.SOLID)
	for y: int in _h:
		for x: int in _w:
			_pad[(y + PAD) * _pw + x + PAD] = _cells[y * _w + x]
	# Cases de pieds d'où le corps peut toucher des ronces (filtre rapide de _in_hazard).
	_near_hazard.resize(_w * _h)
	_near_hazard.fill(0)
	if _has_hazard:
		for i: int in _cells.size():
			if _cells[i] == TerrainGrid.HAZARD:
				for dy: int in range(-1, 3):
					for dx: int in range(-1, 2):
						var nx: int = i % _w + dx
						var ny: int = i / _w + dy
						if nx >= 0 and nx < _w and ny >= 0 and ny < _h:
							_near_hazard[ny * _w + nx] = 1


func _cell(x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= _w or y >= _h:
		return TerrainGrid.SOLID
	return _cells[y * _w + x]


func _box_solid(x0: float, y0: float, x1: float, y1: float) -> bool:
	var cx1: int = floori((x1 - _ox) * 0.125)
	var cy1: int = floori((y1 - _oy) * 0.125)
	for y: int in range(floori((y0 - _oy) * 0.125), cy1 + 1):
		for x: int in range(floori((x0 - _ox) * 0.125), cx1 + 1):
			if _cell(x, y) == TerrainGrid.SOLID:
				return true
	return false


func _in_hazard(px: float, py: float) -> bool:
	if not _has_hazard:
		return false
	var fx: int = floori((px - _ox) * 0.125)
	var fy: int = floori((py - 0.5 - _oy) * 0.125)
	# (les ronces réelles débordent de 4 px au-dessus de leur cellule)
	if fx < 0 or fy < 0 or fx >= _w or fy >= _h or _near_hazard[fy * _w + fx] == 0:
		return false
	var cx1: int = floori((px + HALF_W - 0.05 - _ox) * 0.125)
	var cy1: int = floori((py + 3.5 - _oy) * 0.125)
	for y: int in range(floori((py - 13.0 - _oy) * 0.125), cy1 + 1):
		for x: int in range(floori((px - HALF_W + 0.05 - _ox) * 0.125), cx1 + 1):
			if _cell(x, y) == TerrainGrid.HAZARD:
				return true
	return false


## `moves` : [[image, direction], ...] ; `hold` : images de saut tenu (0 = pas de saut) ;
## `speed` : vitesse de course (défaut : celle du graphe).
func simulate(feet: Vector2, vx0: float, moves: Array, hold: int, drop: bool = false, record: bool = false, speed: float = -1.0) -> Dictionary:
	var track: Array = []
	var r := _sim(feet.x, feet.y, vx0, moves, hold, drop, run_speed if speed < 0.0 else speed, track if record else null)
	return {"landed": r.w > 0.0, "feet": Vector2(r.x, r.y), "vx": r.z, "frames": track.size() if record else MAX_FRAMES, "path": PackedVector2Array(track), "hazard": r.w == 2.0 or r.w == -1.0}


## Cœur de la simulation, sans allocation. Renvoie (x, y, vx, issue) ; issue : 1 posé, 2 posé en ayant
## touché des ronces, 0 pas posé, -1 pas posé et ronces.
func _sim(px0: float, py0: float, vx0: float, moves: Array, hold: int, drop: bool, top_speed: float, track: Variant = null) -> Vector4:
	# Coordonnées locales à la copie bordée : cellule = v / 8, index direct.
	var bx: float = _ox - PAD * 8.0
	var by: float = _oy - PAD * 8.0
	var px: float = px0 - bx
	var py: float = py0 - by
	var vx: float = vx0
	var vy: float = 0.0
	var cells: PackedByteArray = _pad
	var pw: int = _pw
	var ground_step: float = ground_accel * DT
	var air_step: float = air_accel * DT
	var g_up: float = gravity * DT
	var g_low: float = gravity * low_jump_mult * DT
	var g_down: float = gravity * fall_mult * DT
	var floor_limit: float = (_h + PAD) * 8.0 + 64.0
	var hazard: bool = false
	var on_floor: bool = true
	var airborne: bool = false
	var no_plank: int = -1
	var target: float = 0.0
	var mi: int = 0
	var mn: int = moves.size()
	var next_f: int = int(moves[0][0]) if mn > 0 else 1 << 30
	var walked: int = 0
	for f: int in MAX_FRAMES:
		while f >= next_f:
			target = float(moves[mi][1]) * top_speed
			mi += 1
			next_f = int(moves[mi][0]) if mi < mn else 1 << 30
		vx = move_toward(vx, target, ground_step if on_floor else air_step)
		if vy > 0.0:
			vy = minf(vy + g_down, max_fall)
		elif vy < 0.0 and f >= hold:
			vy += g_low
		else:
			vy += g_up
		if f == 0:
			if hold > 0:
				vy = -jump_velocity
				on_floor = false
				airborne = true
			if drop:
				vy = maxf(vy, 40.0)
				no_plank = 12
				on_floor = false
				airborne = true
		if on_floor:
			vy = 0.0
		# Godot déplace X et Y ensemble : la tête est testée sur tout l'espace balayé.
		var prev_x: float = px
		if vx != 0.0:
			var nx: float = px + vx * DT
			# Le corps était libre : seule la colonne de tête peut toucher un mur.
			var cx: int = int((nx + (5.99 if vx > 0.0 else -5.99)) * 0.125)
			var i: int = int((py - 27.99) * 0.125) * pw + cx
			var last: int = int((py - 0.06) * 0.125) * pw + cx
			while i <= last:
				if cells[i] == 1:
					nx = maxf(px, minf(nx, cx * 8 - 6.01)) if vx > 0.0 else minf(px, maxf(nx, (cx + 1) * 8 + 6.01))
					vx = 0.0
					break
				i += pw
			px = nx
		if _has_hazard and not hazard and _in_hazard(px + bx, py + by):
			hazard = true
		var x0: int = int((px - 5.995) * 0.125)
		var x1: int = int((px + 5.995) * 0.125)
		if on_floor:
			var fi: int = int((py + 0.5) * 0.125) * pw
			var held: bool = false
			for x: int in range(x0, x1 + 1):
				var c: int = cells[fi + x]
				if c == 1 or (c == 2 and f >= no_plank):
					held = true
					break
			if held:
				walked += 1
				if walked > 40:
					break
				if track != null:
					track.append(Vector2(px + bx, py + by))
				continue
			on_floor = false
			airborne = true
		var ny: float = py + vy * DT
		if vy > 0.0:
			var landed: bool = false
			for row: int in range(int((py + 0.01) * 0.125), int(ny * 0.125) + 1):
				var top: float = row * 8.0
				if top < py - ONE_WAY_MARGIN or top > ny:
					continue
				for x2: int in range(x0, x1 + 1):
					var k: int = cells[row * pw + x2]
					if k == 1 or (k == 2 and f >= no_plank and py <= top + ONE_WAY_MARGIN):
						landed = true
						break
				if landed:
					py = top
					break
			if landed:
				if track != null:
					track.append(Vector2(px + bx, py + by))
				if airborne:
					if _has_hazard and not hazard:
						hazard = _in_hazard(px + bx, py + by)
					return Vector4(px + bx, py + by, vx, 2.0 if hazard else 1.0)
				on_floor = true
				vy = 0.0
				continue
		elif vy < 0.0:
			var ha: int = int((minf(px, prev_x) - 5.995) * 0.125)
			var hb: int = int((maxf(px, prev_x) + 5.995) * 0.125)
			var hit: bool = false
			for hr: int in range(int((ny - 27.99) * 0.125), int((py - 28.01) * 0.125) + 1):
				for hx: int in range(ha, hb + 1):
					if cells[hr * pw + hx] == 1:
						hit = true
						break
				if hit:
					break
			if hit:
				ny = (int((ny - 27.99) * 0.125) + 1) * 8.0 + BODY_H
				vy = 0.0
		py = ny
		if track != null:
			track.append(Vector2(px + bx, py + by))
		if _has_hazard and not hazard and _in_hazard(px + bx, py + by):
			hazard = true
		if py > floor_limit:
			break
	return Vector4(px + bx, py + by, vx, -1.0 if hazard else 0.0)


func _floor_under(p: Vector2, no_plank: bool) -> bool:
	var row: int = floori((p.y + 0.5 - _oy) * 0.125)
	var x1: int = floori((p.x + HALF_W - 0.005 - _ox) * 0.125)
	for x: int in range(floori((p.x - HALF_W + 0.005 - _ox) * 0.125), x1 + 1):
		var c: int = _cell(x, row)
		if c == TerrainGrid.SOLID or (c == TerrainGrid.ONE_WAY and not no_plank):
			return true
	return false


# --- Graphe ---------------------------------------------------------------------------

func spot_key(feet: Vector2) -> Vector2i:
	return grid.to_cell(feet + Vector2(0, 0.5))


func nearest_spot(feet: Vector2) -> Vector2i:
	var k := spot_key(feet)
	for dx: int in [0, -1, 1, -2, 2]:
		if spots.has(Vector2i(k.x + dx, k.y)):
			return Vector2i(k.x + dx, k.y)
	return Vector2i(-1, -1)


## Bande d'appui sous des pieds (mêmes tolérances que nearest_spot) ; -1 : aucune.
func _run_near(px: float, py: float) -> int:
	var y: int = floori((py + 0.5 - _oy) * 0.125)
	var x: int = floori((px - _ox) * 0.125)
	if y < 0 or y >= _h:
		return -1
	for dx: int in [0, -1, 1, -2, 2]:
		if x + dx >= 0 and x + dx < _w and _run_at[y * _w + x + dx] >= 0:
			return _run_at[y * _w + x + dx]
	return -1


func build(region: Rect2i = Rect2i()) -> void:
	build_begin(region)
	# Grille en lecture seule, un résultat par indice : l'ordre ne dépend pas des fils d'exécution.
	if _keys.size() > 40:
		var tid: int = WorkerThreadPool.add_group_task(_build_one, _keys.size(), -1, true)
		WorkerThreadPool.wait_for_group_task_completion(tid)
	else:
		for i: int in _keys.size():
			_build_one(i)
	build_finish()


## Construction par TRANCHES (génération anticipée) : build_begin(), build_step(échéance) jusqu'à true,
## build_finish(). Même résultat que build() (chaque appui est indépendant, résultats rangés par indice).
var _cursor: int = 0


## Compteur (tests : le chemin normal du jeu ne doit jamais construire le graphe).
static var builds: int = 0


func build_begin(region: Rect2i = Rect2i()) -> void:
	builds += 1
	spots.clear()
	edges.clear()
	hazard_spots.clear()
	runs.clear()
	run_spots.clear()
	links = []
	_cache_grid()
	for feet: Vector2 in grid.standing_spots():
		var k := spot_key(feet)
		if not region.has_area() or region.has_point(k):
			spots[k] = feet
	_keys = spots.keys()
	# Bandes continues (standing_spots parcourt rangée par rangée, de gauche à droite).
	for k: Vector2i in _keys:
		var left := Vector2i(k.x - 1, k.y)
		for dx: int in [-1, 0, 1]:
			if grid.get_cell(k.x + dx, k.y - 1) == TerrainGrid.HAZARD:
				hazard_spots[k] = true
		if runs.has(left) and hazard_spots.has(left) == hazard_spots.has(k):
			runs[k] = runs[left]
			run_spots[runs[k]].append(k)
		else:
			runs[k] = run_spots.size()
			run_spots.append([k])
		for dx: int in [-1, 0, 1]:
			if grid.get_cell(k.x + dx, k.y - 1) == TerrainGrid.HAZARD:
				hazard_spots[k] = true
	_run_at.resize(_w * _h)
	_run_at.fill(-1)
	for rk: Vector2i in _keys:
		_run_at[rk.y * _w + rk.x] = runs[rk]
	_results = []
	_results.resize(_keys.size())
	_cursor = 0


## true quand tous les appuis sont calculés.
func build_step(deadline_usec: int) -> bool:
	while _cursor < _keys.size():
		_build_one(_cursor)
		_cursor += 1
		if (_cursor & 7) == 0 and Time.get_ticks_usec() >= deadline_usec:
			break
	return _cursor >= _keys.size()


func build_finish() -> void:
	for i2: int in _keys.size():
		edges[_keys[i2]] = _results[i2]
		sims_run += (_results[i2] as Array).size()
	_results = []


func _build_one(i: int) -> void:
	_results[i] = _moves_from(_keys[i])


func _moves_from(k: Vector2i) -> Array:
	var out: Array = []
	var feet: Vector2 = spots[k]
	for d: int in [-1, 1]:
		var n := Vector2i(k.x + d, k.y)
		if spots.has(n):
			out.append({"to": n, "kind": &"walk", "moves": [[0, d]], "vx0": 0.0, "hold": 0, "drop": false, "hazard": false, "variants": []})
	var by_run: Dictionary = {}
	for d2: int in [-1, 1]:
		if not spots.has(Vector2i(k.x + d2, k.y)):
			for vx: float in [d2 * run_speed * 0.5, d2 * run_speed]:
				for pattern: Array in [[[0, d2]], [[0, d2], [8, 0]]]:
					_try(out, by_run, k, feet, vx, pattern, 0, false, &"fall")
	if grid.get_cell(k.x, k.y) == TerrainGrid.ONE_WAY:
		for p2: Array in [[[0, 0]], [[0, 0], [6, 1]], [[0, 0], [6, -1]]]:
			_try(out, by_run, k, feet, 0.0, p2, 0, true, &"drop")
	var edge: bool = false
	for dx: int in [-3, -2, -1, 1, 2, 3]:
		if not spots.has(Vector2i(k.x + dx, k.y)):
			edge = true
	if not edge and posmod(k.x, 3) != 0:
		return out
	_try(out, by_run, k, feet, 0.0, [[0, 0]], 40, false, &"jump")
	for d3: int in [-1, 1]:
		if spots.has(Vector2i(k.x - d3, k.y)) and spots.has(Vector2i(k.x - 2 * d3, k.y)):
			_try(out, by_run, k, feet, d3 * run_speed, [[0, d3]], 40, false, &"jump")
			_try(out, by_run, k, feet, d3 * run_speed, [[0, d3], [26, 0]], 40, false, &"jump")
			_try(out, by_run, k, feet, d3 * run_speed, [[0, d3]], 10, false, &"jump")
		for m: Array in [[[0, d3]], [[0, d3], [16, 0]], [[0, d3], [28, 0]], [[0, 0], [8, d3]], [[0, 0], [16, d3]], [[0, 0], [10, d3], [30, 0]]]:
			_try(out, by_run, k, feet, 0.0, m, 40, false, &"jump")
		_try(out, by_run, k, feet, 0.0, [[0, d3]], 10, false, &"jump")
	return out


func _try(out: Array, by_run: Dictionary, from: Vector2i, feet: Vector2, vx0: float, moves: Array, hold: int, drop: bool, kind: StringName) -> void:
	var r := _sim(feet.x, feet.y, vx0, moves, hold, drop, run_speed)
	if r.w <= 0.0:
		return
	var rid: int = _run_near(r.x, r.y)
	if rid < 0 or rid == _run_at[from.y * _w + from.x]:
		return
	var e: Dictionary = {"to": nearest_spot(Vector2(r.x, r.y)), "kind": kind, "moves": moves, "vx0": vx0, "hold": hold, "drop": drop, "hazard": r.w == 2.0, "variants": []}
	if not by_run.has(rid):
		by_run[rid] = e
		out.append(e)
	elif (by_run[rid]["variants"] as Array).size() < MAX_VARIANTS:
		by_run[rid]["variants"].append(e)
		if bool(by_run[rid]["hazard"]) and not e["hazard"]:
			by_run[rid]["hazard"] = false


# --- Marges humaines ------------------------------------------------------------------

## Vitesses des deux héros, départ décalé de ±5 px, direction en retard de 4 images (67 ms), saut
## relâché tôt (16 images), élan incomplet, arrêt à l'atterrissage sans tomber : on finit toujours
## sur la bande visée, sans traverser de ronce.
func tolerant(from: Vector2i, e: Dictionary) -> bool:
	var feet: Vector2 = spots[from]
	var moves: Array = e["moves"]
	var vx: float = e["vx0"]
	var hold: int = e["hold"]
	var drop: bool = e["drop"]
	var goal: int = runs[e["to"]]
	var late: Array = []
	for m: Array in moves:
		late.append([int(m[0]) + 4, m[1]])
	# Les essais qui éliminent le plus souvent d'abord ; mêmes conditions, seul l'ordre change.
	if not _trial(feet.x, feet.y, vx, late, hold, drop, 130.0, goal):
		return false
	if vx == 0.0 and hold > 0 and not moves.is_empty():
		# départ « arrêté » qui ne l'est pas tout à fait
		if not _trial(feet.x, feet.y, 40.0, moves, hold, drop, 130.0, goal) or not _trial(feet.x, feet.y, -40.0, moves, hold, drop, 130.0, goal):
			return false
	if hold > 16:
		if not _trial(feet.x, feet.y, vx, moves, 16, drop, 130.0, goal):
			return false
	elif hold > 0:
		# petit saut : appui plus court ou plus long
		if not _trial(feet.x, feet.y, vx, moves, maxi(3, hold - 3), drop, 130.0, goal) or not _trial(feet.x, feet.y, vx, moves, hold + 3, drop, 130.0, goal):
			return false
	if e["kind"] == &"fall":
		if not _trial(feet.x, feet.y, 0.0, moves, hold, drop, 130.0, goal):
			return false
	elif vx != 0.0 and not _trial(feet.x, feet.y, vx * 0.8, moves, hold, drop, 130.0, goal):
		return false
	for off: float in [-5.0, 5.0]:
		var p0 := feet + Vector2(off, 0)
		if not _floor_under(p0, false) or not grid.body_clear(p0):
			continue  # position de départ impossible : ce n'est pas une imprécision possible
		if not _trial(p0.x, p0.y, vx, moves, hold, drop, 130.0, goal):
			return false
	# Geste nominal des deux héros : appui franc (3 px). Les essais perturbés, eux, peuvent finir au bord.
	return _trial(feet.x, feet.y, vx, moves, hold, drop, 130.0, goal, 3.0) and _trial(feet.x, feet.y, vx * 135.0 / run_speed, moves, hold, drop, 135.0, goal, 3.0)


func _trial(x: float, y: float, vx: float, moves: Array, hold: int, drop: bool, speed: float, goal: int, overlap: float = 0.2) -> bool:
	var r := _sim(x, y, vx, moves, hold, drop, speed)
	if r.w != 1.0 or _run_near(r.x, r.y) != goal:
		return false
	var slide: float = signf(r.z) * r.z * r.z / (2.0 * ground_accel)
	return _floor_firm(r.x, r.y, overlap) and _floor_firm(r.x + slide, r.y, overlap)


## Appui FERME : au moins `overlap` px du corps reposent sur un sol (le jeu arrête le corps 0,07 px avant un mur,
## le simulateur 0,01 px : un atterrissage sur 1 px n'est pas un mouvement qu'un joueur réussit).
func _floor_firm(px: float, py: float, overlap: float) -> bool:
	var row: int = floori((py + 0.5 - _oy) * 0.125)
	for x: int in range(floori((px - HALF_W + overlap - _ox) * 0.125), floori((px + HALF_W - overlap - _ox) * 0.125) + 1):
		var c: int = _cell(x, row)
		if c == TerrainGrid.SOLID or c == TerrainGrid.ONE_WAY:
			return true
	return false


## Liaisons TOLÉRANTES entre bandes : links[bande] = {bande d'arrivée: {"from": appui, "e": mouvement}}.
var links: Array = []


func build_links() -> void:
	if links.size() == run_spots.size():
		return
	links = []
	links.resize(run_spots.size())
	var tid: int = WorkerThreadPool.add_group_task(_links_one, run_spots.size(), -1, true)
	WorkerThreadPool.wait_for_group_task_completion(tid)


## Même chose par tranches : links_begin(), links_step(échéance) jusqu'à true.
var _link_cursor: int = 0


func links_begin() -> void:
	_link_cursor = 0
	if links.size() == run_spots.size():
		_link_cursor = run_spots.size()
		return
	links = []
	links.resize(run_spots.size())


func links_step(deadline_usec: int) -> bool:
	while _link_cursor < run_spots.size():
		_links_one(_link_cursor)
		_link_cursor += 1
		if Time.get_ticks_usec() >= deadline_usec:
			break
	return _link_cursor >= run_spots.size()


func _links_one(i: int) -> void:
	var out: Dictionary = {}
	var cells: Array = run_spots[i]
	if hazard_spots.has(cells[0]):
		links[i] = out
		return
	var cands: Dictionary = {}
	for k: Vector2i in cells:
		for e: Dictionary in edges[k]:
			if e["kind"] == &"walk" or hazard_spots.has(e["to"]):
				continue
			var rid: int = runs[e["to"]]
			if not cands.has(rid):
				cands[rid] = []
			cands[rid].append([k, e])
	for rid2: int in cands:
		var tries: int = 0
		for pass_i: int in MAX_VARIANTS + 1:
			for c: Array in cands[rid2]:
				var e2: Dictionary = c[1]
				if pass_i > 0:
					if pass_i > (e2["variants"] as Array).size():
						continue
					e2 = e2["variants"][pass_i - 1]
				tries += 1
				if not e2["hazard"] and tolerant(c[0], e2):
					out[rid2] = {"from": c[0], "e": e2}
					break
				if tries > 60:
					break
			if out.has(rid2) or tries > 60:
				break
	links[i] = out


## Étapes [{from, e}] d'un chemin humain de a vers b (marche entre les étapes) ; null si impossible.
## Dijkstra à tas binaire : à distance égale, la bande entrée la première dans l'ensemble ouvert passe
## d'abord (exactement le choix de l'ancienne sélection linéaire, voir human_plan_reference).
func human_plan(a: Vector2i, b: Vector2i, banned_links: Dictionary = {}, banned: Dictionary = {}) -> Variant:
	if not spots.has(a) or not spots.has(b):
		return null
	build_links()
	var goal: int = runs[b]
	var dist: Dictionary = {runs[a]: 0}
	var at: Dictionary = {runs[a]: a}
	var via: Dictionary = {}
	# Ensemble ouvert : rid -> numéro d'arrivée (ordre d'insertion) ; tas d'entrées (dist, ordre, rid) à suppression paresseuse.
	var open: Dictionary = {runs[a]: 0}
	var seq: int = 1
	var heap := PackedInt64Array()
	_heap_push(heap, _pack(0, 0, runs[a]))
	while not open.is_empty():
		var cur: int = -1
		while not heap.is_empty():
			var top: int = _heap_pop(heap)
			var rid0: int = top & 0xfffff
			if open.has(rid0) and int(open[rid0]) == ((top >> 20) & 0xfffff) and int(dist[rid0]) == (top >> 40):
				cur = rid0
				break
		if cur < 0:
			return null
		open.erase(cur)
		if cur == goal and _crosses(at[cur], b, banned):
			return null  # la dernière marche traverserait la zone interdite
		if cur == goal:
			var steps: Array = []
			while via.has(cur):
				steps.push_front(via[cur][1])
				cur = via[cur][0]
			return steps
		for rid: int in links[cur]:
			var l: Dictionary = links[cur][rid]
			if banned_links.has(Vector2i(cur, rid)) or banned.has(l["e"]["to"]) or _crosses(at[cur], l["from"], banned):
				continue
			var nd: int = int(dist[cur]) + 10 + absi((l["from"] as Vector2i).x - (at[cur] as Vector2i).x)
			if nd < int(dist.get(rid, 1 << 30)):
				dist[rid] = nd
				at[rid] = l["e"]["to"]
				via[rid] = [cur, l]
				if not open.has(rid):
					open[rid] = seq
					seq += 1
				_heap_push(heap, _pack(nd, int(open[rid]), rid))
	return null


static func _pack(d: int, order: int, rid: int) -> int:
	return (d << 40) | (order << 20) | rid


static func _heap_push(h: PackedInt64Array, v: int) -> void:
	h.append(v)
	var i: int = h.size() - 1
	while i > 0:
		var p: int = (i - 1) >> 1
		if h[p] <= v:
			break
		h[i] = h[p]
		i = p
	h[i] = v


static func _heap_pop(h: PackedInt64Array) -> int:
	var top: int = h[0]
	var last: int = h[h.size() - 1]
	h.resize(h.size() - 1)
	var n: int = h.size()
	if n > 0:
		var i: int = 0
		while true:
			var c: int = 2 * i + 1
			if c >= n:
				break
			if c + 1 < n and h[c + 1] < h[c]:
				c += 1
			if h[c] >= last:
				break
			h[i] = h[c]
			i = c
		h[i] = last
	return top


## Version d'origine (sélection linéaire du minimum), gardée comme RÉFÉRENCE des tests : human_plan doit rendre exactement le même chemin.
func human_plan_reference(a: Vector2i, b: Vector2i, banned_links: Dictionary = {}, banned: Dictionary = {}) -> Variant:
	if not spots.has(a) or not spots.has(b):
		return null
	build_links()
	var goal: int = runs[b]
	var dist: Dictionary = {runs[a]: 0}
	var at: Dictionary = {runs[a]: a}
	var via: Dictionary = {}
	var open: Dictionary = {runs[a]: true}
	while not open.is_empty():
		var cur: int = -1
		for r: int in open:
			if cur < 0 or dist[r] < dist[cur]:
				cur = r
		open.erase(cur)
		if cur == goal and _crosses(at[cur], b, banned):
			return null  # la dernière marche traverserait la zone interdite
		if cur == goal:
			var steps: Array = []
			while via.has(cur):
				steps.push_front(via[cur][1])
				cur = via[cur][0]
			return steps
		for rid: int in links[cur]:
			var l: Dictionary = links[cur][rid]
			if banned_links.has(Vector2i(cur, rid)) or banned.has(l["e"]["to"]) or _crosses(at[cur], l["from"], banned):
				continue
			var nd: int = int(dist[cur]) + 10 + absi((l["from"] as Vector2i).x - (at[cur] as Vector2i).x)
			if nd < int(dist.get(rid, 1 << 30)):
				dist[rid] = nd
				at[rid] = l["e"]["to"]
				via[rid] = [cur, l]
				open[rid] = true
	return null


## Même chemin, déroulé appui par appui.
func human_path(a: Vector2i, b: Vector2i, banned: Dictionary = {}) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var plan: Variant = human_plan(a, b, {}, banned)
	if plan == null:
		return out
	var cur := a
	for s: Dictionary in plan:
		_walk(out, cur, s["from"])
		cur = s["e"]["to"]
	_walk(out, cur, b)
	return out


func _walk(out: Array[Vector2i], a: Vector2i, b: Vector2i) -> void:
	var dx: int = 1 if b.x >= a.x else -1
	for x: int in range(a.x, b.x + dx, dx):
		out.append(Vector2i(x, a.y))


## Bandes atteignables depuis `a` (ou depuis lesquelles on rejoint `a`) par liaisons tolérantes.
func human_runs(a: Vector2i, reverse: bool = false) -> Dictionary:
	build_links()
	var adj: Dictionary = {}
	for i: int in links.size():
		for rid: int in links[i]:
			var f: int = rid if reverse else i
			if not adj.has(f):
				adj[f] = []
			adj[f].append(i if reverse else rid)
	var seen: Dictionary = {runs[a]: true}
	var queue: Array[int] = [runs[a]]
	var head: int = 0
	while head < queue.size():
		for n: int in adj.get(queue[head], []):
			if not seen.has(n):
				seen[n] = true
				queue.append(n)
		head += 1
	return seen


# --- Requêtes -------------------------------------------------------------------------

func path(a: Vector2i, b: Vector2i, safe: bool, banned: Dictionary = {}, banned_edges: Dictionary = {}) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not spots.has(a) or not spots.has(b):
		return out
	var prev: Dictionary = {a: a}
	var queue: Array[Vector2i] = [a]
	var head: int = 0
	while head < queue.size() and not prev.has(b):
		var cur: Vector2i = queue[head]
		head += 1
		for e: Dictionary in edges.get(cur, []):
			var n: Vector2i = e["to"]
			if prev.has(n) or banned.has(n) or (safe and (hazard_spots.has(n) or bool(e["hazard"]))):
				continue
			if banned_edges.has(Vector4i(cur.x, cur.y, n.x, n.y)):
				continue
			prev[n] = cur
			queue.append(n)
	if not prev.has(b):
		return out
	var c: Vector2i = b
	while c != a:
		out.push_front(c)
		c = prev[c]
	out.push_front(a)
	return out


func reachable(a: Vector2i, safe: bool = false) -> Dictionary:
	var seen: Dictionary = {a: true}
	var queue: Array[Vector2i] = [a]
	var head: int = 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		for e: Dictionary in edges.get(cur, []):
			var n: Vector2i = e["to"]
			if seen.has(n) or (safe and (hazard_spots.has(n) or bool(e["hazard"]))):
				continue
			seen[n] = true
			queue.append(n)
	return seen


## Appuis depuis lesquels on rejoint `goal`.
func can_reach(goal: Vector2i, safe: bool = false) -> Dictionary:
	var rev: Dictionary = {}
	for k: Vector2i in edges:
		for e: Dictionary in edges[k]:
			if (safe and bool(e["hazard"])):
				continue
			var n: Vector2i = e["to"]
			if not rev.has(n):
				rev[n] = []
			(rev[n] as Array).append(k)
	var seen: Dictionary = {goal: true}
	var queue: Array[Vector2i] = [goal]
	var head: int = 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		for n: Vector2i in rev.get(cur, []):
			if seen.has(n) or (safe and hazard_spots.has(n)):
				continue
			seen[n] = true
			queue.append(n)
	return seen


func edge_between(a: Vector2i, b: Vector2i) -> Dictionary:
	for e: Dictionary in edges.get(a, []):
		if e["to"] == b:
			return e
	return {}


func _crosses(a: Vector2i, b: Vector2i, banned: Dictionary) -> bool:
	if banned.is_empty():
		return false
	for x: int in range(mini(a.x, b.x), maxi(a.x, b.x) + 1):
		if banned.has(Vector2i(x, a.y)):
			return true
	return false


## Raccorde des pieds réels au graphe par un pas horizontal, appuyé et libre sur tout le trajet.
## Une position en l'air ou un appui trop loin ne fournit pas de point de départ sûr.
func grounded_spot(feet: Vector2) -> Vector2i:
	var none := Vector2i(-1, -1)
	if not feet.is_finite() or not grid.body_clear(feet) or _in_hazard(feet.x, feet.y):
		return none
	var key := nearest_spot(feet)
	if not spots.has(key):
		return none
	var spot: Vector2 = spots[key]
	if absf(spot.y - feet.y) > 0.5:
		return none
	var left := minf(spot.x, feet.x)
	var right := maxf(spot.x, feet.x)
	var top := minf(spot.y, feet.y) - BODY_H
	var swept := Rect2(left - HALF_W, top, right - left + HALF_W * 2.0, spot.y - top)
	if grid.box_hits_solid(swept) or hazard_spots.has(key):
		return none
	# Une colonne de roche sous chaque centre entre les deux pieds suffit pour ce pas.
	var first := grid.to_cell(Vector2(left, spot.y + 0.5))
	var last := grid.to_cell(Vector2(right, spot.y + 0.5))
	for column: int in range(first.x, last.x + 1):
		if not grid.in_bounds(column, first.y) or not grid.is_solid(column, first.y):
			return none
		if _in_hazard(grid.origin.x + (column + 0.5) * TerrainGrid.CELL, spot.y):
			return none
	return key
