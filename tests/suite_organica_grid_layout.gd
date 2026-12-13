extends RefCounted
## Contrôle externe de l'implantation : relit seulement le plan logique et le résultat public.
## Godot --headless --path . res://tests/test_runner.tscn -- --only=res://tests/suite_organica_grid_layout.gd
const SEED_COUNT := 1000
const PORTAL_KINDS: Array[String] = ["shortcut", "valve", "exit"]
const HORIZONTAL_LIMIT := 12
const VERTICAL_LIMIT := 12


func run(t: Node) -> void:
	t.check(OrganicaGridLayout.CELL_SIZE == Vector2i(512, 208), "CB31 grille : maille 512 × 208")
	t.check(OrganicaGridLayout.MAX_SPAN == 12, "CB31 grille : étendue maximale 12")
	var stats := _stats()
	var shapes: Dictionary = {}
	var invalid := 0
	var different := 0
	var mutated := 0
	var first_invalid := ""
	var first_different := -1
	var first_mutated := -1
	for seed_value: int in range(SEED_COUNT):
		var plan := OrganicaLayout.generate(seed_value)
		var original := var_to_str(plan)
		var first := OrganicaGridLayout.place(plan, seed_value)
		var intact := var_to_str(plan) == original
		var second := OrganicaGridLayout.place(plan, seed_value)
		if not intact or var_to_str(plan) != original:
			mutated += 1
			if first_mutated < 0:
				first_mutated = seed_value
		if var_to_str(first) != var_to_str(second):
			different += 1
			if first_different < 0:
				first_different = seed_value
		var issue := _problem(plan, first, stats)
		if not issue.is_empty():
			invalid += 1
			if first_invalid.is_empty():
				first_invalid = "graine %d : %s" % [seed_value, issue]
		else:
			var occupied: Array[Vector2i] = []
			for room: Dictionary in first["rooms"]:
				occupied.append_array(room["cells"])
			occupied.sort()
			shapes[var_to_str(occupied)] = true
	stats["distinct_footprints"] = shapes.size()
	t.check(shapes.size() > SEED_COUNT / 2, "CB31 grille : %d empreintes physiques distinctes" % shapes.size())
	t.check(invalid == 0, "CB31 grille : %d/%d graines valides : %s" % [SEED_COUNT - invalid, SEED_COUNT, first_invalid])
	t.check(different == 0, "CB31 grille : signatures identiques deux fois (écarts %d ; première graine %d)" % [different, first_different])
	t.check(mutated == 0, "CB31 grille : entrée inchangée (mutations %d ; première graine %d)" % [mutated, first_mutated])
	t.check(int(stats["left"]) > 0 and int(stats["up"]) + int(stats["down"]) > 0,
		"CB31 grille : le parcours mesuré utilise l'ouest et la verticale")
	t.check(int(stats["triangles"]) == SEED_COUNT and int(stats["corridors"]) >= SEED_COUNT,
		"CB31 grille : les %d triangles bénéficient d'un couloir (%d couloirs)" % [stats["triangles"], stats["corridors"]])
	print("CB31 GRILLE ", JSON.stringify(stats))

	var fixed := OrganicaLayout.generate(0)
	var original_fixed := var_to_str(fixed)
	var fallback := OrganicaGridLayout.place(fixed, 0, 0)
	var fallback_issue := _problem(fixed, fallback, _stats())
	var repeated_fallback := OrganicaGridLayout.place(fixed, 0, 0)
	t.check(fallback_issue.is_empty() and int(fallback.get("attempt", 0)) > 0
		and var_to_str(fixed) == original_fixed
		and var_to_str(fallback) == var_to_str(repeated_fallback),
		"CB31 grille : repli forcé graine 0, valide, déterministe et sans mutation (%s)" % fallback_issue)

	# L'entrée est une feuille ; le centre touche cinq autres salles, impossible sur une seule cellule.
	var star := _plan(6, [[0, 1, "artery"], [1, 2, "artery"], [1, 3, "artery"],
		[1, 4, "artery"], [1, 5, "artery"]])
	var placed_star := OrganicaGridLayout.place(star, 0, 0)
	var star_issue := _problem(star, placed_star, _stats())
	var star_center_width := -1
	if star_issue.is_empty():
		star_center_width = (placed_star["rooms"][1]["cells"] as Array).size()
	t.check(star_issue.is_empty() and star_center_width == 2,
		"CB31 grille : étoile à cinq branches, deux cases adjacentes au centre (%s)" % star_issue)

	# Le statut de portail dépend du type explicite, non du numéro de salle de sortie.
	var portals := _plan(5, [[0, 1, "artery"], [1, 2, "artery"], [2, 3, "detour"], [3, 4, "artery"],
		[0, 2, "shortcut"], [4, 1, "valve"], [0, 4, "exit"]])
	var portal_issue := _problem(portals, OrganicaGridLayout.place(portals, 42), _stats())
	t.check(portal_issue.is_empty(), "CB31 grille : shortcut/valve/exit sans chemin ; artère vers sortie intacte (%s)" % portal_issue)

	# Décision générale : pas seulement le motif triangulaire du générateur actuel.
	var pentagon := _plan(5, [[0, 1, "artery"], [1, 2, "artery"], [2, 3, "artery"], [3, 4, "artery"], [4, 0, "detour"]])
	var placed_pentagon := OrganicaGridLayout.place(pentagon, 71)
	var pentagon_stats := _stats()
	var pentagon_issue := _problem(pentagon, placed_pentagon, pentagon_stats)
	t.check(pentagon_issue.is_empty() and pentagon_stats["corridors"] == 1
		and placed_pentagon["links"][4]["corridor_id"] >= 5,
		"CB31 grille : boucle de cinq réparée sur le détour, toujours sans portail (%s)" % pentagon_issue)

	var bad := [
		["tableaux absents", {}],
		["entrée invalide", _with(_plan(2, [[0, 1, "artery"]]), "entry", -1)],
		["entrée et sortie confondues", _with(_plan(2, [[0, 1, "artery"]]), "exit", 0)],
		["salle invalide", _with(_plan(2, [[0, 1, "artery"]]), "rooms", [{}, 1])],
		["extrémité hors plan", _plan(2, [[0, 2, "artery"]])],
		["boucle", _plan(2, [[0, 0, "artery"]])],
		["type inconnu", _plan(2, [[0, 1, "fake"]])],
		["doublon inversé", _plan(2, [[0, 1, "artery"], [1, 0, "detour"]])],
		["salle isolée", _plan(3, [[0, 1, "artery"]])],
	]
	for silent_case: Array in bad:
		var plan: Dictionary = silent_case[1]
		var before := var_to_str(plan)
		var out := OrganicaGridLayout.place(plan, 0, 0)
		t.check(out.get("ok", null) is bool and not out["ok"] and out.get("error", null) is String
			and not String(out["error"]).is_empty() and _no_partial(out, "rooms") and _no_partial(out, "links")
			and var_to_str(plan) == before,
			"CB31 grille : refus sans plan partiel / %s" % silent_case[0])


func _no_partial(out: Dictionary, key: String) -> bool:
	return not out.has(key) or (out[key] is Array and (out[key] as Array).is_empty())


func _stats() -> Dictionary:
	return {"valid": 0, "left": 0, "right": 0, "up": 0, "down": 0, "corridors": 0, "triangles": 0,
		"width_max": 0, "height_max": 0, "width_sum": 0, "height_sum": 0, "two_cells": 0,
		"layouts_with_two_cells": 0, "fallbacks": 0}


func _plan(n: int, inputs: Array) -> Dictionary:
	var rooms: Array[Dictionary] = []
	var links: Array[Dictionary] = []
	for i: int in range(n):
		rooms.append({"heart": &""})
	for edge: Array in inputs:
		links.append({"from": edge[0], "to": edge[1], "kind": StringName(edge[2])})
	return {"entry": 0, "exit": n - 1, "rooms": rooms, "links": links}


func _with(plan: Dictionary, key: String, data: Variant) -> Dictionary:
	plan[key] = data
	return plan


func _unit_step(a: Vector2i, b: Vector2i) -> bool:
	var d := a - b
	return absi(d.x) + absi(d.y) == 1


func _pair(a: int, b: int) -> Vector2i:
	return Vector2i(mini(a, b), maxi(a, b))


func _problem(plan: Dictionary, out: Dictionary, stats: Dictionary) -> String:
	if not out.get("ok", null) is bool or not out["ok"]:
		return "échec de placement (%s)" % str(out.get("error", "sans motif"))
	if not (out.get("rooms") is Array and out.get("links") is Array and out.get("bounds") is Rect2i
			and out.get("attempt") is int and out["attempt"] >= 0):
		return "métadonnées d'implantation"
	var rooms: Array = out["rooms"]
	var links: Array = out["links"]
	var logical_rooms: int = (plan["rooms"] as Array).size()
	var logical_links: Array = plan["links"]
	if logical_rooms <= 0 or rooms.size() < logical_rooms or links.size() != logical_links.size():
		return "salles ou liens logiques manquants"
	var owner: Dictionary = {}
	var corridor_ids: Dictionary = {}
	var two_cells := 0
	var minimum := Vector2i.ZERO
	var maximum := Vector2i.ZERO
	for id: int in range(rooms.size()):
		var record: Variant = rooms[id]
		var corridor := id >= logical_rooms
		if not (record is Dictionary and record.get("id") is int and record["id"] == id
				and record.get("corridor") is bool and record["corridor"] == corridor and record.get("cells") is Array):
			return "salle %d : enregistrement ou index invalide" % id
		var cells: Array = record["cells"]
		if cells.is_empty() or cells.size() > 2:
			return "salle %d : surface non bornée (%d cases)" % [id, cells.size()]
		for cell: Variant in cells:
			if not cell is Vector2i or owner.has(cell):
				return "salle %d : mauvais type ou chevauchement en %s" % [id, str(cell)]
			owner[cell] = id
			minimum = minimum.min(cell)
			maximum = maximum.max(cell)
		if corridor:
			if cells.size() != 1 or not record.get("seed") is int or not record.get("source_link") is int \
					or not record.get("has_encounter") is bool or record["has_encounter"] \
					or not record.get("has_reward") is bool or record["has_reward"]:
				return "couloir %d : taille, provenance, rencontre ou récompense" % id
			var source: int = record["source_link"]
			if source < 0 or source >= links.size() or corridor_ids.has(source):
				return "couloir %d : lien source invalide ou dupliqué" % id
			corridor_ids[source] = id
		elif cells.size() == 2:
			two_cells += 1
			if not _unit_step(cells[0], cells[1]):
				return "salle %d : cases intérieures non adjacentes" % id

	if owner.get(Vector2i.ZERO, -1) != plan["entry"]:
		return "hall absent de l'origine"
	var width := maximum.x - minimum.x + 1
	var height := maximum.y - minimum.y + 1
	if width > HORIZONTAL_LIMIT or height > VERTICAL_LIMIT or out["bounds"] != Rect2i(minimum, Vector2i(width, height)):
		return "étendue ou rectangle incorrect %s / %dx%d" % [str(out["bounds"]), width, height]
	var ordinary_edges: Dictionary = {}
	var directions := {"left": 0, "right": 0, "up": 0, "down": 0}
	var seen_corridors: Dictionary = {}
	for index: int in range(links.size()):
		var got: Variant = links[index]
		var want: Dictionary = logical_links[index]
		if not (got is Dictionary and got.get("from") is int and got.get("to") is int
				and (got.get("kind") is String or got.get("kind") is StringName) and got["from"] == want["from"]
				and got["to"] == want["to"] and String(got["kind"]) == String(want["kind"])
				and got.get("path") is Array and got.get("corridor_id") is int):
			return "lien %d : ordre, sens, type ou chemin changé" % index
		var path: Array = got["path"]
		var corridor_id: int = got["corridor_id"]
		if PORTAL_KINDS.has(String(want["kind"])):
			if not path.is_empty() or corridor_id != -1 or corridor_ids.has(index):
				return "lien %d : portail devenu chemin physique" % index
			continue
		if path.size() not in [2, 3]:
			return "lien %d : chemin physique absent ou mauvais nombre de cases" % index
		for cell: Variant in path:
			if not cell is Vector2i:
				return "lien %d : type de case hors grille" % index
		if owner.get(path.front(), -1) != want["from"] or owner.get(path.back(), -1) != want["to"]:
			return "lien %d : extrémités hors des bonnes salles" % index
		if path.size() == 3:
			if corridor_id < logical_rooms or owner.get(path[1], -1) != corridor_id \
					or corridor_ids.get(index, -1) != corridor_id or seen_corridors.has(corridor_id):
				return "lien %d : cellule médiane sans couloir unique propre" % index
			seen_corridors[corridor_id] = true
		elif corridor_id != -1 or corridor_ids.has(index):
			return "lien %d : couloir déclaré mais non parcouru" % index
		ordinary_edges[_pair(want["from"], want["to"])] = path.size()
		for i: int in range(1, path.size()):
			if not _unit_step(path[i - 1], path[i]):
				return "lien %d : pas non adjacent" % index
			var direction: Vector2i = path[i] - path[i - 1]
			var key := "left" if direction.x < 0 else ("right" if direction.x > 0 else ("up" if direction.y < 0 else "down"))
			directions[key] += 1
	if seen_corridors.size() != corridor_ids.size():
		return "couloir orphelin"

	# Les triangles sont recomptés sur les liens physiques, sans connaître la logique du placeur.
	var triangles := 0
	for a: int in range(logical_rooms):
		for b: int in range(a + 1, logical_rooms):
			if not ordinary_edges.has(Vector2i(a, b)):
				continue
			for c: int in range(b + 1, logical_rooms):
				if not ordinary_edges.has(Vector2i(a, c)) or not ordinary_edges.has(Vector2i(b, c)):
					continue
				triangles += 1
				var lengths := [ordinary_edges[Vector2i(a, b)], ordinary_edges[Vector2i(a, c)], ordinary_edges[Vector2i(b, c)]]
				if not lengths.has(3):
					return "triangle %d-%d-%d sans case couloir" % [a, b, c]
	stats["valid"] += 1
	for key: String in directions:
		stats[key] += directions[key]
	stats["corridors"] += seen_corridors.size()
	stats["triangles"] += triangles
	stats["two_cells"] += two_cells
	stats["layouts_with_two_cells"] += int(two_cells > 0)
	stats["fallbacks"] += int(int(out["attempt"]) > 0)
	stats["width_max"] = maxi(stats["width_max"], width)
	stats["height_max"] = maxi(stats["height_max"], height)
	stats["width_sum"] += width
	stats["height_sum"] += height
	return ""
