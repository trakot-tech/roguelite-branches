class_name OrganicaGridTerrain
extends RefCounted
## Collisions locales 64×26 de l'essai Organica. Le flux de zones décide quelles cases instancier ;
## l'index ne stocke aucune grille. Dans le monde : origine de case = case * (512, 208).
## Les seuls raccords sont les tronçons ordinaires déclarés et l'intérieur d'une salle à deux cases.

const COLS := 64
const ROWS := 26
const FLOOR_ROW := 20
const SIDE_TOP_ROW := 14
const SHAFT_LEFT := 27
const SHAFT_RIGHT := 37 # exclu
const SAFE_FEET := Vector2(192, 160)
## Le tablier supérieur reste une traversée reliée aux deux massifs.
const UPPER_PLATFORMS: Array[int] = [FLOOR_ROW]
const LOWER_TERRACES: Array[Vector3i] = [
	Vector3i(3, 33, 39),    # haut : saillie droite, épaisseur de deux dalles
	Vector3i(9, 25, 31),    # milieu : saillie gauche, épaisseur de deux dalles
	Vector3i(15, 33, 39),   # bas : dalle épaisse à sa racine, plafond libre sous le nez
]


## Compile une seule fois les bords réciproques. Une projection mal typée ou incohérente ne creuse rien.
## Résultat : {ok: true, openings: {Vector2i: Dictionary[direction -> bool]}, owners: {Vector2i: id}, seams: Array}.
static func compile(layout: Dictionary) -> Dictionary:
	if layout.get("ok") != true or not layout.get("rooms") is Array or not layout.get("links") is Array:
		return {}
	var by_room: Dictionary = {}
	var owners: Dictionary = {}
	var openings: Dictionary = {}
	var seams: Array[Dictionary] = []
	for room: Variant in layout["rooms"]:
		if not room is Dictionary or not room.get("id") is int or by_room.has(room["id"]) or not room.get("cells") is Array:
			return {}
		var cells: Array = room["cells"]
		if cells.is_empty() or cells.size() > 2:
			return {}
		for cell: Variant in cells:
			if not cell is Vector2i or owners.has(cell):
				return {}
			owners[cell] = room["id"]
			openings[cell] = {}
		by_room[room["id"]] = room
		if cells.size() == 2 and not _join(cells[0], cells[1], &"internal", -1, openings, seams):
			return {}
	if owners.is_empty():
		return {}
	for index: int in layout["links"].size():
		var link: Variant = layout["links"][index]
		if not link is Dictionary or not link.get("path") is Array:
			return {}
		var kind: StringName = link.get("kind", &"")
		var path: Array = link["path"]
		if kind in [&"shortcut", &"valve", &"exit"]:
			if not path.is_empty():
				return {}
			continue # portails uniquement : aucune ouverture physique
		if kind not in [&"artery", &"detour"] or path.size() not in [2, 3]:
			return {}
		for cell: Variant in path:
			if not cell is Vector2i or not owners.has(cell):
				return {}
		if owners[path.front()] != link.get("from") or owners[path.back()] != link.get("to"):
			return {}
		var corridor: Variant = link.get("corridor_id", -1)
		if path.size() == 3:
			if owners[path[1]] != corridor or not by_room.get(corridor, {}).get("corridor", false):
				return {}
		elif corridor != -1:
			return {}
		for i: int in range(path.size() - 1):
			if not _join(path[i], path[i + 1], kind, index, openings, seams):
				return {}
	return {"ok": true, "openings": openings, "owners": owners, "seams": seams}


static func _join(a: Vector2i, b: Vector2i, kind: StringName, link: int, openings: Dictionary, seams: Array[Dictionary]) -> bool:
	var d := b - a
	if d not in OrganicaGridLayout.DIRECTIONS or openings[a].has(d) or openings[b].has(-d):
		return false
	openings[a][d] = true
	openings[b][-d] = true
	seams.append({"a": a, "b": b, "kind": kind, "link": link})
	return true


## Terrain à origine zéro, prêt pour colliders attachés au Node2D de cette case, pas au monde entier.
## Ne pas réutiliser une grille mutée (contraction) : la variante est appliquée avant les raccords.
static func cell_grid(index: Dictionary, cell: Vector2i, variant: int) -> TerrainGrid:
	if index.get("ok") != true or not index.get("openings", {}).has(cell) or variant < 0 or variant > 3:
		return null
	var edges: Dictionary = index["openings"][cell]
	var grid := OrganicaTerrain._carve(variant)
	if edges.has(Vector2i.LEFT):
		_fill(grid, 0, SIDE_TOP_ROW, 8, FLOOR_ROW, TerrainGrid.AIR)
	if edges.has(Vector2i.RIGHT):
		_fill(grid, COLS - 8, SIDE_TOP_ROW, COLS, FLOOR_ROW, TerrainGrid.AIR)
	if edges.has(Vector2i.UP):
		_fill(grid, SHAFT_LEFT, 0, SHAFT_RIGHT, FLOOR_ROW, TerrainGrid.AIR)
		# Deux nervures de roche pendent de la voûte, jusqu'à y=128 :
		# dégagement de 32 px au-dessus du sol de la salle (corps 28 px).
		_fill(grid, 25, 0, SHAFT_LEFT, 16, TerrainGrid.SOLID)
		_fill(grid, SHAFT_RIGHT, 0, 39, 16, TerrainGrid.SOLID)
		for ledge: Vector3i in LOWER_TERRACES:
			var row_count := 1 if ledge.x == 15 else 2
			_fill(grid, ledge.y, ledge.x, ledge.z, ledge.x + row_count, TerrainGrid.SOLID)
		# L'axe x=256 demeure ouvert entre les nez : descente sans coincement.
	if edges.has(Vector2i.DOWN):
		_fill(grid, SHAFT_LEFT, FLOOR_ROW, SHAFT_RIGHT, ROWS, TerrainGrid.AIR)
		_fill(grid, SHAFT_LEFT, FLOOR_ROW, SHAFT_RIGHT, FLOOR_ROW + 1, TerrainGrid.ONE_WAY)
		# Corniche du haut, sculptée dans le massif de gauche ; ne ferme pas la tranche de jonction.
		_fill(grid, SHAFT_LEFT, 24, 31, 25, TerrainGrid.SOLID)
	return grid


static func cell_origin(cell: Vector2i) -> Vector2:
	return Vector2(cell * OrganicaGridLayout.CELL_SIZE)


static func safe_feet() -> Vector2:
	return SAFE_FEET


static func _fill(grid: TerrainGrid, left: int, top: int, right: int, bottom: int, value: int) -> void:
	for y: int in range(top, bottom):
		for x: int in range(left, right):
			grid.set_cell(x, y, value)
