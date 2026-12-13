class_name OrganicaBlockStream
extends RefCounted
## Pure streaming policy. Only explicit lot-3 physical paths select neighbors.
const CELL_SIZE := OrganicaGridLayout.CELL_SIZE
const INVALID_CELL := Vector2i(1 << 29, 1 << 29)

var _cells: Dictionary = {}
var _owners: Dictionary = {}
var _neighbors: Dictionary = {}
var _resident: Array[int] = []
var _memory: Dictionary = {}
var _focus := -1

func setup(grid: Dictionary) -> bool:
	_cells.clear()
	_owners.clear()
	_neighbors.clear()
	_resident.clear()
	_memory.clear()
	_focus = -1
	if grid.get("ok", false) != true or not grid.get("rooms") is Array or not grid.get("links") is Array:
		return false
	var cells: Dictionary = {}
	var owners: Dictionary = {}
	var neighbors: Dictionary = {}
	for room: Variant in grid["rooms"]:
		if not room is Dictionary or not room.get("id") is int or not room.get("cells") is Array:
			return false
		var id: int = room["id"]
		if id < 0 or cells.has(id) or room["cells"].is_empty() or room["cells"].size() > 2:
			return false
		var footprint: Array[Vector2i] = []
		for value: Variant in room["cells"]:
			if not value is Vector2i or owners.has(value) or absi(value.x) > OrganicaGridLayout.MAX_SPAN or absi(value.y) > OrganicaGridLayout.MAX_SPAN:
				return false
			owners[value] = id
			footprint.append(value)
		if footprint.size() == 2 and not _touch(footprint[0], footprint[1]):
			return false
		cells[id] = footprint
		neighbors[id] = []
	if cells.is_empty():
		return false
	for link: Variant in grid["links"]:
		if not link is Dictionary or not link.get("path") is Array:
			return false
		var kind := StringName(str(link.get("kind", "")))
		var path: Array = link["path"]
		if kind not in [&"artery", &"detour"]:
			if kind not in [&"shortcut", &"valve", &"exit"] or not path.is_empty():
				return false
			continue
		if path.size() not in [2, 3]:
			return false
		for i: int in range(path.size()):
			if not path[i] is Vector2i or not owners.has(path[i]):
				return false
			if i > 0:
				if not _touch(path[i - 1], path[i]):
					return false
				var a: int = owners[path[i - 1]]
				var b: int = owners[path[i]]
				if a == b:
					return false
				if b not in neighbors[a]:
					neighbors[a].append(b)
					neighbors[b].append(a)
		if owners[path.front()] != link.get("from") or owners[path.back()] != link.get("to"):
			return false
		if path.size() == 3 and owners[path[1]] != link.get("corridor_id"):
			return false
	_cells = cells
	_owners = owners
	_neighbors = neighbors
	return true

static func _touch(a: Vector2i, b: Vector2i) -> bool:
	var gap := (a - b).abs()
	return gap.x + gap.y == 1

func cell(id: int) -> Vector2i:
	return _cells[id][0] if _cells.has(id) else INVALID_CELL

func footprint(id: int) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	if _cells.has(id):
		result.assign(_cells[id])
	return result

func origin(id: int) -> Vector2:
	return Vector2(cell(id) * CELL_SIZE) if _cells.has(id) else Vector2.INF

func room_at(feet: Vector2) -> int:
	if not feet.is_finite() or absf(feet.x) > (OrganicaGridLayout.MAX_SPAN + 1) * CELL_SIZE.x or absf(feet.y) > (OrganicaGridLayout.MAX_SPAN + 1) * CELL_SIZE.y:
		return -1
	var at := Vector2i(floori(feet.x / float(CELL_SIZE.x)), floori(feet.y / float(CELL_SIZE.y)))
	return int(_owners.get(at, -1))

func update_focus(id: int) -> Dictionary:
	var added: Array[int] = []
	var removed: Array[int] = []
	if not _cells.has(id):
		return {"added": added, "removed": removed}
	var desired := zone_for(id)
	for candidate: int in desired:
		if candidate not in _resident:
			added.append(candidate)
	for candidate: int in _resident:
		if candidate not in desired:
			removed.append(candidate)
	_resident = desired
	_focus = id
	return {"added": added, "removed": removed}

func zone_for(id: int) -> Array[int]:
	var desired: Array[int] = []
	if _cells.has(id):
		desired.append(id)
		desired.append_array(_neighbors[id])
		desired.sort()
	return desired


func active_ids() -> Array[int]:
	return _resident.duplicate()

func focus() -> int:
	return _focus

func remember(id: int, state: Dictionary) -> void:
	if _cells.has(id):
		_memory[id] = state.duplicate(true)

func recalled(id: int) -> Dictionary:
	return (_memory.get(id, {}) as Dictionary).duplicate(true)
