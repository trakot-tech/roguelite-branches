extends RefCounted
## Recette externe des zones actives, sans terrain réel, sauvegarde ni réseau.
const SIZE := Vector2i(512, 208)
const SEEDS: Array[int] = [0, 1, 23, 91, 12345, 51803, -13]


func run(t: Node) -> void:
	_explicit_grid(t)
	_invalid_grids(t)
	_generated_grids(t)


func _room(id: int, occupied: Array[Vector2i], corridor_link: int = -1) -> Dictionary:
	var record := {"id": id, "cells": occupied, "corridor": corridor_link >= 0}
	if corridor_link >= 0:
		record.merge({"source_link": corridor_link, "seed": 130, "has_encounter": false, "has_reward": false})
	return record


func _link(a: int, b: int, kind: StringName, path: Array[Vector2i], corridor: int = -1) -> Dictionary:
	return {"from": a, "to": b, "kind": kind, "path": path, "corridor_id": corridor}


func _fixture_grid() -> Dictionary:
	var rooms: Array[Dictionary] = [
		_room(0, [Vector2i(0, 0)]), _room(1, [Vector2i(1, 0)]),
		_room(2, [Vector2i(-1, 0), Vector2i(-2, 0)]), _room(3, [Vector2i(1, 1)]),
		_room(4, [Vector2i(-1, 1)]), _room(5, [Vector2i(-1, -1)]),
		_room(6, [Vector2i(0, 1)], 1),
	]
	var links: Array[Dictionary] = [
		_link(0, 2, &"artery", [Vector2i(0, 0), Vector2i(-1, 0)]),
		_link(0, 3, &"detour", [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)], 6),
		_link(1, 3, &"artery", [Vector2i(1, 0), Vector2i(1, 1)]),
		_link(2, 4, &"artery", [Vector2i(-1, 0), Vector2i(-1, 1)]),
		_link(2, 5, &"artery", [Vector2i(-1, 0), Vector2i(-1, -1)]),
		_link(0, 1, &"shortcut", []),  # cases 0 et 1 voisines, mais aucun vrai bord
		_link(1, 4, &"valve", []),
		_link(5, 3, &"exit", []),
	]
	return {"ok": true, "rooms": rooms, "links": links, "bounds": Rect2i(-2, -1, 4, 3), "attempt": 3}


func _explicit_grid(t: Node) -> void:
	var grid := _fixture_grid()
	var proof := var_to_str(grid)
	var stream := OrganicaBlockStream.new()
	var ready := stream.setup(grid)
	t.check(ready and stream.active_ids().is_empty(), "CB35 zones : grille valide, aucun chargement avant un focus")
	if not ready:
		return
	t.check(stream.cell(0) == Vector2i.ZERO and stream.origin(0) == Vector2.ZERO
		and stream.cell(2) == Vector2i(-1, 0) and stream.origin(2) == Vector2(-512, 0)
		and stream.cell(5) == Vector2i(-1, -1) and stream.origin(5) == Vector2(-512, -208),
		"CB35 zones : cellule d'ancrage et origine monde, aussi dans les quadrants négatifs")
	t.check(stream.room_at(Vector2(0, 0)) == 0 and stream.room_at(Vector2(511.99, 207.99)) == 0
		and stream.room_at(Vector2(512, 0)) == 1 and stream.room_at(Vector2(0, 208)) == 6
		and stream.room_at(Vector2(-512, 0)) == 2 and stream.room_at(Vector2(-512.01, 0)) == 2
		and stream.room_at(Vector2(-1024, 207.5)) == 2 and stream.room_at(Vector2(-1024.01, 0)) == -1,
		"CB35 zones : demi-intervalles 512×208 et deuxième case d’une salle")
	t.check(stream.room_at(Vector2(-0.25, -0.25)) == 5 and stream.room_at(Vector2(-512, -208)) == 5
		and stream.room_at(Vector2(-511.5, -208.25)) == -1 and stream.room_at(Vector2(0, -0.25)) == -1
		and stream.room_at(Vector2(-1000000000, -1000000000)) == -1,
		"CB35 zones : plancher mathématique, y négatif et grand point hors grille")

	var first := stream.update_focus(0)
	t.check(_has_ids(stream.active_ids(), [0, 2, 6]) and _delta(first, [0, 2, 6], []),
		"CB35 zones : hall et bords physiques seulement ; pas le raccourci adjacent ou l’autre bout du couloir")
	var same := stream.update_focus(0)
	t.check(_delta(same, [], []) and _has_ids(stream.active_ids(), [0, 2, 6]),
		"CB35 zones : répétition du focus idempotente et sans événements")

	var state := {"pv": 34, "traces": [{"activé": true}], "prises": [4, 8]}
	var snapshot := state.duplicate(true)
	stream.remember(2, state)
	state["traces"][0]["activé"] = false
	state["prises"].append(99)
	var left := stream.update_focus(6)
	t.check(_has_ids(stream.active_ids(), [0, 3, 6]) and _delta(left, [3], [2]),
		"CB35 zones : focus du couloir, deux extrémités désormais liées ; salle 2 retirée")
	var inactive := stream.recalled(2)
	t.check(inactive == snapshot and stream.recalled(1).is_empty(),
		"CB35 zones : mémoire de zone retirée exacte, sans alias ni défaut partagé")
	if not inactive.is_empty():
		inactive["traces"][0]["activé"] = false
		inactive["prises"].clear()

	var at_four := stream.update_focus(4)
	t.check(_has_ids(stream.active_ids(), [2, 4]) and _delta(at_four, [2, 4], [0, 3, 6])
		and stream.recalled(2) == snapshot,
		"CB35 zones : salle 2 réouverte avec état inchangé, ni valve ni couloir adjacent non relié")
	var at_one := stream.update_focus(1)
	t.check(_has_ids(stream.active_ids(), [1, 3]) and _delta(at_one, [1, 3], [2, 4]),
		"CB35 zones : ni raccourci proche ni valve distante depuis l’autre côté")
	t.check(var_to_str(grid) == proof,
		"CB35 zones : installation, déplacements et mémoire ne modifient jamais la grille fournie")


func _invalid_grids(t: Node) -> void:
	var failed: Array[Array] = [["vide", {}], ["solveur en échec", {"ok": false}]]
	var no_rooms := _fixture_grid()
	no_rooms["rooms"] = []
	failed.append(["liste sans salle", no_rooms])
	var overlap := _fixture_grid()
	overlap["rooms"][4]["cells"][0] = Vector2i.ZERO
	failed.append(["cellule en double", overlap])
	var no_cells := _fixture_grid()
	no_cells["rooms"][1]["cells"].clear()
	failed.append(["salle sans cellule", no_cells])
	var invalid_path := _fixture_grid()
	invalid_path["links"][0]["path"][1] = Vector2i(8, 8)
	failed.append(["trajet physique hors salle et discontinu", invalid_path])
	var bad_corridor := _fixture_grid()
	bad_corridor["links"][1]["corridor_id"] = 4
	failed.append(["mauvais propriétaire de cellule de couloir", bad_corridor])
	for candidate: Array in failed:
		var invalid: Dictionary = candidate[1]
		var copy := var_to_str(invalid)
		var vacant := OrganicaBlockStream.new()
		t.check(not vacant.setup(invalid) and vacant.active_ids().is_empty() and var_to_str(invalid) == copy,
			"CB35 zones : grille %s refusée sans effet partiel" % candidate[0])


func _generated_grids(t: Node) -> void:
	var focused := 0
	var corridors := 0
	for run_seed: int in SEEDS:
		var plan := OrganicaLayout.generate(run_seed)
		var grid := OrganicaGridLayout.place(plan, run_seed)
		var same_bytes := var_to_str(grid)
		var stream := OrganicaBlockStream.new()
		var valid: bool = grid.get("ok", false) and stream.setup(grid)
		if not valid:
			t.check(false, "CB35 zones : construction graine %d" % run_seed)
			continue
		var oracle := _expected_neighbors(grid)
		var previous: Array = []
		var mismatch := -1
		var rooms: Array = grid["rooms"]
		for row: Dictionary in rooms:
			var id: int = row["id"]
			var wanted: Array = oracle[id].keys()
			wanted.append(id)
			var change := stream.update_focus(id)
			var added := wanted.filter(func(key: int) -> bool: return not previous.has(key))
			var removed := previous.filter(func(key: int) -> bool: return not wanted.has(key))
			var coordinate_ok := true
			for c: Vector2i in row["cells"]:
				coordinate_ok = coordinate_ok and stream.room_at(Vector2(c * SIZE) + Vector2(3.0, 5.0)) == id
			if not coordinate_ok or not _has_ids(stream.active_ids(), wanted) or not _delta(change, added, removed):
				mismatch = id
				break
			if row.get("corridor", false):
				corridors += 1
			focused += 1
			previous = wanted
		t.check(mismatch == -1 and var_to_str(grid) == same_bytes,
			"CB35 zones : graine %d, toutes les arêtes physiques symétriques et aucun portail implicite (écart salle %d)" % [run_seed, mismatch])
	print("CB35 CHARGEMENT : %d graines, %d focus valides, %d focus couloir" % [SEEDS.size(), focused, corridors])


func _expected_neighbors(grid: Dictionary) -> Dictionary:
	# Oracle indépendant : l'espace n'ouvre que les pas listés par les chemins publics.
	var lookup := {}
	var edges := {}
	for row: Dictionary in grid["rooms"]:
		var id: int = row["id"]
		edges[id] = {}
		for c: Vector2i in row["cells"]:
			lookup[c] = id
	for link: Dictionary in grid["links"]:
		var path: Array = link["path"]
		for i: int in range(1, path.size()):
			var a: int = lookup[path[i - 1]]
			var b: int = lookup[path[i]]
			if a != b:
				edges[a][b] = true
				edges[b][a] = true
	return edges


func _delta(change: Dictionary, added: Array, removed: Array) -> bool:
	var a: Variant = change.get("added")
	var b: Variant = change.get("removed")
	return a is Array and b is Array and _has_ids(a, added) and _has_ids(b, removed)


func _has_ids(actual: Array, expected: Array) -> bool:
	var actual_sorted := actual.duplicate()
	var expected_sorted := expected.duplicate()
	actual_sorted.sort()
	expected_sorted.sort()
	return actual_sorted == expected_sorted
