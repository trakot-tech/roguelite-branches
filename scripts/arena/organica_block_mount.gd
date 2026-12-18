class_name OrganicaBlockMount
extends Node2D
## Resident cells and beasts without changing the saved Organica model.

const FLESH_PILOT = preload("res://scripts/visual/organica_membrane_pilot.gd")
const FLESH_PILOT_ROOM := 11
const FLESH_PILOT_WORLD_SEED := 51803
var _flesh_pilot_enabled := false
var _sprite_pilot_room := -1
## Terrain « chair vivante » de GPT de Bobby (CB-49 à 51) sur TOUTES les salles du bloc, solo, hôte, invité et
## navigateur : décision du joueur du 18/12 (« applique le truc de Bobby à tout Organica »). Visuel seulement :
## collisions, grille et caméra restent ceux de TerrainSkin. Les scènes de comparaison avant/après le coupent.
static var living_flesh_all := true

const CONTRACTION_DRAW = preload("res://scripts/visual/organica_contraction_ripple.gd")

var stream := OrganicaBlockStream.new()
var layout: Dictionary = {}
var _geometry: Dictionary = {}
var model: OrganicaState
var _zones: Dictionary = {}
# Enveloppe caméra : seules les cellules effectivement résidentes comptent.
var _camera_geometry_revision := 0
var _camera_geometry_cells: Array[Vector2i] = []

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
	var footprint_changed := false
	for old: int in _zones.keys():
		if old not in desired:
			_erase_zone(old)
			footprint_changed = true
	for resident: int in desired:
		var variant := _room_variant(resident)
		if not _zones.has(resident):
			_load_zone(resident, variant)
			footprint_changed = true
		elif _zones[resident]["variant"] != variant:
			_replace_terrain(resident, variant)
		# Preload neighbors without letting their actors start an offscreen fight.
		zone_actors(resident).process_mode = Node.PROCESS_MODE_INHERIT if resident == id else Node.PROCESS_MODE_DISABLED
	if footprint_changed:
		_refresh_camera_geometry()
	return true


func camera_geometry_revision() -> int:
	return _camera_geometry_revision


## Vue empruntée, à ne pas modifier. Remplacée seulement à la prochaine
## création/éviction ; une variante dans la même case ne change pas l’enveloppe.
func camera_geometry_cells() -> Array[Vector2i]:
	return _camera_geometry_cells


func _refresh_camera_geometry() -> void:
	var visible_cells: Array[Vector2i] = []
	for room: int in _zones:
		if is_instance_valid(zone_node(room)):
			visible_cells.append_array(stream.footprint(room))
	visible_cells.sort()
	if visible_cells != _camera_geometry_cells:
		_camera_geometry_cells = visible_cells
		_camera_geometry_revision += 1


func _room_variant(room: int) -> int:
	if _remote:
		return int(_replica_variants[room])
	return int(model.room_definition(room).get("room_terrain", {}).get("passage", 0))


## Call while the candidate model is staged, before accepting a portal.
## A rare live beast inside newly solid terrain postpones the contraction;
## no displacement, reset, or generic collision/pathfinding change is needed.
func can_apply_terrain_variant_changes() -> bool:
	if not _authoritative_hearts():
		return false
	var bodies: Array[Rect2] = []
	for room: int in _zones:
		for actor: Node in zone_actors(room).get_children():
			if not actor is Enemy or not actor.is_alive() or actor.is_queued_for_deletion():
				continue
			if actor is OrganicaHeart and model.standing_heart(room) == &"":
				continue
			# Organica enemies and hearts use feet as the origin of their body.
			var foot := to_local(actor.global_position)
			bodies.append(Rect2(foot - Vector2(actor.body_size.x * 0.5, actor.body_size.y), actor.body_size))
	for room: int in _zones:
		var before: int = _zones[room]["variant"]
		var after := _room_variant(room)
		if before == after:
			continue
		for cell: Vector2i in stream.footprint(room):
			var old_grid := OrganicaGridTerrain.cell_grid(_geometry, cell, before)
			var next_grid := OrganicaGridTerrain.cell_grid(_geometry, cell, after)
			var origin := OrganicaGridTerrain.cell_origin(cell)
			for body: Rect2 in bodies:
				if _new_wall_intersects(old_grid, next_grid, Rect2(body.position - origin, body.size)):
					return false
	return true


static func _new_wall_intersects(old_grid: TerrainGrid, next_grid: TerrainGrid, body: Rect2) -> bool:
	for x: int in range(maxi(0, floori(body.position.x / 8.0)), mini(next_grid.width, ceili(body.end.x / 8.0))):
		for y: int in range(maxi(0, floori(body.position.y / 8.0)), mini(next_grid.height, ceili(body.end.y / 8.0))):
			if old_grid.get_cell(x, y) != TerrainGrid.SOLID and next_grid.get_cell(x, y) == TerrainGrid.SOLID:
				return true
	return false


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
		if heart == null or model.standing_heart(room) == &"":
			continue
		var sample := Vector2i(heart.health.hp, heart.health.max_hp)
		if sample.x <= 0 or sample.y <= 0:
			continue
		var before := model.heart_hp(room, sample.y)
		if sample.x >= before:
			continue
		model.set_heart_wound(room, sample.x, sample.y)
		var after := model.heart_hp(room, sample.y)
		# A retained heart must show the exact same health as an evicted/reloaded one.
		if sample.x != after:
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
	if not _zones.is_empty():
		for id: int in _zones.keys():
			_erase_zone(id)
		_refresh_camera_geometry()
	model = null

func _erase_zone(id: int) -> void:
	var node: Node2D = _zones[id]["node"]
	# Beast wound hooks still run on real eviction. Heart wounds depend on occupancy.
	remove_child(node)
	node.queue_free()
	_zones.erase(id)


func _load_zone(id: int, variant: int) -> void:
	var node := Node2D.new()
	node.name = "Zone_%d" % id
	add_child(node)
	_zones[id] = {"node": node, "terrain": [], "variant": variant}
	_replace_terrain(id, variant)
	var beasts := Node2D.new()
	beasts.name = "Beasts"
	beasts.position = stream.origin(id)
	node.add_child(beasts)
	if not _remote:
		OrganicaRoomSpawner.spawn_room(model, id, beasts)
	_zones[id]["actors"] = beasts


func _replace_terrain(id: int, variant: int) -> void:
	var zone: Dictionary = _zones[id]
	var node: Node2D = zone["node"]
	var previous: Array = zone["terrain"]
	var animate: bool = not previous.is_empty() and zone["variant"] != variant and GameSettings.effects_scale() > 0.0
	var anchors := PackedVector2Array()
	for old: TerrainSkin in previous:
		node.remove_child(old)
		old.queue_free()
	var skins: Array[TerrainSkin] = []
	var index := 0
	for cell: Vector2i in stream.footprint(id):
		var source := OrganicaGridTerrain.cell_grid(_geometry, cell, variant)
		assert(source != null)
		if animate and index < previous.size():
			anchors.append_array(CONTRACTION_DRAW.changed_edges(previous[index].grid, source, OrganicaGridTerrain.cell_origin(cell)))
		index += 1
		var terrain := TerrainSkin.new()
		terrain.position = OrganicaGridTerrain.cell_origin(cell)
		node.add_child(terrain)
		terrain.build(source, true, terrain.position)
		for rect: Rect2 in source.merged_rects(TerrainGrid.SOLID):
			_add_collision(terrain, rect, false)
		for rect: Rect2 in source.one_way_rects():
			_add_collision(terrain, rect, true)
		skins.append(terrain)
	zone["terrain"] = skins
	zone["skin"] = skins.front()
	zone["variant"] = variant
	if id == FLESH_PILOT_ROOM and _flesh_pilot_enabled:
		_update_flesh_pilot()
	if living_flesh_all or id == _sprite_pilot_room:
		_update_sprite_skin(id, true)
	# Spawn only on a retained zone whose actual terrain has just changed.
	# No pre-animation while the old authorities are still checking body safety.
	if not anchors.is_empty():
		var previous_ripple := node.get_node_or_null("ContractionVisual")
		if previous_ripple != null:
			node.remove_child(previous_ripple)
			previous_ripple.queue_free()
		var ripple := CONTRACTION_DRAW.new()
		ripple.name = "ContractionVisual"
		ripple.setup(anchors, GameSettings.effects_scale())
		node.add_child(ripple)


## Expérimentation native seulement. Le même montage peut alterner ses visuels
## sans créer une nouvelle salle, relancer le terrain, ou toucher au modèle.
func set_flesh_pilot_enabled(enabled: bool) -> void:
	if _flesh_pilot_enabled == enabled:
		return
	_flesh_pilot_enabled = enabled
	_update_flesh_pilot()


func _update_flesh_pilot() -> void:
	if not _zones.has(FLESH_PILOT_ROOM):
		return
	for skin: TerrainSkin in _zones[FLESH_PILOT_ROOM]["terrain"]:
		var previous := skin.get_node_or_null("MembranePilot")
		if _flesh_pilot_enabled and previous == null:
			var visual := FLESH_PILOT.new()
			visual.name = "MembranePilot"
			visual.setup(skin.grid, skin.position)
			skin.set_meta(&"flesh_pilot_previous_tiles", skin.solid_layer.visible)
			skin.solid_layer.hide()
			skin.add_child(visual)
		elif not _flesh_pilot_enabled and previous != null:
			skin.remove_child(previous)
			previous.queue_free()
			skin.solid_layer.visible = bool(skin.get_meta(&"flesh_pilot_previous_tiles"))
			skin.remove_meta(&"flesh_pilot_previous_tiles")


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

func choose_sprite_pilot_room() -> int:
	var rooms: Array = layout.get("rooms", [])
	for id: int in range(rooms.size()):
		if layout["rooms"][id]["corridor"] or model.room_definition(id).is_empty():
			continue
		for cell: Vector2i in stream.footprint(id):
			var grid := OrganicaGridTerrain.cell_grid(_geometry, cell, _room_variant(id))
			if grid != null and not grid.one_way_rects().is_empty():
				return id
	return FLESH_PILOT_ROOM


func set_sprite_pilot_enabled(enabled: bool) -> void:
	if _remote or model == null:
		return
	if enabled and _sprite_pilot_room < 0:
		_sprite_pilot_room = choose_sprite_pilot_room()
		_update_sprite_skin(_sprite_pilot_room, true)
	elif not enabled and _sprite_pilot_room >= 0:
		_update_sprite_skin(_sprite_pilot_room, false)
		_sprite_pilot_room = -1


func _update_sprite_skin(id: int, enabled: bool) -> void:
	if not _zones.has(id):
		return
	for skin: TerrainSkin in _zones[id]["terrain"]:
		var art := skin.get_node_or_null("SpriteViscera")
		if enabled and art == null:
			var script := load("res://scripts/visual/organica_viscera_sprite_pilot.gd") as GDScript
			if script == null or not script.can_instantiate():
				return
			art = script.new()
			art.name = "SpriteViscera"
			art.setup(skin.grid, skin.position, id == 1 and model != null and model.run_seed() == 2922613655)
			skin.set_meta(&"sprite_pilot_tiles", skin.solid_layer.visible)
			skin.solid_layer.hide()
			skin.add_child(art)
		elif not enabled and art != null:
			skin.remove_child(art)
			art.queue_free()
			skin.solid_layer.visible = bool(skin.get_meta(&"sprite_pilot_tiles"))
			skin.remove_meta(&"sprite_pilot_tiles")
