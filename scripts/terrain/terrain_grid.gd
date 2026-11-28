class_name TerrainGrid
extends RefCounted
## Données LOGIQUES du terrain (J8) : une grille de cellules de 8 px, indépendante de l'habillage.
## Tout le reste en dérive : collisions (rectangles fusionnés), surfaces praticables, validation,
## habillage visuel (TerrainSkin). Origine du monde : la cellule (0, 0) a son coin haut-gauche en
## `origin` (px) ; pour rester compatible avec les secteurs existants, le sol de référence est à y = 320.

const CELL: int = 8

enum { AIR = 0, SOLID = 1, ONE_WAY = 2, HAZARD = 3 }
## Arrière-plan d'une cellule d'air : ciel ouvert ou paroi de grotte (habillage seulement).
enum { BACK_SKY = 0, BACK_CAVE = 1 }

var width: int = 0
var height: int = 0
var origin: Vector2 = Vector2.ZERO
var cells: PackedByteArray
var back: PackedByteArray
## Supports visuels (poteaux, cordes) : de l'air pour la physique, une justification pour l'œil.
var supports: PackedByteArray
## Matière d'une cellule pleine (habillage) : roche ou maçonnerie.
var mat: PackedByteArray
## Région / style d'habillage (ex. &"escarpement", &"basses_terres").
var style: StringName = &""

enum { MAT_ROCK = 0, MAT_MASONRY = 1 }
enum { SUPPORT_NONE = 0, SUPPORT_POST = 1, SUPPORT_PILLAR = 2, SUPPORT_ROCK = 3, SUPPORT_CRAG = 4 }


func _init(w: int = 0, h: int = 0, fill: int = SOLID) -> void:
	width = w
	height = h
	cells = PackedByteArray()
	cells.resize(w * h)
	cells.fill(fill)
	back = PackedByteArray()
	back.resize(w * h)
	back.fill(BACK_CAVE)
	supports = PackedByteArray()
	supports.resize(w * h)
	mat = PackedByteArray()
	mat.resize(w * h)


func in_bounds(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < width and y < height


## Hors de la grille = roche (un secteur est toujours fermé par le terrain).
func get_cell(x: int, y: int) -> int:
	if not in_bounds(x, y):
		return SOLID
	return cells[y * width + x]


func set_cell(x: int, y: int, v: int) -> void:
	if in_bounds(x, y):
		cells[y * width + x] = v


func get_back(x: int, y: int) -> int:
	return back[y * width + x] if in_bounds(x, y) else BACK_CAVE


func set_back(x: int, y: int, v: int) -> void:
	if in_bounds(x, y):
		back[y * width + x] = v


func is_solid(x: int, y: int) -> bool:
	return get_cell(x, y) == SOLID


## Bloque un corps qui descend (sol plein ou plateforme traversable).
func is_floor(x: int, y: int) -> bool:
	var c: int = get_cell(x, y)
	return c == SOLID or c == ONE_WAY


func cell_rect(x: int, y: int) -> Rect2:
	return Rect2(origin + Vector2(x * CELL, y * CELL), Vector2(CELL, CELL))


func to_cell(p: Vector2) -> Vector2i:
	var q := (p - origin) / float(CELL)
	return Vector2i(floori(q.x), floori(q.y))


func size_px() -> Vector2:
	return Vector2(width * CELL, height * CELL)


## Copie indépendante (variantes, état modifié par un événement).
func duplicate_grid() -> TerrainGrid:
	var g := TerrainGrid.new(width, height)
	g.origin = origin
	g.cells = cells.duplicate()
	g.back = back.duplicate()
	g.supports = supports.duplicate()
	g.mat = mat.duplicate()
	g.style = style
	return g


## Empreinte déterministe (reproductibilité des graines, synchronisation hôte/invité, reprise) :
## SHA-256 explicite des octets (stable d'une version de Godot à l'autre, contrairement à hash()).
func checksum() -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	var head := PackedByteArray()
	head.resize(8)
	head.encode_s32(0, width)
	head.encode_s32(4, height)
	ctx.update(head)
	ctx.update(cells)
	ctx.update(back)
	ctx.update(mat)
	ctx.update(supports)
	return ctx.finish().hex_encode().left(16)


func get_mat(x: int, y: int) -> int:
	return mat[y * width + x] if in_bounds(x, y) else MAT_ROCK


func get_support(x: int, y: int) -> int:
	return supports[y * width + x] if in_bounds(x, y) else SUPPORT_NONE


# --- Collisions --------------------------------------------------------------------

## Rectangles (px) couvrant toutes les cellules d'un type : fusion par lignes puis verticalement.
## Les sols deviennent de longues bandes continues (pas de jointure sous les pieds).
func merged_rects(kind: int) -> Array[Rect2]:
	var out: Array[Rect2] = []
	# Segments ouverts : clé "x0,x1" -> [y0, y1]
	var open: Dictionary = {}
	for y: int in height + 1:
		var runs: Dictionary = {}
		if y < height:
			var x: int = 0
			while x < width:
				if cells[y * width + x] == kind:
					var x0: int = x
					while x < width and cells[y * width + x] == kind:
						x += 1
					runs[Vector2i(x0, x)] = true
				else:
					x += 1
		# Fermer les segments qui ne continuent pas.
		for key: Vector2i in open.keys():
			if not runs.has(key):
				var span: Vector2i = open[key]
				out.append(Rect2(origin + Vector2(key.x * CELL, span.x * CELL), Vector2((key.y - key.x) * CELL, (y - span.x) * CELL)))
				open.erase(key)
		for key: Vector2i in runs:
			if not open.has(key):
				open[key] = Vector2i(y, y)
	return out


## Plateformes traversables : une rangée de cellules = une planche de 8 px (comme les secteurs J1–J7).
func one_way_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for y: int in height:
		var x: int = 0
		while x < width:
			if cells[y * width + x] == ONE_WAY:
				var x0: int = x
				while x < width and cells[y * width + x] == ONE_WAY:
					x += 1
				out.append(Rect2(origin + Vector2(x0 * CELL, y * CELL), Vector2((x - x0) * CELL, CELL)))
			else:
				x += 1
	return out


## Bandes de ronces (px) : une ronce occupe le bas de sa cellule, posée sur le sol.
func hazard_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for y: int in height:
		var x: int = 0
		while x < width:
			if cells[y * width + x] == HAZARD:
				var x0: int = x
				while x < width and cells[y * width + x] == HAZARD:
					x += 1
				out.append(Rect2(origin + Vector2(x0 * CELL, y * CELL - 4), Vector2((x - x0) * CELL, 12)))
			else:
				x += 1
	return out


## Air (non plein) relié à la cellule `start` : 1 par cellule atteinte.
func flood(start: Vector2i) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(width * height)
	if not in_bounds(start.x, start.y) or is_solid(start.x, start.y):
		return seen
	var queue := PackedInt32Array([start.y * width + start.x])
	seen[queue[0]] = 1
	var total: int = width * height
	var head: int = 0
	while head < queue.size():
		var i: int = queue[head]
		head += 1
		var x: int = i % width
		if x + 1 < width and seen[i + 1] == 0 and cells[i + 1] != SOLID:
			seen[i + 1] = 1
			queue.append(i + 1)
		if x > 0 and seen[i - 1] == 0 and cells[i - 1] != SOLID:
			seen[i - 1] = 1
			queue.append(i - 1)
		if i + width < total and seen[i + width] == 0 and cells[i + width] != SOLID:
			seen[i + width] = 1
			queue.append(i + width)
		if i >= width and seen[i - width] == 0 and cells[i - width] != SOLID:
			seen[i - width] = 1
			queue.append(i - width)
	return seen


## Roche tenant aux bords de la grille : 1 par cellule.
func anchored() -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(width * height)
	var w: int = width
	var total: int = w * height
	var queue := PackedInt32Array()
	for y: int in height:
		for x: int in ([0, w - 1] if y > 0 and y < height - 1 else range(w)):
			if cells[y * w + x] == SOLID:
				seen[y * w + x] = 1
				queue.append(y * w + x)
	var head: int = 0
	while head < queue.size():
		var i: int = queue[head]
		head += 1
		var cx: int = i % w
		if cx + 1 < w and seen[i + 1] == 0 and cells[i + 1] == SOLID:
			seen[i + 1] = 1
			queue.append(i + 1)
		if cx > 0 and seen[i - 1] == 0 and cells[i - 1] == SOLID:
			seen[i - 1] = 1
			queue.append(i - 1)
		if i + w < total and seen[i + w] == 0 and cells[i + w] == SOLID:
			seen[i + w] = 1
			queue.append(i + w)
		if i >= w and seen[i - w] == 0 and cells[i - w] == SOLID:
			seen[i - w] = 1
			queue.append(i - w)
	return seen


# --- Surfaces -------------------------------------------------------------------------

## Hauteur libre (en cellules) au-dessus de la cellule (x, y) incluse, jusqu'au premier solide.
func headroom(x: int, y: int, cap: int = 64) -> int:
	var n: int = 0
	while n < cap and y - n >= -1 and not is_solid(x, y - n):
		n += 1
	return n


## Le corps du héros (12 × 28 px, pieds au centre bas) tient-il debout avec les pieds en `feet` ?
func body_clear(feet: Vector2, half_w: float = 6.0, h: float = 28.0) -> bool:
	return not box_hits_solid(Rect2(feet.x - half_w, feet.y - h, half_w * 2.0, h))


func box_hits_solid(r: Rect2) -> bool:
	var a := to_cell(r.position + Vector2(0.01, 0.01))
	var b := to_cell(r.end - Vector2(0.01, 0.01))
	for y: int in range(a.y, b.y + 1):
		for x: int in range(a.x, b.x + 1):
			if is_solid(x, y):
				return true
	return false


## Cellules où l'on peut se tenir : dessus d'une cellule de sol, avec un corps libre au-dessus.
## Renvoie des positions de pieds (px) : au centre de la cellule, ou décalées de 3 px quand le
## corps (12 px, plus large qu'une cellule) touche un mur voisin — on tient sur un bord en
## débordant, comme dans le jeu.
func standing_spots() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for y: int in range(1, height):
		var row: int = y * width
		for x: int in width:
			var c: int = cells[row + x]
			var up: int = cells[row - width + x]
			if (c == SOLID or c == ONE_WAY) and up != SOLID and up != ONE_WAY:
				for dx: float in [0.0, -3.0, 3.0]:
					var feet := origin + Vector2(x * CELL + CELL * 0.5 + dx, y * CELL)
					if body_clear(feet):
						out.append(feet)
						break
	return out
