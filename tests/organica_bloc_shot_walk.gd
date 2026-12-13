extends RefCounted
## Captures natives du bord : seul le montage initial place le corps.
## Les deux photos suivantes sont reliées par de vraies commandes locomotrices.

const HOST := NetSync.HOST_SLOT
const BEFORE_FILE := "01_bloc_salle_depart.png"
const AFTER_FILE := "02_bloc_passage_bord.png"

var _body := -1
var _world: World2D
var _mount_id := -1
var _last_foot := Vector2.ZERO
var _last_tick := 0
var _paused_actors: Array[Array] = []


func run(stage: Node) -> bool:
	var ok: bool = await _walk_shots(stage)
	for state: Array in _paused_actors:
		var actor: Node = state[0].get_ref()
		if is_instance_valid(actor):
			actor.set_physics_process(state[1])
	_paused_actors.clear()
	return ok


func _walk_shots(stage: Node) -> bool:
	var a: TestArena = stage.arena
	if a == null or a.world.world_seed != 51803 or not is_instance_valid(a.organica_block_mount):
		return _fail("partie Organica chargée avec la graine 51803 requise")
	var seam := _choose(a.organica_block_mount)
	if seam.is_empty():
		return _fail("aucun bord ordinaire entre deux salles découvertes par le vrai déplacement")
	var source: int = seam["source"]
	var target: int = seam["target"]
	if not stage.closeup_room(source):
		return _fail("impossible de monter la salle de départ")
	var h := a.local_hero()
	var m := a.organica_block_mount
	if not is_instance_valid(h) or not is_instance_valid(m) or target not in m.zone_ids():
		return _fail("le même montage doit contenir la salle voisine du bord")
	if a.organica.chart(OrganicaState.MAP_HOST_SLOT).get("rooms", {}).has(target):
		return _fail("la salle d’arrivée ne doit pas déjà être découverte")
	var side: float = seam["side"]
	var x_border: float = seam["x"]
	var y_floor: float = seam["y"]
	h.use_device_input = false
	h.intent = HeroIntent.new()
	h.global_position = Vector2(x_border - side * 115.0, y_floor)
	h.velocity = Vector2.ZERO
	_suspend_hazards(m)
	await stage.frames(8)
	if not h.is_on_floor():
		return _fail("l’appui de départ n’est pas posé sur le sol du bord")

	_body = h.get_instance_id()
	_world = h.get_world_2d()
	_mount_id = m.get_instance_id()
	_last_foot = h.global_position
	_last_tick = Engine.get_physics_frames()
	if not await _walk_until(stage, h, x_border - side * 55.0, side, y_floor, 65):
		return _fail("approche physique du bord impossible")
	h.intent.move = 0.0
	await stage.frames(7)
	if not _capture_state(a, h, source, target, x_border, y_floor, side, false):
		return _fail("l’avant doit montrer le bord, la salle source et la minimap sans destination découverte")
	var before := h.global_position
	if not await stage.capture(BEFORE_FILE,
			"01 · Organica, salle %d. La minimap marque la salle actuelle avant le bord ouvert." % source):
		return _fail("capture du départ non enregistrée")
	if not _same_body(a, h) or not _observed_step(h, y_floor) or h.global_position.distance_to(before) > 2.0:
		return _fail("placement ou déplacement inattendu pendant la première photo")

	if not await _walk_until(stage, h, x_border + side * 38.0, side, y_floor, 108):
		return _fail("aucun vrai passage du bord par le corps")
	h.intent.move = 0.0
	await stage.frames(7)
	if not _capture_state(a, h, target, source, x_border, y_floor, side, true):
		return _fail("la marche n’a pas validé la salle d’arrivée dans l’arène et sur la minimap")
	var after := h.global_position
	if not await stage.capture(AFTER_FILE,
			"02 · Salle %d après la marche depuis la salle %d. La minimap suit le changement de salle sans écran de transition."
			% [target, source]):
		return _fail("capture du bord franchi non enregistrée")
	if not _same_body(a, h) or not _observed_step(h, y_floor) or h.global_position.distance_to(after) > 2.0:
		return _fail("placement ou déplacement inattendu pendant la deuxième photo")
	print("CB42WALK ", JSON.stringify({"world_seed": a.world.world_seed, "from": source, "to": target,
		"border_x": x_border, "floor_y": y_floor, "before": str(before), "after": str(after),
		"same_body_world_mount": true, "minimap_current_verified": true}))
	return true


func _choose(mount: OrganicaBlockMount) -> Dictionary:
	var index := OrganicaGridTerrain.compile(mount.layout)
	if index.is_empty():
		return {}
	var prior: Dictionary = mount.model.chart(OrganicaState.MAP_HOST_SLOT).get("rooms", {})
	var entry: int = OrganicaLayout.generate(mount.model.run_seed())["entry"]
	print("CB42WALK PLAN ", JSON.stringify({"run_seed": mount.model.run_seed(), "entry": entry, "known": prior.keys(),
		"incident": index["seams"].filter(func(s: Dictionary) -> bool: return entry in [index["owners"][s["a"]], index["owners"][s["b"]]])}))
	var options: Array[Dictionary] = []
	for seam: Dictionary in index["seams"]:
		var left: Vector2i = seam["a"]
		var right: Vector2i = seam["b"]
		if left.y != right.y or seam["kind"] not in [&"artery", &"detour"]:
			continue
		if left.x > right.x:
			var swap := left
			left = right
			right = swap
		var b: int = index["owners"][right]
		var a: int = index["owners"][left]
		if mount.layout["rooms"][a]["corridor"] or mount.layout["rooms"][b]["corridor"]:
			continue
		if not prior.has(b):
			options.append(_describe(left, right, a, b, 1.0))
		if not prior.has(a):
			options.append(_describe(left, right, b, a, -1.0))
	if options.is_empty():
		return {}
	# Le vrai hall de la graine 51803 ouvre à gauche : privilégier ce
	# départ natif, même si d'autres raccords vont de gauche à droite.
	for seam: Dictionary in options:
		if seam["source"] == entry:
			return seam
	for seam: Dictionary in options:
		if seam["side"] == 1.0:
			return seam
	return options[0]


func _describe(left: Vector2i, right: Vector2i, a: int, b: int, side: float) -> Dictionary:
	return {"source": a, "target": b, "side": side,
		"x": float(right.x * OrganicaGridLayout.CELL_SIZE.x),
		"y": float(left.y * OrganicaGridLayout.CELL_SIZE.y + 160)}


## Ne pas déplacer ni effacer les bêtes de la scène ; empêcher seulement
## qu'une attaque de mise en place fasse sortir le héros du cadre.
func _suspend_hazards(mount: OrganicaBlockMount) -> void:
	for id: int in mount.zone_ids():
		var actors := mount.zone_actors(id)
		if is_instance_valid(actors):
			for actor: Node in actors.get_children():
				if actor is Enemy:
					_paused_actors.append([weakref(actor), actor.is_physics_processing()])
					actor.set_physics_process(false)


func _walk_until(stage: Node, h: Hero, x: float, side: float, floor_y: float, budget: int) -> bool:
	h.intent.move = side
	for i: int in budget:
		await stage.frames(1)
		if not _same_body(stage.arena, h) or not _observed_step(h, floor_y):
			return false
		if (h.global_position.x - x) * side >= 0.0:
			return true
	return false


func _observed_step(h: Hero, floor_y: float) -> bool:
	var now := Engine.get_physics_frames()
	var elapsed := maxi(0, now - _last_tick)
	var current := h.global_position
	var max_dist := h.data.run_speed * elapsed / float(Engine.physics_ticks_per_second) + 1.0
	var normal := current.distance_to(_last_foot) <= max_dist and absf(current.y - floor_y) <= 2.0
	_last_tick = now
	_last_foot = current
	return normal


func _same_body(a: TestArena, h: Hero) -> bool:
	return is_instance_valid(h) and a.local_hero() == h and h.get_instance_id() == _body \
		and h.get_world_2d() == _world and is_instance_valid(a.organica_block_mount) \
		and a.organica_block_mount.get_instance_id() == _mount_id


func _capture_state(a: TestArena, h: Hero, expected: int, other: int, border: float, floor_y: float,
		side: float, crossed: bool) -> bool:
	var same := _same_body(a, h)
	var continuous := _observed_step(h, floor_y)
	if not same or not continuous or not h.is_on_floor():
		print("CB42WALK invalid pose ", [same, continuous, h.is_on_floor(), h.global_position, floor_y])
		return false
	var feet := h.global_position
	var side_delta := (feet.x - border) * side
	if (crossed and side_delta <= TestArena.BLOCK_ROOM_MARGIN) or (not crossed and side_delta >= -TestArena.BLOCK_ROOM_MARGIN):
		return false
	var m := a.organica_block_mount
	var chart := a.organica.chart(OrganicaState.MAP_HOST_SLOT, expected)
	var known_other: bool = chart.get("rooms", {}).has(other)
	if a._block_room_for_slot(HOST) != expected or m.stream.focus() != expected \
			or m.stream.room_at(feet + Vector2.UP * 2.0) != expected or known_other != crossed \
			or a.encounter != StringName("organica_%d" % expected):
		print("CB42WALK invalid room ", [expected, a._block_room_for_slot(HOST), m.stream.focus(), m.stream.room_at(feet + Vector2.UP * 2.0),
			known_other, crossed, a.encounter, feet])
		return false
	a._update_organica_minimap(true)
	var map := a.hud.organica_minimap
	if not is_instance_valid(map) or not map.is_visible_in_tree():
		return false
	var marked: Array[int] = []
	for room: Dictionary in map._projection.get("rooms", []):
		if room.get("current", false):
			marked.append(room["id"])
	var camera := a.camera
	camera.force_update_scroll()
	var center := camera.get_screen_center_position()
	var half := camera.get_viewport_rect().size / camera.zoom * 0.5
	var framed: bool = marked == [expected] and map.position.x > camera.get_viewport_rect().size.x * 0.5 \
		and absf(center.x - border) <= half.x - 8.0 and absf(center.x - feet.x) <= half.x - 8.0
	if not framed:
		print("CB42WALK invalid frame ", [marked, expected, map.position, center, half, border, feet])
	return framed


func _fail(reason: String) -> bool:
	push_error("CB42 passage : " + reason)
	return false
