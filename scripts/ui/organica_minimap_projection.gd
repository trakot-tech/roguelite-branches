class_name OrganicaMinimapProjection
extends RefCounted
## La graine sert à la géométrie, jamais à découvrir une salle. La sortie ne
## contient rien de plus que la mémoire personnelle et les seuils de la salle visible.

const PORTAL_KINDS: Array[StringName] = [&"shortcut", &"valve", &"exit"]


static func layout_for_seed(run_seed: int) -> Dictionary:
	var plan := OrganicaLayout.generate(run_seed)
	var layout := OrganicaGridLayout.place(plan, run_seed)
	if layout.get("ok", false):
		layout["exit"] = plan["exit"]
	return layout


static func project(layout: Dictionary, chart: Dictionary, current_visible_links: Array = [],
		block_mode: bool = false) -> Dictionary:
	if not layout.get("ok", false) or not chart.get("rooms") is Dictionary:
		return {}
	var chart_rooms: Dictionary = chart["rooms"]
	var layout_rooms: Array = layout["rooms"]
	var layout_links: Array = layout["links"]
	var room_ids: Array[int] = []
	for id: Variant in chart_rooms:
		if id is int and id >= 0 and id < layout_rooms.size() and not layout_rooms[id]["corridor"]:
			room_ids.append(id)
	room_ids.sort()

	var rooms: Array[Dictionary] = []
	var passages: Array[Dictionary] = []
	var portals: Array[Dictionary] = []
	var hints: Array[Dictionary] = []
	var room_anchors: Dictionary = {}
	var current: int = chart.get("current", -1)
	for id: int in room_ids:
		var cells: Array[Vector2i] = layout_rooms[id]["cells"]
		room_anchors[id] = cells[0]
		var is_exit: bool = id == layout["exit"]
		rooms.append({"id": id, "cells": cells.duplicate(), "current": id == current, "exit": is_exit})
		if is_exit:
			_add_portal(portals, cells[0], &"exit", false)

	# Le corridor neutre ne fait pas partie des salles sauvegardées ; il ne se
	# dessine qu'après un pas physique dans sa propre case, jamais par voisinage.
	var observed: Variant = chart.get("block_corridors")
	if observed is Dictionary:
		for id: Variant in observed:
			if id is int and id >= 0 and id < layout_rooms.size() and layout_rooms[id]["corridor"] and observed[id] == true:
				var cells: Array[Vector2i] = layout_rooms[id]["cells"]
				rooms.append({"id": id, "cells": cells.duplicate(), "current": id == current, "exit": false})

	var index_by_pair: Dictionary = {}
	for index: int in range(layout_links.size()):
		var link: Dictionary = layout_links[index]
		index_by_pair[_pair(link["from"], link["to"])] = index
	var drawn: Dictionary = {}
	var known: Variant = chart.get("connections", [])
	if known is Array:
		for entry: Variant in known:
			if not entry is Dictionary or not entry.get("from") is int or not entry.get("to") is int:
				continue
			var a: int = entry["from"]
			var b: int = entry["to"]
			var key := _pair(a, b)
			if not room_anchors.has(a) or not room_anchors.has(b) or drawn.has(key) or not index_by_pair.has(key):
				continue
			var link: Dictionary = layout_links[index_by_pair[key]]
			drawn[key] = true
			var kind := StringName(link["kind"])
			if kind in PORTAL_KINDS:
				if block_mode and kind == &"valve":
					# Le carnet de CETTE place porte le dernier sens vu, inverse de la graine
					# après contraction. Ne pas deviner sur un souvenir déclaré incertain.
					var source: Vector2i = room_anchors[a]
					var destination: Vector2i = room_anchors[b]
					if entry.get("uncertain", false):
						_add_portal(portals, source, kind, false, {"uncertain": true})
						_add_portal(portals, destination, kind, false, {"uncertain": true})
					else:
						var direction := (destination - source).sign()
						_add_portal(portals, source, kind, false, {"direction": direction, "endpoint": &"out"})
						_add_portal(portals, destination, kind, false, {"direction": direction, "endpoint": &"in"})
				else:
					_add_portal(portals, room_anchors[a], kind, false)
					_add_portal(portals, room_anchors[b], kind, false)
			else:
				var corridor: int = link["corridor_id"]
				# En bloc, deux salles atteintes par une autre route ne découvrent
				# pas le couloir généré entre elles.
				if corridor >= 0 and observed is Dictionary and observed.get(corridor, false) != true:
					continue
				passages.append({"cells": link["path"].duplicate(), "corridor": corridor >= 0})

	# Un seuil réellement visible de la salle actuelle, mais sans trajet mémorisé,
	# donne un indice local seulement. Aucun numéro, position distante ni couloir
	# non traversé n'est transmis au contrôle.
	if room_anchors.has(current):
		for index: Variant in current_visible_links:
			if not index is int or index < 0 or index >= layout_links.size():
				continue
			var link: Dictionary = layout_links[index]
			var a: int = link["from"]
			var b: int = link["to"]
			if current not in [a, b] or drawn.has(_pair(a, b)):
				continue
			var kind := StringName(link["kind"])
			if kind in PORTAL_KINDS:
				_add_portal(portals, room_anchors[current], kind, true)
				continue
			var cells: Array[Vector2i] = link["path"]
			if cells.size() < 2:
				continue
			var source: Vector2i = cells.front() if current == a else cells.back()
			var next: Vector2i = cells[1] if current == a else cells[cells.size() - 2]
			var hint := {"cell": source, "direction": next - source}
			if not hints.has(hint):
				hints.append(hint)

	var result := {"rooms": rooms, "passages": passages, "portals": portals, "hints": hints}
	if block_mode:
		result["block_portals"] = true
	return result


static func _add_portal(portals: Array[Dictionary], cell: Vector2i, kind: StringName, unknown: bool,
		extra: Dictionary = {}) -> void:
	for portal: Dictionary in portals:
		if portal["cell"] == cell and portal["kind"] == kind:
			portal["unknown"] = bool(portal["unknown"]) and unknown
			portal.merge(extra, true)
			return
	var row := {"cell": cell, "kind": kind, "unknown": unknown}
	row.merge(extra)
	portals.append(row)


static func _pair(a: int, b: int) -> Vector2i:
	return Vector2i(mini(a, b), maxi(a, b))
