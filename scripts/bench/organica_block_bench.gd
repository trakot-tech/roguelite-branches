extends Node2D
## Banc autonome. La grille, les acteurs et le registre vivent uniquement dans cette scène.

const ROOM_CELLS := Vector2i(64, 26)
const ROOM_PX := ROOM_CELLS * TerrainGrid.CELL
const SEEDS: Array[int] = [51803, 91827, 3833239174]
const FRAMES := 600
const WARMUP := 30
const REPORT_NAME := "organica_bloc.json"
const REPORT_PATH := "user://" + REPORT_NAME
const HERO_SCENE := preload("res://scenes/heroes/hero.tscn")
const DIRECTIONS: Array[Vector2i] = [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]

var _model: OrganicaState
var _block: Node2D
var _camera: Camera2D
var _hero: Hero
var _neighbors: Array[Array] = []
var _cells: Dictionary = {}
var _route: Array[int] = []
var _actors: Dictionary = {}
var _placement_budget: int
var _unplaced_detour: Array[int] = []


func run(seeds: Array[int] = SEEDS, frames: int = FRAMES, warmup: int = WARMUP) -> Dictionary:
	if seeds.is_empty() or frames < 1 or warmup < 0:
		return {"schema_version": 1, "error": "Paramètres de mesure invalides"}
	var cases: Array[Dictionary] = []
	var result := {
		"schema_version": 1,
		"platform": OS.get_name(),
		"godot": Engine.get_version_info()["string"],
		"display": DisplayServer.get_name(),
		"room_px": [ROOM_PX.x, ROOM_PX.y],
		"viewport_px": [get_viewport_rect().size.x, get_viewport_rect().size.y],
		"warmup_frames": warmup,
		"cases": cases,
	}
	for seed_value: int in seeds:
		for with_beasts: bool in [false, true]:
			var sample := await _measure(seed_value, with_beasts, frames, warmup)
			cases.append(sample)
			_clear_block()
			if sample.has("error"):
				result["error"] = sample["error"]
				return result
			await get_tree().process_frame
	return result


func _measure(seed_value: int, with_beasts: bool, frames: int, warmup: int) -> Dictionary:
	var memory_before := _memory_bytes()
	var started := Time.get_ticks_usec()
	var result := {"seed": seed_value, "with_beasts": with_beasts}
	var shape_count := _build(seed_value)
	if shape_count < 0:
		result["error"] = "Construction impossible pour la graine %d" % seed_value
		return result
	_move_probe(0.0, with_beasts)
	result["build_ms"] = (Time.get_ticks_usec() - started) / 1000.0
	var skin := _block.get_node("Terrain") as TerrainSkin
	var layout: Array[Array] = []
	for room_id: int in range(_cells.size()):
		var cell: Vector2i = _cells[room_id]
		layout.append([cell.x, cell.y])
	result["room_cells"] = layout
	result["unplaced_detour_link"] = _unplaced_detour.duplicate()
	result["room_count"] = _cells.size()
	result["grid_cells"] = skin.grid.cells.size()
	result["grid_size_cells"] = [skin.grid.width, skin.grid.height]
	result["collision_shapes_terrain"] = shape_count

	for frame: int in range(warmup + 1):
		await get_tree().process_frame
	result["tiles"] = (skin.solid_layer.get_used_cells().size()
		+ skin.cave_layer.get_used_cells().size() + skin.back_layer.get_used_cells().size())
	var memory_ready := _memory_bytes()
	var peak_memory := memory_ready
	var peak_nodes := _count_nodes(_block)
	var peak_beasts := 0
	var intervals := PackedFloat64Array()
	for frame: int in range(frames):
		var frame_started := Time.get_ticks_usec()
		var zone_changed := _move_probe(float(frame) / float(maxi(1, frames - 1)), with_beasts)
		await get_tree().process_frame
		intervals.append((Time.get_ticks_usec() - frame_started) / 1000.0)
		peak_memory = maxi(peak_memory, _memory_bytes())
		if zone_changed or frame == 0 or frame % 30 == 0 or frame == frames - 1:
			peak_nodes = maxi(peak_nodes, _count_nodes(_block))
			var beasts := 0
			for actors: Node2D in _actors.values():
				for child: Node in actors.get_children():
					if child is OrganicaBeast:
						beasts += 1
			peak_beasts = maxi(peak_beasts, beasts)

	var total := 0.0
	for interval: float in intervals:
		total += interval
	intervals.sort()
	result["frames"] = intervals.size()
	result["frame_mean_ms"] = total / float(intervals.size())
	result["frame_p95_ms"] = intervals[ceili(0.95 * intervals.size()) - 1]
	result["nodes_peak_sampled"] = peak_nodes
	result["beasts_peak_sampled"] = peak_beasts
	result["static_memory_before_bytes"] = memory_before if memory_before > 0 else null
	result["static_memory_ready_bytes"] = memory_ready if memory_ready > 0 else null
	result["static_memory_peak_bytes"] = peak_memory if peak_memory > 0 else null
	return result


func _build(seed_value: int) -> int:
	_model = OrganicaState.begin(seed_value)
	if _model == null:
		return -1
	var plan := OrganicaLayout.generate(seed_value)
	var room_count: int = plan["rooms"].size()
	for room_id: int in range(room_count):
		_neighbors.append([])
	var has_detour := false
	for link: Dictionary in plan["links"]:
		if link["kind"] in [&"artery", &"detour"]:
			var source: int = link["from"]
			var target: int = link["to"]
			# Le détour et l'artère forment un triangle, impossible sur trois cases.
			if link["kind"] == &"detour":
				if has_detour:
					_unplaced_detour = [source, target]
					continue
				has_detour = true
			_neighbors[source].append(target)
			_neighbors[target].append(source)

	var entry: int = plan["entry"]
	var order: Array[int] = [entry]
	var cursor := 0
	while cursor < order.size():
		for neighbor: int in _neighbors[order[cursor]]:
			if neighbor not in order:
				order.append(neighbor)
		cursor += 1
	var seen: Dictionary = {}
	seen[entry] = true
	_walk(entry, seen, _route)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var directions: Array[Array] = []
	for room_id: int in range(room_count):
		var shuffled := DIRECTIONS.duplicate()
		for index: int in range(shuffled.size() - 1, 0, -1):
			var other := rng.randi_range(0, index)
			var direction: Vector2i = shuffled[index]
			shuffled[index] = shuffled[other]
			shuffled[other] = direction
		directions.append(shuffled)
	_cells[entry] = Vector2i.ZERO
	_placement_budget = 50000
	if order.size() != room_count or not _place_rooms(order, directions, 1, {Vector2i.ZERO: true}):
		return -1

	var bounds := Rect2i(Vector2i.ZERO, Vector2i.ONE)
	for cell: Vector2i in _cells.values():
		bounds = bounds.expand(cell).expand(cell + Vector2i.ONE)
	var dimensions := bounds.size * ROOM_CELLS
	var grid := TerrainGrid.new(dimensions.x, dimensions.y, TerrainGrid.AIR)
	grid.origin = Vector2(bounds.position * ROOM_PX)
	grid.back.fill(TerrainGrid.BACK_SKY)
	for room_id: int in range(room_count):
		var source: TerrainGrid = _model.room_definition(room_id)["terrain"]
		if Vector2i(source.width, source.height) != ROOM_CELLS:
			return -1
		grid.style = source.style
		var cell: Vector2i = _cells[room_id]
		var offset := (cell - bounds.position) * ROOM_CELLS
		for y: int in range(source.height):
			for x: int in range(source.width):
				var from := y * source.width + x
				var to := (offset.y + y) * grid.width + offset.x + x
				grid.cells[to] = source.cells[from]
				grid.back[to] = source.back[from]
				grid.mat[to] = source.mat[from]
				grid.supports[to] = source.supports[from]

	_block = Node2D.new()
	add_child(_block)
	_camera = Camera2D.new()
	_block.add_child(_camera)
	_camera.make_current()
	var skin := TerrainSkin.new()
	skin.name = "Terrain"
	_block.add_child(skin)
	skin.build(grid)
	var backdrop := SectorDecor.make_backdrop(SectorDecor.place_for(&"organica"), _camera)
	if backdrop != null:
		skin.use_painted_backdrop(backdrop)

	var solids := grid.merged_rects(TerrainGrid.SOLID)
	var platforms := grid.one_way_rects()
	for rect: Rect2 in solids:
		OrganicaHostRoomBench.add_test_solid(_block, rect, false)
	for rect: Rect2 in platforms:
		OrganicaHostRoomBench.add_test_solid(_block, rect, true)
	_hero = HERO_SCENE.instantiate() as Hero
	_hero.use_device_input = false
	_block.add_child(_hero)
	_hero.set_physics_process(false)
	_hero.health.grant_invulnerability(INF)
	return solids.size() + platforms.size()


func _walk(room_id: int, seen: Dictionary, route: Array[int]) -> void:
	route.append(room_id)
	for neighbor: int in _neighbors[room_id]:
		if not seen.has(neighbor):
			seen[neighbor] = true
			_walk(neighbor, seen, route)
			route.append(room_id)


func _place_rooms(order: Array[int], directions: Array[Array], index: int, used: Dictionary) -> bool:
	if index == order.size():
		return true
	_placement_budget -= 1
	if _placement_budget <= 0:
		return false
	var room_id := order[index]
	var anchors: Array[Vector2i] = []
	for neighbor: int in _neighbors[room_id]:
		if _cells.has(neighbor):
			anchors.append(_cells[neighbor])
	for direction: Vector2i in directions[room_id]:
		var cell := anchors[0] + direction
		if used.has(cell):
			continue
		if not anchors.all(func(anchor: Vector2i) -> bool: return (anchor - cell) in DIRECTIONS):
			continue
		_cells[room_id] = cell
		used[cell] = true
		if _place_rooms(order, directions, index + 1, used):
			return true
		used.erase(cell)
		_cells.erase(room_id)
	return false


func _move_probe(progress: float, with_beasts: bool) -> bool:
	var segment := progress * float(_route.size() - 1)
	var start := floori(segment)
	var finish := mini(start + 1, _route.size() - 1)
	var current_room := _route[roundi(segment)]
	var from := _room_origin(_route[start]) + Vector2(256, 160)
	var to := _room_origin(_route[finish]) + Vector2(256, 160)
	_hero.position = from.lerp(to, segment - start)
	_camera.position = _hero.position - Vector2(0, 56)
	if not with_beasts:
		return false
	var wanted: Array = _neighbors[current_room].duplicate()
	wanted.append(current_room)
	var changed := false
	for room_id: int in _actors.keys():
		if room_id not in wanted:
			var actors: Node2D = _actors[room_id]
			_block.remove_child(actors)
			actors.queue_free()
			_actors.erase(room_id)
			changed = true
	for room_id: int in wanted:
		if _actors.has(room_id):
			continue
		var actors := Node2D.new()
		actors.position = _room_origin(room_id)
		_block.add_child(actors)
		_actors[room_id] = actors
		for beast: OrganicaBeast in OrganicaRoomSpawner.spawn_room(_model, room_id, actors):
			# La caméra passe vite. Les bêtes doivent pouvoir agir avant le prochain changement de zone.
			beast.grace = 0.0
		changed = true
	return changed


func _room_origin(room_id: int) -> Vector2:
	var cell: Vector2i = _cells[room_id]
	return Vector2(cell * ROOM_PX)


func _clear_block() -> void:
	if _block != null:
		remove_child(_block)
		_block.queue_free()
		_block = null
	_model = null
	_actors.clear()
	_cells.clear()
	_neighbors.clear()
	_route.clear()
	_unplaced_detour.clear()


static func _count_nodes(node: Node) -> int:
	var count := 1
	for child: Node in node.get_children():
		count += _count_nodes(child)
	return count


static func _memory_bytes() -> int:
	return int(Performance.get_monitor(Performance.MEMORY_STATIC))


static func write_report(result: Dictionary, path: String = REPORT_PATH) -> Error:
	var output := FileAccess.open(path, FileAccess.WRITE)
	if output == null:
		return FileAccess.get_open_error()
	output.store_string(JSON.stringify(result, "\t") + "\n")
	output.flush()
	var error := output.get_error()
	output.close()
	return error


func launch() -> void:
	var result := await run()
	var error := write_report(result)
	var success := error == OK and not result.has("error")
	if success:
		print("Banc Organica : ", REPORT_PATH)
	else:
		push_error("Banc Organica : %s (écriture %s)" % [result.get("error", ""), error_string(error)])
	if not OS.has_feature("web"):
		get_tree().quit(0 if success else 1)
		return
	var button := Button.new()
	button.position = Vector2(16, 16)
	button.text = "Télécharger le rapport Organica" if success else "Échec du banc Organica"
	button.disabled = not success
	if success:
		button.pressed.connect(func() -> void:
			JavaScriptBridge.download_buffer(FileAccess.get_file_as_bytes(REPORT_PATH), REPORT_NAME, "application/json"))
	add_child(button)
