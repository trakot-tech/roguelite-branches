class_name OrganicaGridLayout
extends RefCounted
## Plan de cellules indépendant du terrain, de la sauvegarde et du réseau.
## Seuls les tronçons explicites de "links[*].path" donnent des bords ouverts.
## Deux cases voisines sans lien ne créent pas un passage.

const CELL_SIZE := Vector2i(512, 208)
const MAX_SPAN := 12
const MAX_NODES := 32
const PRIMARY_BUDGET := 4096
const RETRY_BUDGET := 8192
const SINGLE_ATTEMPTS := 3
const MAX_ATTEMPTS := 5
const HALL_CELL := Vector2i.ZERO
const DIRECTIONS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]

var _adj: Array[Array] = []
var _rooms: Array[Dictionary] = []
var _links: Array[Dictionary] = []
var _occupied: Dictionary = {}
var _footprints: Array[Array] = []
var _rng := RandomNumberGenerator.new()
var _left: int
var _can_double: bool
var _entry: int
var _logical_count: int
var _bounds: Rect2i


static func place(plan: Dictionary, run_seed: int, primary_budget: int = PRIMARY_BUDGET) -> Dictionary:
	var solver := OrganicaGridLayout.new()
	var issue := solver._prepare(plan, run_seed)
	if not issue.is_empty():
		return {"ok": false, "error": issue}
	# A fresh, seed-derived attempt only varies the placement, never the original room or link data.
	for attempt: int in range(MAX_ATTEMPTS):
		var budget := clampi(primary_budget, 0, RETRY_BUDGET) if attempt == 0 else RETRY_BUDGET
		if solver._try_place(run_seed, attempt, budget):
			return solver._result(attempt)
	return {"ok": false, "error": "Aucun placement trouvé dans %d×%d après %d variantes bornées." % [MAX_SPAN, MAX_SPAN, MAX_ATTEMPTS]}


func _prepare(plan: Dictionary, run_seed: int) -> String:
	var raw_rooms: Variant = plan.get("rooms")
	var raw_links: Variant = plan.get("links")
	if not raw_rooms is Array or not raw_links is Array or raw_rooms.is_empty() or raw_rooms.size() > MAX_NODES or raw_links.size() > MAX_NODES * 4:
		return "Liste de salles ou de liens invalide."
	_logical_count = raw_rooms.size()
	var entry: Variant = plan.get("entry")
	var exit_room: Variant = plan.get("exit")
	if not _is_room(entry) or not _is_room(exit_room) or entry == exit_room:
		return "Hall ou sortie invalide."
	_entry = entry
	for id: int in range(_logical_count):
		if not raw_rooms[id] is Dictionary:
			return "Salle %d invalide." % id
		_rooms.append({"id": id, "corridor": false})
		_adj.append([])
	var arteries: Array[int] = []
	var detours: Array[int] = []
	var pairs: Dictionary = {}
	for index: int in range(raw_links.size()):
		var raw: Variant = raw_links[index]
		if not raw is Dictionary:
			return "Lien %d invalide." % index
		var a: Variant = raw.get("from")
		var b: Variant = raw.get("to")
		var raw_kind: Variant = raw.get("kind")
		if not _is_room(a) or not _is_room(b) or a == b or not (raw_kind is String or raw_kind is StringName):
			return "Extrémités ou nature invalides pour le lien %d." % index
		var pair := Vector2i(mini(a, b), maxi(a, b))
		if pairs.has(pair):
			return "Lien répété entre les salles %d et %d." % [a, b]
		pairs[pair] = true
		var kind := StringName(raw_kind)
		match kind:
			&"artery": arteries.append(index)
			&"detour": detours.append(index)
			&"shortcut", &"valve", &"exit": pass
			_: return "Nature de lien inconnue : %s." % kind
		var preserved: Dictionary = raw.duplicate(true)
		preserved["corridor_id"] = -1
		preserved["path"] = []
		_links.append(preserved)

	# Admettre les artères d'abord. Lorsqu'un nouveau lien referme un trajet
	# de parité paire, remplacer cette seule arête par deux bords et une case neutre.
	# La composante reste bipartie, et dans le triangle d'Organica c'est un détour.
	arteries.append_array(detours)
	for index: int in arteries:
		var link := _links[index]
		var a: int = link["from"]
		var b: int = link["to"]
		if _parity(a)[b] == 0:
			var id := _rooms.size()
			if id == MAX_NODES:
				return "Trop de cases de couloir pour la limite de %d nœuds." % MAX_NODES
			_rooms.append({"id": id, "corridor": true, "source_link": index,
				"seed": _derived_seed(run_seed, index, 923521), "has_encounter": false, "has_reward": false})
			_adj.append([])
			_link(a, id)
			_link(id, b)
			link["corridor_id"] = id
		else:
			_link(a, b)
	if _parity(_entry).has(-1):
		return "Le hall ne rejoint pas toutes les salles par des bords ordinaires."
	for id: int in range(_adj.size()):
		if _adj[id].size() > (4 if id == _entry or id >= _logical_count else 6):
			return "Trop de bords nécessaires à la salle %d." % id
	return ""


func _is_room(value: Variant) -> bool:
	return value is int and value >= 0 and value < _logical_count


func _link(a: int, b: int) -> void:
	_adj[a].append(b)
	_adj[b].append(a)


func _parity(start: int) -> PackedInt32Array:
	var colors := PackedInt32Array()
	colors.resize(_adj.size())
	colors.fill(-1)
	colors[start] = 0
	var pending: Array[int] = [start]
	while not pending.is_empty():
		var a: int = pending.pop_back()
		for b: int in _adj[a]:
			if colors[b] == -1:
				colors[b] = 1 - colors[a]
				pending.append(b)
	return colors


static func _derived_seed(run_seed: int, index: int, salt: int) -> int:
	const MODULUS := 2147483629
	return posmod(posmod(run_seed, MODULUS) * 16777619 + (index + 1) * 486187739 + salt, MODULUS)


func _try_place(run_seed: int, attempt: int, budget: int) -> bool:
	if budget == 0:
		return false
	_rng.seed = _derived_seed(run_seed, attempt, 1103515245)
	_can_double = attempt >= SINGLE_ATTEMPTS
	_left = budget
	_occupied.clear()
	_footprints.clear()
	for neighbors: Array in _adj:
		if not _can_double and neighbors.size() > 4:
			return false
		_footprints.append([])
	_footprints[_entry] = [HALL_CELL]
	_occupied[HALL_CELL] = true
	return _search(1, Rect2i(HALL_CELL, Vector2i.ONE))


func _search(placed: int, bounds: Rect2i) -> bool:
	if placed == _adj.size():
		_bounds = bounds
		return true
	if _left <= 0:
		return false
	_left -= 1
	var room := -1
	var best: Array[Array] = []
	for id: int in range(_adj.size()):
		if not _footprints[id].is_empty():
			continue
		var pivot := -1
		for neighbor: int in _adj[id]:
			if not _footprints[neighbor].is_empty():
				pivot = neighbor
				break
		if pivot < 0:
			continue
		var options := _options(id, pivot, bounds)
		if options.is_empty():
			return false
		if room < 0 or options.size() < best.size() or (options.size() == best.size() and _adj[id].size() > _adj[room].size()):
			room = id
			best = options
	if room < 0:
		return false

	# Une tentative de repli essaie encore les salles d'une case avant les dominos.
	var singles: Array[Array] = []
	var doubles: Array[Array] = []
	for option: Array in best:
		if option.size() == 1:
			singles.append(option)
		else:
			doubles.append(option)
	_shuffle(singles)
	_shuffle(doubles)
	singles.append_array(doubles)
	for option: Array in singles:
		var next := bounds
		_footprints[room] = option
		for cell: Vector2i in option:
			_occupied[cell] = true
			next = _include(next, cell)
		if _search(placed + 1, next):
			return true
		for cell: Vector2i in option:
			_occupied.erase(cell)
		_footprints[room] = []
		if _left <= 0:
			break
	return false


func _options(id: int, pivot: int, bounds: Rect2i) -> Array[Array]:
	var options: Array[Array] = []
	for neighbor_cell: Vector2i in _footprints[pivot]:
		for direction: Vector2i in DIRECTIONS:
			var a := neighbor_cell + direction
			if _occupied.has(a):
				continue
			if _adj[id].size() <= 4:
				_add_option(id, [a], bounds, options)
			if not _can_double or id >= _logical_count:
				continue
			for axis: Vector2i in DIRECTIONS:
				var b := a + axis
				if _occupied.has(b):
					continue
				# Stable key even if two neighbors expose the same domino.
				var sorted := [a, b] if a < b else [b, a]
				_add_option(id, sorted, bounds, options)
	return options


func _add_option(id: int, cells: Array, bounds: Rect2i, out: Array[Array]) -> void:
	if out.has(cells):
		return
	var candidate := bounds
	for cell: Vector2i in cells:
		candidate = _include(candidate, cell)
	if candidate.size.x > MAX_SPAN or candidate.size.y > MAX_SPAN:
		return
	for neighbor: int in _adj[id]:
		var other := _footprints[neighbor]
		if not other.is_empty() and _boundary(cells, other).is_empty():
			return
	out.append(cells)


func _shuffle(options: Array[Array]) -> void:
	for i: int in range(options.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var temp := options[i]
		options[i] = options[j]
		options[j] = temp


static func _include(bounds: Rect2i, cell: Vector2i) -> Rect2i:
	var low := bounds.position.min(cell)
	var high := bounds.end.max(cell + Vector2i.ONE)
	return Rect2i(low, high - low)


static func _boundary(from_cells: Array, to_cells: Array) -> Array[Vector2i]:
	for a: Vector2i in from_cells:
		for b: Vector2i in to_cells:
			if absi(a.x - b.x) + absi(a.y - b.y) == 1:
				return [a, b]
	return []


func _result(attempt: int) -> Dictionary:
	for id: int in range(_rooms.size()):
		var cells: Array[Vector2i] = []
		cells.assign(_footprints[id])
		_rooms[id]["cells"] = cells
	for link: Dictionary in _links:
		if StringName(link["kind"]) not in [&"artery", &"detour"]:
			var portal: Array[Vector2i] = []
			link["path"] = portal
			continue
		var a := _footprints[link["from"]]
		var b := _footprints[link["to"]]
		var corridor: int = link["corridor_id"]
		if corridor < 0:
			link["path"] = _boundary(a, b)
		else:
			var middle := _footprints[corridor]
			var first := _boundary(a, middle)
			var second := _boundary(middle, b)
			var path: Array[Vector2i] = [first[0], first[1], second[1]]
			link["path"] = path
	return {"ok": true, "rooms": _rooms, "links": _links, "bounds": _bounds, "attempt": attempt}
