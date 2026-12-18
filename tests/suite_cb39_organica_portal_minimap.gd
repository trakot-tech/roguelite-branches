extends RefCounted

const SEED := 51803
const HOST := OrganicaState.MAP_HOST_SLOT
const GUEST := OrganicaState.MAP_GUEST_SLOT


func run(t: Node) -> void:
	var model := OrganicaState.begin(SEED)
	var layout := OrganicaMinimapProjection.layout_for_seed(SEED)
	t.check(model != null and layout.get("ok", false), "CB39 minimap : carte et expédition réelles de même graine")
	if model == null or not layout.get("ok", false):
		return
	var portals := {}
	for i: int in layout["links"].size():
		var kind: StringName = layout["links"][i]["kind"]
		if kind in [&"shortcut", &"valve"]:
			portals[kind] = i
	t.check(portals.has(&"shortcut") and portals.has(&"valve"), "CB39 minimap : témoins raccourci et valve générés")
	if not portals.has(&"shortcut") or not portals.has(&"valve"):
		return

	var id: int = portals[&"shortcut"]
	var link: Dictionary = layout["links"][id]
	var a: int = link["from"]
	var b: int = link["to"]
	var endpoint_a: Vector2i = layout["rooms"][a]["cells"][0]
	var endpoint_b: Vector2i = layout["rooms"][b]["cells"][0]
	model.observe(HOST, a, [id])
	model.observe(HOST, b, [])
	model.observe(GUEST, a, [id])
	var host_chart := model.chart(HOST, b)
	var guest_chart := model.chart(GUEST, a)
	var host_view := OrganicaMinimapProjection.project(layout, host_chart, [], true)
	var guest_view := OrganicaMinimapProjection.project(layout, guest_chart, [id], true)
	var host_shortcuts := _kind(host_view, &"shortcut")
	var guest_shortcuts := _kind(guest_view, &"shortcut")
	t.check(host_shortcuts.size() == 2 and guest_shortcuts == [{"cell": endpoint_a, "kind": &"shortcut", "unknown": true}]
		and _at(host_shortcuts, endpoint_a).get("unknown") == false and _at(host_shortcuts, endpoint_b).get("unknown") == false
		and guest_view["rooms"].size() == 1 and guest_view["passages"].is_empty() and host_view["passages"].is_empty()
		and _at(guest_shortcuts, endpoint_b).is_empty(),
		"CB39 minimap : raccourci confirmé par place seulement après deux découvertes, indice local sans case ni trait distant")
	model.observe(GUEST, b, [])
	t.check(_kind(OrganicaMinimapProjection.project(layout, model.chart(GUEST, b), [], true), &"shortcut") == host_shortcuts,
		"CB39 minimap : la seconde visite de l’invité confirme son raccourci indépendamment de l’hôte")

	model.forget_chart(GUEST)
	id = portals[&"valve"]
	link = layout["links"][id]
	a = link["from"]
	b = link["to"]
	endpoint_a = layout["rooms"][a]["cells"][0]
	endpoint_b = layout["rooms"][b]["cells"][0]
	model.observe(GUEST, a, [id])
	var near := _kind(OrganicaMinimapProjection.project(layout, model.chart(GUEST, a), [id], true), &"valve")
	t.check(near == [{"cell": endpoint_a, "kind": &"valve", "unknown": true}],
		"CB39 minimap : la première vue de la valve n’expose ni le sens ni l’arrivée")
	model.observe(GUEST, b, [])
	var chart := model.chart(GUEST, b)
	var before := chart.duplicate(true)
	var direction := (endpoint_b - endpoint_a).sign()
	var known := _kind(OrganicaMinimapProjection.project(layout, chart, [], true), &"valve")
	t.check(_valve(known, endpoint_a, direction, &"out") and _valve(known, endpoint_b, direction, &"in") and chart == before,
		"CB39 minimap : flèche orientée selon la liaison observée et aucun effet sur la mémoire")

	# Témoin de la même forme que chart() après inversion ; l'ordre de la graine reste inchangé.
	var reverse: Dictionary = chart.duplicate(true)
	reverse["connections"] = [{"from": b, "to": a, "valve": true, "uncertain": false}]
	var reversed := _kind(OrganicaMinimapProjection.project(layout, reverse, [], true), &"valve")
	t.check(_valve(reversed, endpoint_b, -direction, &"out") and _valve(reversed, endpoint_a, -direction, &"in"),
		"CB39 minimap : l’inversion visible suit le carnet et pas la graine")
	reverse["connections"][0]["uncertain"] = true
	var stale := _kind(OrganicaMinimapProjection.project(layout, reverse, [], true), &"valve")
	t.check(stale.size() == 2 and stale.all(func(row: Dictionary) -> bool:
		return row.get("uncertain", false) and not row.has("direction") and not row.has("endpoint")),
		"CB39 minimap : une valve au sens périmé reste identifiable sans flèche trompeuse")
	var legacy := OrganicaMinimapProjection.project(layout, chart, [])
	t.check(legacy == OrganicaMinimapProjection.project(layout, chart, [], false) and not legacy.has("block_portals")
		and _kind(legacy, &"valve").all(func(row: Dictionary) -> bool: return row.size() == 3),
		"CB39 minimap : option coupée, format et dessin d’origine")
	var exit_id: int = layout["exit"]
	var exit_chart := {"rooms": {exit_id: {}}, "current": exit_id, "connections": []}
	var exit_view := OrganicaMinimapProjection.project(layout, exit_chart, [], true)
	t.check(exit_view["rooms"][0]["exit"] == true and _kind(exit_view, &"exit").size() == 1 and exit_view["passages"].is_empty(),
		"CB39 minimap : sortie visible à sa découverte, marque propre, pas de chemin")

	var right := OrganicaMinimap.block_portal_strokes({"kind": &"valve", "direction": Vector2i.RIGHT, "endpoint": &"out"}, 3.0)
	var left := OrganicaMinimap.block_portal_strokes({"kind": &"valve", "direction": Vector2i.LEFT, "endpoint": &"out"}, 3.0)
	var arrival := OrganicaMinimap.block_portal_strokes({"kind": &"valve", "direction": Vector2i.RIGHT, "endpoint": &"in"}, 3.0)
	var linked := OrganicaMinimap.block_portal_strokes({"kind": &"shortcut", "unknown": false}, 3.0)
	var local := OrganicaMinimap.block_portal_strokes({"kind": &"shortcut", "unknown": true}, 3.0)
	var neutral := OrganicaMinimap.block_portal_strokes({"kind": &"valve", "unknown": true}, 3.0)
	t.check(right.size() == 2 and left.size() == 2 and arrival.size() == 3 and right[0][1].x > 0 and left[0][1].x < 0
		and neutral.size() == 1 and linked.size() == 2 and linked[0][0] == linked[0][-1]
		and local.size() == 2 and local[0][0] != local[0][-1] and right != linked,
		"CB39 minimap : les traits seuls distinguent sens, arrivée, valve neutre et raccourci confirmé")
	var pane := OrganicaMinimap.new()
	t.add_child(pane)
	pane.size = OrganicaMinimap.PANEL_SIZE
	pane.set_projection(OrganicaMinimapProjection.project(layout, chart, [], true))
	await t.get_tree().process_frame
	pane.queue_free()


func _kind(view: Dictionary, kind: StringName) -> Array:
	return view.get("portals", []).filter(func(portal: Dictionary) -> bool: return portal["kind"] == kind)


func _at(rows: Array, cell: Vector2i) -> Dictionary:
	for row: Dictionary in rows:
		if row["cell"] == cell:
			return row
	return {}


func _valve(rows: Array, cell: Vector2i, direction: Vector2i, side: StringName) -> bool:
	var row := _at(rows, cell)
	return row.get("direction") == direction and row.get("endpoint") == side and row.get("unknown") == false
