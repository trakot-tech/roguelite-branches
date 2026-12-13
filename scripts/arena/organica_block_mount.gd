class_name OrganicaBlockMount
extends Node2D
## Resident cells and beasts without changing the saved Organica model.

var stream := OrganicaBlockStream.new()
var layout: Dictionary = {}
var _geometry: Dictionary = {}
var model: OrganicaState
var _zones: Dictionary = {}
var seen_corridors: Dictionary = {}
var _remote := false
var _remote_seed: int
var _replica_variants: Dictionary = {}
var _barriers: Dictionary = {}
# Raw health exists here only across a technical pin replacement, never normal eviction.
var _replaced_hearts: Dictionary = {}

func setup(next_model: OrganicaState) -> bool:
	if next_model == null:
		return false
	layout = OrganicaGridLayout.place(OrganicaLayout.generate(next_model.run_seed()), next_model.run_seed())
	_geometry = OrganicaGridTerrain.compile(layout)
	if _geometry.is_empty() or not stream.setup(layout):
		return false
	model = next_model
	return true


func setup_replica(seed: int) -> bool:
	layout = OrganicaGridLayout.place(OrganicaLayout.generate(seed), seed)
	_geometry = OrganicaGridTerrain.compile(layout)
	_remote = not _geometry.is_empty() and stream.setup(layout)
	_remote_seed = seed
	return _remote


func mount_replica(spec: Dictionary) -> bool:
	if not _remote or spec.get("seed") != _remote_seed or not OrganicaBlockWire.verify(layout, spec):
		return false
	_replica_variants = spec["variants"]
	return show_room(spec["focus"])

func show_room(id: int) -> bool:
	if (model == null and not _remote) or stream.footprint(id).is_empty():
		return false
	stream.update_focus(id)
	if not _remote and layout["rooms"][id]["corridor"]:
		seen_corridors[id] = true
	# Retire only nodes outside the new zone. Retained cell nodes keep their identity.
	var desired := stream.active_ids()
	for old: int in _zones.keys():
		if old not in desired:
			_erase_zone(old)
	for resident: int in desired:
		# A contraction may replace a previously mounted variant.
		var def := model.room_definition(resident) if not _remote else {}
		var pin: String = str(def.get("room_terrain", {})) if not _remote else str(_replica_variants[resident])
		if _zones.has(resident) and _zones[resident]["pin"] != pin:
			_erase_zone(resident, true)
		if not _zones.has(resident):
			var variant := int(def.get("room_terrain", {}).get("passage", 0)) if not _remote else int(_replica_variants[resident])
			_load_zone(resident, variant, pin)
		# Preload neighbors without letting their actors start an offscreen fight.
		zone_actors(resident).process_mode = Node.PROCESS_MODE_INHERIT if resident == id else Node.PROCESS_MODE_DISABLED
	return true

func zone_ids() -> Array[int]:
	return stream.active_ids()

func zone_node(id: int) -> Node2D:
	return _zones[id]["node"] if _zones.has(id) else null

func primary_skin(id: int) -> TerrainSkin:
	return _zones[id]["skin"] if _zones.has(id) else null

func zone_actors(id: int) -> Node2D:
	return _zones[id]["actors"] if _zones.has(id) else null



## Résout un point debout dans la salle (sol ou plateforme à sens unique).
## La grille est la même que celle des collisions ; elle est disponible dès le
## montage, avant la synchronisation du PhysicsServer. Le pied nu seul ne suffit pas.
func recovery_foot(room: int, wanted: Vector2, avoid: Vector2 = Vector2.INF) -> Vector2:
	if not _zones.has(room) or not wanted.is_finite() or model == null:
		return Vector2.INF
	var def := model.room_definition(room)
	if def.is_empty():
		return Vector2.INF
	var zone := zone_actors(room)
	var hazards: Array[Vector2] = []
	for child: Node in zone.get_children():
		if child is Enemy and child.is_alive():
			hazards.append(child.global_position)
	var variant := int(def.get("room_terrain", {}).get("passage", 0))
	var best := Vector2.INF
	var best_d := INF
	for cell: Vector2i in stream.footprint(room):
		var grid := OrganicaGridTerrain.cell_grid(_geometry, cell, variant)
		if grid == null:
			continue
		var cell_at := OrganicaGridTerrain.cell_origin(cell)
		var aim := wanted - cell_at
		for row: int in range(4, grid.height):
			var y := float(row * 8) - 0.1
			for col: int in range(2, grid.width - 2):
				if grid.get_cell(col, row) not in [TerrainGrid.SOLID, TerrainGrid.ONE_WAY]:
					continue
				# Essaie exactement l’abscisse connue avant les centres de tuiles.
				for x: float in [clampf(aim.x, col * 8.0, col * 8.0 + 7.999), col * 8.0 + 4.0]:
					var world_foot := cell_at + Vector2(x, y)
					var distance := world_foot.distance_squared_to(wanted)
					if distance >= best_d or (avoid.is_finite() and world_foot.distance_squared_to(avoid) < 400):
						continue
					if not _recovery_clear(grid, x, row) or _recovery_threatened(world_foot, hazards):
						continue
					best = world_foot
					best_d = distance
	return best


static func _recovery_clear(grid: TerrainGrid, x: float, row: int) -> bool:
	var left := floori((x - 6.5) / 8.0)
	var right := floori((x + 6.5) / 8.0)
	for col: int in range(left, right + 1):
		if grid.get_cell(col, row) not in [TerrainGrid.SOLID, TerrainGrid.ONE_WAY]:
			return false
		for overhead: int in range(row - 4, row):
			if grid.get_cell(col, overhead) == TerrainGrid.SOLID:
				return false
	return true


static func _recovery_threatened(foot: Vector2, hazards: Array[Vector2]) -> bool:
	for danger: Vector2 in hazards:
		if absf(foot.x - danger.x) < 64.0 and absf(foot.y - danger.y) < 56.0:
			return true
	return false


func simulate_rooms(focus: int, partner: int) -> void:
	if _remote:
		return
	for id: int in _zones.keys():
		zone_actors(id).process_mode = Node.PROCESS_MODE_INHERIT if id in [focus, partner] else Node.PROCESS_MODE_DISABLED

## Murs provisoires uniquement dans les ouvertures qui débouchent hors
## fenêtre ou qui forceraient le déchargement du partenaire.
func set_frontier(focus: int, partner: int = -1, waiting: bool = false) -> void:
	var resident := stream.zone_for(focus)
	var needed: Dictionary = {}
	var owners: Dictionary = _geometry.get("owners", {})
	for seam: Dictionary in _geometry.get("seams", []):
		var a: Vector2i = seam["a"]
		var b: Vector2i = seam["b"]
		var ra: int = owners[a]
		var rb: int = owners[b]
		if ra == rb:
			continue
		var loaded_a := ra in resident
		var loaded_b := rb in resident
		if not loaded_a and not loaded_b:
			continue
		var lock_edge := loaded_a != loaded_b
		if not lock_edge and focus in [ra, rb]:
			var next := rb if ra == focus else ra
			lock_edge = waiting or (partner >= 0 and partner not in stream.zone_for(next))
		if lock_edge:
			var code := Vector4i(a.x, a.y, b.x, b.y)
			needed[code] = _edge_rect(a, b)
	for code: Vector4i in _barriers.keys():
		if not needed.has(code):
			var old: Node2D = _barriers[code]
			remove_child(old)
			old.queue_free()
			_barriers.erase(code)
	for code: Vector4i in needed:
		if not _barriers.has(code):
			_barriers[code] = _add_collision(self, needed[code], false)


static func _edge_rect(a: Vector2i, b: Vector2i) -> Rect2:
	var upper_left := Vector2(a.min(b) * OrganicaGridLayout.CELL_SIZE)
	if a.x != b.x:
		return Rect2(upper_left + Vector2(510, 112), Vector2(4, 48))
	return Rect2(upper_left + Vector2(216, 206), Vector2(80, 4))

## The arena supplies canonical occupants after movement/gate acceptance, while
## source rooms are still mounted. Never infer a departure from streaming focus.
func commit_heart_departures(previous_rooms: Array[int], occupied_rooms: Array[int]) -> bool:
	if not _authoritative_hearts():
		return false
	var changed := false
	var seen: Dictionary = {}
	for room: int in previous_rooms:
		if room in occupied_rooms or seen.has(room):
			continue
		seen[room] = true
		var heart := _living_heart(room)
		var replaced: Vector2i = _replaced_hearts.get(room, Vector2i.ZERO)
		_replaced_hearts.erase(room)
		if model.standing_heart(room) == &"":
			continue
		var sample := Vector2i(heart.health.hp, heart.health.max_hp) if heart != null else replaced
		if sample.x <= 0 or sample.y <= 0:
			continue
		var before := model.heart_hp(room, sample.y)
		if sample.x >= before:
			continue
		model.set_heart_wound(room, sample.x, sample.y)
		var after := model.heart_hp(room, sample.y)
		# A retained heart must show the exact same health as an evicted/reloaded one.
		if heart != null and sample.x != after:
			_set_live_heart_hp(heart, after)
		changed = changed or sample.x != after or before != after
	return changed


## A checkpoint inside an occupied room keeps exact active health, without healing.
func active_heart_hp(occupied_rooms: Array[int]) -> Dictionary:
	var raw: Dictionary = {}
	if not _authoritative_hearts():
		return raw
	for room: int in occupied_rooms:
		if model.standing_heart(room) == &"":
			continue
		var heart := _living_heart(room)
		if heart != null:
			raw[room] = heart.health.hp
		elif _replaced_hearts.has(room):
			raw[room] = (_replaced_hearts[room] as Vector2i).x
	return raw


## The caller validates the checkpoint version/seed. Validate all actors first
## so a failed restoration cannot leave a partially updated pair of rooms.
func restore_active_heart_hp(occupied_rooms: Array[int], raw: Dictionary) -> bool:
	if not _authoritative_hearts() or raw.size() > 2:
		return false
	var targets: Dictionary = {}
	for room: Variant in raw:
		if not room is int or room not in occupied_rooms or model.standing_heart(room) == &"":
			return false
		var heart := _living_heart(room)
		if heart == null or not raw[room] is int or raw[room] < 1 or raw[room] > heart.health.max_hp:
			return false
		targets[room] = heart
	for room: int in targets:
		_set_live_heart_hp(targets[room], raw[room])
	return true


## Transfer raw health only from a technical pin rebuild within the same visit.
func heart_hp_after_mount(room: int, heart: OrganicaHeart) -> void:
	if not _authoritative_hearts() or heart == null or not _replaced_hearts.has(room):
		return
	var prior: Vector2i = _replaced_hearts[room]
	_replaced_hearts.erase(room)
	if model.standing_heart(room) != &"" and heart.is_alive():
		_set_live_heart_hp(heart, clampi(prior.x, 1, heart.health.max_hp))


func _authoritative_hearts() -> bool:
	return not _remote and model != null


func _living_heart(room: int) -> OrganicaHeart:
	var zone := zone_actors(room)
	if zone != null:
		for child: Node in zone.get_children():
			if child is OrganicaHeart and child.is_alive():
				return child
	return null


static func _set_live_heart_hp(heart: OrganicaHeart, hp: int) -> void:
	heart.health.hp = hp
	heart.queue_redraw()


func clear() -> void:
	for wall: Node2D in _barriers.values():
		remove_child(wall)
		wall.queue_free()
	_barriers.clear()
	for id: int in _zones.keys():
		_erase_zone(id)
	_replaced_hearts.clear()
	model = null

func _erase_zone(id: int, replacing_pin: bool = false) -> void:
	var node: Node2D = _zones[id]["node"]
	if replacing_pin and _authoritative_hearts():
		var heart := _living_heart(id)
		if heart != null and model.standing_heart(id) != &"":
			_replaced_hearts[id] = Vector2i(heart.health.hp, heart.health.max_hp)
	else:
		_replaced_hearts.erase(id)
	# Beast wound hooks still run on detachment. Heart wounds are committed
	# only from canonical occupancy changes, never from node lifetime.
	remove_child(node)
	node.queue_free()
	_zones.erase(id)

func _load_zone(id: int, variant: int, pin: String) -> void:
	var node := Node2D.new()
	node.name = "Zone_%d" % id
	add_child(node)
	var main_skin: TerrainSkin
	for cell: Vector2i in stream.footprint(id):
		var source := OrganicaGridTerrain.cell_grid(_geometry, cell, variant)
		assert(source != null)
		var terrain := TerrainSkin.new()
		terrain.position = Vector2(cell * OrganicaGridLayout.CELL_SIZE)
		node.add_child(terrain)
		terrain.build(source)
		for rect: Rect2 in source.merged_rects(TerrainGrid.SOLID):
			_add_collision(terrain, rect, false)
		for rect: Rect2 in source.one_way_rects():
			_add_collision(terrain, rect, true)
		if main_skin == null:
			main_skin = terrain
	var beasts := Node2D.new()
	beasts.name = "Beasts"
	beasts.position = stream.origin(id)
	node.add_child(beasts)
	if not _remote:
		OrganicaRoomSpawner.spawn_room(model, id, beasts)
	_zones[id] = {"node": node, "skin": main_skin, "actors": beasts, "pin": pin}

static func _add_collision(parent: Node2D, rect: Rect2, one_way: bool) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.position = rect.get_center()
	body.collision_layer = Combat.PLATFORM_MASK if one_way else Combat.WORLD_MASK
	body.collision_mask = 0
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	var collider := CollisionShape2D.new()
	collider.shape = shape
	collider.one_way_collision = one_way
	body.add_child(collider)
	parent.add_child(body)
	return body
