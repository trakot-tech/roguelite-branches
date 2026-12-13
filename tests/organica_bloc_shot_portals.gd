extends RefCounted
## Photos 03 à 05 du monde réellement monté. Seules les mises en place
## changent la position du héros ; la jauge et les seuils sont ceux d'Arena.


func run(stage: Node) -> bool:
	var a: TestArena = stage.arena
	var model := a.organica_state()
	if model == null or a.world.world_seed != 51803:
		return _refuse("monde jetable ou Organica introuvable")
	var shortcut := {}
	var valve := {}
	for link: Dictionary in OrganicaLayout.generate(model.run_seed())["links"]:
		match link["kind"]:
			&"shortcut": shortcut = link
			&"valve": valve = link
	if shortcut.is_empty() or valve.is_empty():
		return _refuse("raccourci ou valve natifs introuvables")
	Input.action_release("interact")
	if not await _shot_partial(stage, int(shortcut["from"]), int(shortcut["to"])):
		return false

	var room_from: int = valve["from"]
	var room_to: int = valve["to"]
	# La topologie fixe sert à identifier les deux salles. Le sens vient de
	# l'état joué, y compris si un autre cliché a déjà contracté une valve.
	if not _model_has_gate(model, room_from, room_to):
		var flipped := room_from
		room_from = room_to
		room_to = flipped
	if not _model_has_gate(model, room_from, room_to) or _model_has_gate(model, room_to, room_from):
		return _refuse("la valve montée n'est pas à sens unique")
	if not await _shot_forbidden(stage, room_to, room_from):
		return false
	return await _shot_allowed(stage, room_from, room_to)


func _shot_partial(stage: Node, room: int, destination: int) -> bool:
	var a: TestArena = stage.arena
	if not stage.closeup_room(room):
		return _refuse("salle du raccourci non chargée")
	var h := a.local_hero()
	var gate := _portal(a, room, destination, &"shortcut")
	if h == null or gate == null:
		return _refuse("vrai raccourci absent de la salle montée")
	_pose(h, _foot(gate))
	await stage.frames(14)
	if not _frame_open(a, h, gate) or not a._organica_gate_invite(h).contains("raccourci"):
		return _refuse("seuil du raccourci non cadré ou action inaccessible")
	var visit := a.sector_version
	var original_device := h.use_device_input
	h.use_device_input = true
	Input.action_press("interact")
	var captured := false
	var progress := 0.0
	for tick: int in range(28):
		await stage.frames(1)
		if a.sector_version != visit or not is_instance_valid(gate):
			break
		if h.intent.interact_held and gate.hold >= 0.49:
			if gate.hold > 0.58:
				break
			progress = gate.hold
			# stage.capture fige l'arène pendant cette lecture, sans écrire
			# dans la jauge. Le maintien jusqu'ici est intégralement natif.
			var legend := "Raccourci ouvert. Jauge du maintien à %d %% après un véritable appui, sans franchir le seuil." % roundi(progress * 100.0)
			captured = await stage.capture("03_portail_maintien.png", legend)
			break
	Input.action_release("interact")
	if is_instance_valid(h):
		h.use_device_input = original_device
	if not captured or not is_instance_valid(gate) or a.sector_version != visit:
		return _refuse("la jauge native n'a pas été capturée à mi-course sans traversée")
	print("CB42_PORTAL_CAPTURE ", {"shot": 3, "from": room, "to": destination, "hold": progress, "same_visit": true})
	return true


func _shot_allowed(stage: Node, room: int, destination: int) -> bool:
	var a: TestArena = stage.arena
	if not stage.closeup_room(room):
		return _refuse("salle du côté autorisé introuvable")
	var h := a.local_hero()
	var gate := _portal(a, room, destination, &"valve")
	if h == null or gate == null:
		return _refuse("porte de valve autorisée manquante")
	_pose(h, _foot(gate))
	await stage.frames(14)
	if not _frame_open(a, h, gate) or not a._organica_gate_invite(h).contains("valve"):
		return _refuse("la porte autorisée n'est pas cadrée avec son invite")
	if not await stage.capture("05_valve_ouverte.png", "Valve, côté autorisé. Le seuil est ouvert dans ce sens et l'invite propose de le franchir."):
		return _refuse("échec de la capture côté autorisé")
	print("CB42_PORTAL_CAPTURE ", {"shot": 5, "from": room, "to": destination, "open": true})
	return true


func _shot_forbidden(stage: Node, room: int, destination: int) -> bool:
	var a: TestArena = stage.arena
	if not stage.closeup_room(room):
		return _refuse("salle du côté interdit introuvable")
	var h := a.local_hero()
	var definition := a.organica.room_definition(room)
	var marks: Array = definition.get("organica_closed_valves", [])
	if h == null or marks.size() != 1 or _portal(a, room, destination, &"valve") != null:
		return _refuse("l'autre côté ne montre pas l'unique valve effectivement fermée")
	var world: Vector2 = marks[0] + a.organica_block_mount.stream.origin(room)
	_pose(h, world)
	await stage.frames(14)
	var label: Label
	for node: Node in a.level.get_children():
		if node is Label and node.is_visible_in_tree() and "Valve" in node.text and "interdit" in node.text:
			if node.global_position.distance_to(world) < 70.0:
				label = node
				break
	if not h.is_on_floor() or label == null or not _in_frame(label, Rect2(Vector2.ZERO, label.size)) \
			or not a._organica_gate_invite(h).is_empty():
		return _refuse("le marqueur fermé ou l'absence d'invite n'est pas observable")
	if not await stage.capture("04_valve_fermee.png", "Même valve, côté interdit. Le panneau indique le sens interdit et ce côté n'offre aucune invite de passage."):
		return _refuse("échec de la capture côté interdit")
	print("CB42_PORTAL_CAPTURE ", {"shot": 4, "from": room, "to": destination, "open": false, "label": label.text})
	return true


static func _model_has_gate(model: OrganicaState, from: int, to: int) -> bool:
	for data: Dictionary in model.room_definition(from).get("gates", []):
		if data.get("to") == StringName("organica_%d" % to):
			return true
	return false


static func _portal(a: TestArena, room: int, to: int, kind: StringName) -> SectorGate:
	for gate: SectorGate in a.gates:
		if int(gate.data.get("block_room", -1)) == room and gate.data.get("to") == StringName("organica_%d" % to) \
				and gate.data.get("block_portal") == kind and gate.is_open and gate.is_visible_in_tree():
			return gate
	return null


static func _frame_open(a: TestArena, h: Hero, gate: SectorGate) -> bool:
	var bounds := gate.rect().grow_individual(5.0, 27.0, 5.0, 7.0)
	return is_instance_valid(a.organica_block_mount) and h.is_on_floor() and gate.contains(h) and _in_frame(gate, bounds)


static func _in_frame(node: CanvasItem, bounds: Rect2) -> bool:
	var tr := node.get_global_transform_with_canvas()
	var window := node.get_viewport_rect().grow(-2.0)
	return window.has_point(tr * bounds.position) and window.has_point(tr * bounds.end)


static func _foot(gate: SectorGate) -> Vector2:
	return Vector2(gate.rect().get_center().x, gate.rect().end.y - 0.1)


static func _pose(h: Hero, feet: Vector2) -> void:
	h.global_position = feet - Vector2(0, 0.1)
	h.velocity = Vector2.ZERO
	h.health.grant_invulnerability(10.0)


static func _refuse(why: String) -> bool:
	push_error("CB42_PORTAL_CAPTURE : " + why)
	return false
