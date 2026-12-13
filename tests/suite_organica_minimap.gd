extends RefCounted
## Projection de carte locale et propre à chaque joueur : aucune connexion ENet ni sauvegarde.
const ARENA := preload("res://scenes/arena/test_arena.tscn")
const SEED := 51803
const HOST := OrganicaState.MAP_HOST_SLOT
const GUEST := OrganicaState.MAP_GUEST_SLOT


func run(t: Node) -> void:
	_charts(t)
	await _hud_in_arena(t)
	await _guest_uses_received_view(t)


func _charts(t: Node) -> void:
	var model := OrganicaState.begin(SEED)
	var placed := OrganicaMinimapProjection.layout_for_seed(SEED)
	t.check(model != null and placed.get("ok", false) and not placed.get("rooms", []).is_empty(),
		"CB34 carte : vraie expédition et placement de même graine")
	if model == null or not placed.get("ok", false):
		return
	var initial := OrganicaLayout.generate(SEED)
	var original_layout := var_to_str(placed)
	var logical: Array = initial["links"]
	var room_rows: Array = placed["rooms"]
	var corridor_id := -1
	var portal_ids := {}
	for i: int in range(logical.size()):
		var link: Dictionary = logical[i]
		var physical: Dictionary = placed["links"][i]
		var kind := String(link["kind"])
		if physical.get("corridor_id", -1) >= 0:
			corridor_id = i
		if kind in ["shortcut", "valve"]:
			portal_ids[kind] = i
	t.check(corridor_id >= 0 and portal_ids.has("shortcut") and portal_ids.has("valve"),
		"CB34 carte : détour physique, raccourci et valve réels")
	if corridor_id < 0 or portal_ids.size() != 2:
		return

	var corridor: Dictionary = logical[corridor_id]
	var a: int = corridor["from"]
	var b: int = corridor["to"]
	var visible_corridor: Array[int] = [corridor_id]
	var empty_links: Array[int] = []
	# Les deux positions existent indépendamment. L'invité voit le seuil, pas sa destination.
	t.check(model.observe(HOST, a, visible_corridor) and model.observe(HOST, b, empty_links)
		and model.observe(GUEST, a, visible_corridor), "CB34 carte : trois observations natives isolées")
	var host_chart := model.chart(HOST, b)
	var guest_chart := model.chart(GUEST, a)
	var raw_host := var_to_str(host_chart)
	var raw_guest := var_to_str(guest_chart)
	var raw_model := var_to_str(model.to_dict())
	var host := OrganicaMinimapProjection.project(placed, host_chart)
	var guest := OrganicaMinimapProjection.project(placed, guest_chart, visible_corridor)
	var model_unchanged := var_to_str(model.to_dict()) == raw_model
	var host_rooms := _rooms_by_id(host)
	var guest_rooms := _rooms_by_id(guest)
	var correct_rooms: bool = (host_rooms.size() == 2 and guest_rooms.size() == 1
		and host_rooms.has(a) and host_rooms.has(b) and guest_rooms.has(a) and not guest_rooms.has(b)
		and host_rooms.get(b, {}).get("current", false) and not host_rooms.get(a, {}).get("current", true)
		and guest_rooms.get(a, {}).get("current", false))
	var corridor_path: Array = placed["links"][corridor_id]["path"]
	var passages: Array = host.get("passages", [])
	t.check(correct_rooms and host_rooms.get(a, {}).get("cells", []) == room_rows[a]["cells"]
		and guest_rooms.get(a, {}).get("cells", []) == room_rows[a]["cells"],
		"CB34 carte : salles et marqueur courant dépendent du carnet de chaque joueur")
	t.check(passages.size() == 1 and passages[0].get("corridor", false)
		and _same_route(passages[0].get("cells", []), corridor_path),
		"CB34 carte : lien connu du détour passe par sa vraie cellule de couloir")

	var guest_hints: Array = guest.get("hints", [])
	var hint_cells: Array = room_rows[a]["cells"]
	var hint_safe: bool = guest_hints.size() == 1 and guest.get("passages", []).is_empty() and guest.get("portals", []).is_empty()
	for hint: Dictionary in guest_hints:
		var step: Variant = hint.get("direction")
		hint_safe = hint_safe and _only_fields(hint, ["cell", "direction"]) and hint_cells.has(hint.get("cell"))
		hint_safe = hint_safe and step is Vector2i and absi(step.x) + absi(step.y) == 1
	t.check(hint_safe and not _mentions_cells(guest, room_rows[b]["cells"]),
		"CB34 carte : seuil visible = direction locale seulement, ni salle/case distante, ni couloir inconnu")

	# Connaître les deux salles ne suffit pas : la liaison elle-même doit avoir été observée.
	model.forget_chart(GUEST)
	model.observe(GUEST, a, empty_links)
	model.observe(GUEST, b, empty_links)
	var no_connection := OrganicaMinimapProjection.project(placed, model.chart(GUEST, b))
	t.check(_rooms_by_id(no_connection).size() == 2 and no_connection.get("passages", []).is_empty(),
		"CB34 carte : deux salles visitées sans observation commune ne raccordent pas leurs cases")
	model.forget_chart(GUEST)

	# Une tentative de présenter un autre seuil de la carte ne suffit pas pour l'afficher dans cette salle.
	var unrelated := -1
	for i: int in range(logical.size()):
		if logical[i]["from"] != a and logical[i]["to"] != a:
			unrelated = i
			break
	var projected_unrelated := OrganicaMinimapProjection.project(placed, guest_chart, [unrelated])
	t.check(unrelated >= 0 and projected_unrelated.get("hints", []).is_empty() and projected_unrelated.get("portals", []).is_empty(),
		"CB34 carte : un indice de seuil non incident à la salle courante ne la pollue pas")

	# La salle de sortie n'est pas dessinée avant sa découverte. Lorsque visitée, elle est bien marquée.
	var tail: int = initial["exit"]
	var unseen := a if a != tail else b
	model.observe(GUEST, unseen, empty_links)
	var hidden_exit := OrganicaMinimapProjection.project(placed, model.chart(GUEST, unseen))
	model.observe(GUEST, tail, empty_links)
	var visited_exit := OrganicaMinimapProjection.project(placed, model.chart(GUEST, tail))
	var exit_rows := _rooms_by_id(visited_exit)
	t.check(not _rooms_by_id(hidden_exit).has(tail) and exit_rows.get(tail, {}).get("exit", false)
		and exit_rows.get(tail, {}).get("current", false) and not exit_rows.get(unseen, {}).get("exit", true),
		"CB34 carte : seule une sortie visitée est affichée et marquée")
	model.forget_chart(GUEST)

	for kind: String in ["shortcut", "valve"]:
		var id: int = portal_ids[kind]
		var door: Dictionary = logical[id]
		var local: int = door["from"]
		var remote: int = door["to"]
		var visible_portal: Array[int] = [id]
		model.observe(GUEST, local, visible_portal)
		var unknown := OrganicaMinimapProjection.project(placed, model.chart(GUEST, local), visible_portal)
		t.check(_rooms_by_id(unknown).size() == 1 and unknown.get("passages", []).is_empty()
			and _badges_valid(unknown, kind, true, room_rows[local]["cells"], room_rows[tail]["cells"] if local == tail else [])
			and not _mentions_cells(unknown, room_rows[remote]["cells"]),
			"CB34 carte %s : badge inconnu local, aucune identité/case du débouché" % kind)
		model.observe(GUEST, remote, empty_links)
		var known := OrganicaMinimapProjection.project(placed, model.chart(GUEST, remote))
		var endpoints: Array = (room_rows[local]["cells"] as Array).duplicate()
		endpoints.append_array(room_rows[remote]["cells"])
		t.check(_rooms_by_id(known).size() == 2 and known.get("passages", []).is_empty()
			and _badges_valid(known, kind, false, endpoints, room_rows[tail]["cells"] if tail in [local, remote] else []),
			"CB34 carte %s : badge de nature distincte, jamais de chemin traversant" % kind)
		model.forget_chart(GUEST)

	t.check(var_to_str(placed) == original_layout and var_to_str(host_chart) == raw_host and var_to_str(guest_chart) == raw_guest
		and model_unchanged,
		"CB34 carte : affichage sans mutation de la disposition ni des cartes personnelles")


func _hud_in_arena(t: Node) -> void:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = true
	arena.organica_rooms = true
	arena.auto_respawn = false
	arena.net_config = {"net_test": true, "save_dir": "", "guide": false}
	var hero := arena.get_node("Hero") as Hero
	hero.use_device_input = false
	t.add_child(arena)
	await t._frames(2)
	arena._update_organica_minimap()
	t.check(not is_instance_valid(arena.hud.organica_minimap) or not arena.hud.organica_minimap.is_visible_in_tree(),
		"CB34 HUD : hors Organica, la mini-carte n’est pas affichée")
	# Seul le prérequis d’arrivée est préparé ; la salle, l’observation et le HUD suivent la voie native.
	arena.world.world_seed = SEED
	arena.run["biome"] = String(WorldGraph.ORGANICA_ID)
	arena.run[WorldGraph.EXTENDED_FIELD] = WorldGraph.EXTENDED_VERSION
	arena.load_sector(&"organica_0", "arrival")
	await t._frames(3)
	arena._update_organica_minimap()
	var control: Control = arena.hud.organica_minimap
	if not is_instance_valid(control) or arena.encounter != &"organica_0":
		t.check(false, "CB34 HUD : vraie salle Organica et contrôle raccordé")
		await t._cleanup(arena)
		return
	var view := arena.get_viewport().get_visible_rect()
	var rect := control.get_global_rect()
	var native_chart := arena.organica_chart_view()
	t.check(control.is_visible_in_tree() and native_chart.get("current", -1) == 0
		and (native_chart.get("rooms", {}) as Dictionary).size() == 1,
		"CB34 HUD : vraie entrée, mini-carte branchée sur la première observation locale")
	t.check(view.size == Vector2(640, 360) and view.encloses(rect)
		and rect.size.x > 0.0 and rect.size.y > 0.0 and rect.position.x >= 320.0 and rect.position.y < 90.0,
		"CB34 HUD : contrôle affiché en haut à droite et dans le 640 × 360 (%s / %s)" % [str(rect), str(view)])
	arena.hud.gate_hint = "Maintenir pour franchir"
	arena.hud._process(0.0)
	t.check(arena.hud._hero_hp.visible and arena.hud._hint.visible
		and not rect.intersects(arena.hud._hero_hp.get_rect())
		and not rect.intersects(arena.hud._hint.get_rect())
		and not rect.intersects(arena.hud._encounter.get_rect()),
		"CB34 HUD : coin réservé hors de la vie, du titre et de l’invite de passage")
	arena.load_sector(&"training")
	await t._frames(2)
	arena._update_organica_minimap()
	t.check(arena.encounter == &"training" and (not is_instance_valid(arena.hud.organica_minimap)
		or not arena.hud.organica_minimap.is_visible_in_tree()),
		"CB34 HUD : quitter Organica retire le contrôle malgré la mémoire des salles")
	await t._cleanup(arena)


func _guest_uses_received_view(t: Node) -> void:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.auto_respawn = false
	arena.net_config = {"net_test": true, "save_dir": "", "guide": false}
	t.add_child(arena)
	await t._frames(2)
	# Même enveloppe coop_maps et même pin de visite qu'à la réception ENet,
	# sans fabriquer un modèle local de la carte de l'invité.
	var host_memory := OrganicaState.begin(SEED)
	host_memory.observe(HOST, 0)
	host_memory.observe(GUEST, 1)
	arena.organica = host_memory
	arena.net.mode = NetSync.Mode.CLIENT
	arena.coop_biomes_active = true
	arena.encounter = &"organica_1"
	arena._client_gen = {"organica_map": host_memory.room_pin(1)}
	arena._coop_client_maps = {"organica_chart": host_memory.chart(GUEST, 1)}
	arena._update_organica_minimap(true)
	var control := arena.hud.organica_minimap
	if not is_instance_valid(control):
		t.check(false, "CB34 invité : aucune projection malgré une visite Organica reçue")
	else:
		var rows := _rooms_by_id(control._projection)
		t.check(control.is_visible_in_tree() and rows.size() == 1 and not rows.has(0)
			and rows.get(1, {}).get("current", false),
			"CB34 invité : joue sur la carte reçue avec la graine du pin, sans la mémoire hôte")
		arena.encounter = &"organica_2"
		arena._update_organica_minimap(true)
		var during := _rooms_by_id(control._projection)
		t.check(during.has(1) and not during[1]["current"] and not during.has(2),
			"CB34 invité : ancienne méta conservée sans faux repère ni révélation du nouveau lieu")
		arena._client_loading = true
		arena._update_organica_minimap(true)
		t.check(control.is_visible_in_tree() and control._projection.is_empty(),
			"CB34 invité : panneau toujours en place pendant le chargement, sans ancienne carte")
	arena.net.mode = NetSync.Mode.SOLO
	arena.coop_biomes_active = false
	arena._client_loading = false
	await t._cleanup(arena)


func _rooms_by_id(view: Dictionary) -> Dictionary:
	var ids := {}
	for row: Dictionary in view.get("rooms", []):
		ids[row["id"]] = row
	return ids


func _only_fields(row: Dictionary, keys: Array) -> bool:
	if row.size() != keys.size():
		return false
	for key: String in keys:
		if not row.has(key):
			return false
	return true


func _badges_valid(view: Dictionary, kind: String, unknown: bool, cells: Array, exit_cells: Array) -> bool:
	var found := false
	for row: Dictionary in view.get("portals", []):
		if not _only_fields(row, ["cell", "kind", "unknown"]) or not cells.has(row.get("cell")):
			return false
		var shown := String(row.get("kind", ""))
		if shown == "exit" and exit_cells.has(row["cell"]) and row["unknown"] == false:
			continue  # la sortie visitée peut aussi avoir son propre repère, sans passage
		if shown != kind or row.get("unknown") != unknown:
			return false
		found = true
	return found


func _mentions_cells(value: Variant, unauthorized: Array) -> bool:
	if value is Vector2i:
		return unauthorized.has(value)
	if value is Array:
		for item: Variant in value:
			if _mentions_cells(item, unauthorized):
				return true
	elif value is Dictionary:
		for key: Variant in value:
			# Un vecteur de direction n'est pas une coordonnée absolue.
			if String(key) != "direction" and _mentions_cells(value[key], unauthorized):
				return true
	return false


func _same_route(a: Array, b: Array) -> bool:
	var reversed := b.duplicate()
	reversed.reverse()
	return a == b or a == reversed
