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
			_erase_zone(resident)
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

func clear() -> void:
	for wall: Node2D in _barriers.values():
		remove_child(wall)
		wall.queue_free()
	_barriers.clear()
	for id: int in _zones.keys():
		_erase_zone(id)
	model = null

func _erase_zone(id: int) -> void:
	var node: Node2D = _zones[id]["node"]
	var prior := stream.recalled(id)
	for child: Node in zone_actors(id).get_children():
		if child is OrganicaHeart:
			if child.is_alive():
				prior["heart_hp"] = child.health.hp
			else:
				prior.erase("heart_hp")
	stream.remember(id, prior)
	# Detaching first fires the model's tree_exiting wound hooks before another spawn.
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
