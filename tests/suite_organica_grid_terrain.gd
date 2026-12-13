extends RefCounted

const Geometry := preload("res://scripts/run/organica_grid_terrain.gd")
const HERO_SCENE := preload("res://scenes/heroes/hero.tscn")
const HEROES: Array[HeroData] = [
	preload("res://data/heroes/sabreur.tres"),
	preload("res://data/heroes/mage.tres"),
	preload("res://data/heroes/faucheuse.tres"),
]


func run(t: Node) -> void:
	var checked := 0
	var edges := 0
	var open_vertical := 0
	var nonlinked_neighbors := 0
	var issues: Array[String] = []
	for seed_value: int in range(32):
		var plan := OrganicaLayout.generate(seed_value)
		var layout := OrganicaGridLayout.place(plan, seed_value)
		var index := Geometry.compile(layout)
		if index.is_empty():
			issues.append("compile %d" % seed_value)
			continue
		var witness := _wanted_edges(layout)
		if index["seams"].size() != witness.size():
			issues.append("seams %d" % seed_value)
			continue
		if not _reaches_all(index, Vector2i.ZERO):
			issues.append("hall %d" % seed_value)
			continue
		for cell: Vector2i in index["owners"]:
			var variant := posmod(seed_value + index["owners"][cell], 4)
			var grid := Geometry.cell_grid(index, cell, variant)
			if not _valid_cell(grid):
				issues.append("anchor/grid %s %d" % [cell, seed_value])
				continue
			for dir: Vector2i in OrganicaGridLayout.DIRECTIONS:
				var has_link := witness.has(_edge_key(cell, cell + dir))
				if has_link:
					edges += 1
					if dir.y != 0:
						open_vertical += 1
				elif index["owners"].has(cell + dir):
					nonlinked_neighbors += 1
				if not _exact_face(grid, dir, has_link):
					issues.append("edge %s %s %d" % [cell, dir, seed_value])
			checked += 1
	t.check(issues.is_empty() and checked > 150 and edges > 150 and open_vertical > 0 and nonlinked_neighbors > 0,
		"CB35 4b · 32 graines : hall relié, %d cases, %d bords réciproques, %d bords verticaux, %d voisins murés (%s)"
		% [checked, edges, open_vertical, nonlinked_neighbors, issues.slice(0, 5)])
	var internal := _pair(Vector2i.RIGHT, true)
	t.check(internal["seams"].size() == 1 and internal["seams"][0]["kind"] == &"internal"
		and _exact_face(Geometry.cell_grid(internal, Vector2i.ZERO, 3), Vector2i.RIGHT, true),
		"CB35 4b · salle double : une ouverture interne explicite")
	var forbidden := {"ok": true, "rooms": [{"id": 0, "cells": [Vector2i.ZERO]}, {"id": 1, "cells": [Vector2i.RIGHT]}],
		"links": [{"from": 0, "to": 1, "kind": &"shortcut", "path": [Vector2i.ZERO, Vector2i.RIGHT]}]}
	t.check(Geometry.compile(forbidden).is_empty(), "CB35 4b · portail incohérent refusé, pas de mur percé")
	for data: HeroData in HEROES:
		var local_results := await _run_hero(t, data)
		t.check(local_results["aller"] and local_results["retour"],
			"CB35 4b · %s traverse les deux vrais bords latéraux en marchant" % data.hero_id)
		t.check(local_results["monte"] and local_results["descend"] and local_results["sain"],
			"CB35 4b · %s monte avec sauts de base et redescend sans dégât avec bas+saut (%s)" % [data.hero_id, local_results])


func _edge_key(a: Vector2i, b: Vector2i) -> Vector4i:
	return Vector4i(a.x, a.y, b.x, b.y) if a < b else Vector4i(b.x, b.y, a.x, a.y)


func _wanted_edges(layout: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for room: Dictionary in layout["rooms"]:
		var cells: Array = room["cells"]
		if cells.size() == 2:
			out[_edge_key(cells[0], cells[1])] = true
	for link: Dictionary in layout["links"]:
		if link["kind"] not in [&"artery", &"detour"]:
			continue
		var path: Array = link["path"]
		for i: int in range(path.size() - 1):
			out[_edge_key(path[i], path[i + 1])] = true
	return out


func _reaches_all(index: Dictionary, start: Vector2i) -> bool:
	var seen := {start: true}
	var pending: Array[Vector2i] = [start]
	while not pending.is_empty():
		var a: Vector2i = pending.pop_back()
		for d: Vector2i in index["openings"].get(a, {}):
			var b := a + d
			if not seen.has(b):
				seen[b] = true
				pending.append(b)
	return seen.size() == index["owners"].size()


func _valid_cell(grid: TerrainGrid) -> bool:
	if grid == null or grid.width != 64 or grid.height != 26 or grid.origin != Vector2.ZERO:
		return false
	var foot := grid.to_cell(Geometry.safe_feet())
	return grid.get_cell(foot.x, foot.y) == TerrainGrid.SOLID and grid.get_cell(foot.x, foot.y - 4) == TerrainGrid.AIR


func _exact_face(grid: TerrainGrid, dir: Vector2i, linked: bool) -> bool:
	if dir.x != 0:
		for y: int in range(26):
			var open := linked and y >= 14 and y < 20
			if grid.get_cell(0 if dir.x < 0 else 63, y) != (TerrainGrid.AIR if open else TerrainGrid.SOLID):
				return false
	else:
		for x: int in range(64):
			var open := linked and x >= 27 and x < 37
			if grid.get_cell(x, 0 if dir.y < 0 else 25) != (TerrainGrid.AIR if open else TerrainGrid.SOLID):
				return false
	return true


func _pair(dir: Vector2i, internal: bool = false) -> Dictionary:
	if internal:
		return Geometry.compile({"ok": true, "rooms": [{"id": 0, "cells": [Vector2i.ZERO, dir]}], "links": []})
	return Geometry.compile({"ok": true, "rooms": [{"id": 0, "cells": [Vector2i.ZERO]}, {"id": 1, "cells": [dir]}],
		"links": [{"kind": &"artery", "from": 0, "to": 1, "corridor_id": -1, "path": [Vector2i.ZERO, dir]}]})


func _install(parent: Node2D, dir: Vector2i) -> void:
	var index := _pair(dir)
	for cell: Vector2i in [Vector2i.ZERO, dir]:
		var chunk := Node2D.new()
		chunk.position = Geometry.cell_origin(cell)
		parent.add_child(chunk)
		var g := Geometry.cell_grid(index, cell, 3 if cell == dir else 0)
		for r: Rect2 in g.merged_rects(TerrainGrid.SOLID):
			_add_block(chunk, r, false)
		for r: Rect2 in g.one_way_rects():
			_add_block(chunk, r, true)


func _add_block(parent: Node2D, rect: Rect2, one_way: bool) -> void:
	var body := StaticBody2D.new()
	body.collision_layer = Combat.PLATFORM_MASK if one_way else Combat.WORLD_MASK
	body.collision_mask = 0
	body.position = rect.get_center()
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	var collision := CollisionShape2D.new()
	collision.shape = shape
	collision.one_way_collision = one_way
	body.add_child(collision)
	parent.add_child(body)


func _new_hero(parent: Node2D, data: HeroData, foot: Vector2) -> Hero:
	var h := HERO_SCENE.instantiate() as Hero
	h.use_device_input = false
	h.data = data
	h.position = foot
	parent.add_child(h)
	return h


func _run_hero(t: Node, data: HeroData) -> Dictionary:
	var horizontal := Node2D.new()
	t.add_child(horizontal)
	_install(horizontal, Vector2i.RIGHT)
	var walker := _new_hero(horizontal, data, Vector2(448, 160))
	await t._frames(3)
	walker.intent.move = 1.0
	for i: int in 75:
		await t.get_tree().physics_frame
		if walker.position.x > 560.0:
			break
	var outbound := walker.position.x > 560.0 and absf(walker.position.y - 160) < 1.0 and walker.is_on_floor()
	walker.intent.move = -1.0
	for i: int in 75:
		await t.get_tree().physics_frame
		if walker.position.x < 465.0:
			break
	var inbound := walker.position.x < 465.0 and absf(walker.position.y - 160) < 1.0 and walker.is_on_floor()
	await t._cleanup(horizontal)

	var vertical := Node2D.new()
	t.add_child(vertical)
	_install(vertical, Vector2i.DOWN)
	var shaft_x := 256.0
	var climber := _new_hero(vertical, data, Geometry.safe_feet() + Geometry.cell_origin(Vector2i.DOWN))
	await t._frames(3)
	var before_hp := climber.health.hp
	var reached_shaft := await _walk_to(t, climber, shaft_x)
	var leaps := 0
	while climber.position.y > 161.0 and leaps < 7:
		if not await _jump_until_rest(t, climber, false):
			break
		leaps += 1
	var ascent := reached_shaft and climber.is_on_floor() and absf(climber.position.y - 160) < 1.0
	# Le haut de la montée débouche sur du sol utilisable des deux côtés.
	var upper_left := await _walk_to(t, climber, Geometry.safe_feet().x)
	var upper_right := await _walk_to(t, climber, 320.0)
	var returned_to_shaft := await _walk_to(t, climber, shaft_x)
	ascent = ascent and upper_left and upper_right and returned_to_shaft
	var drops := 0
	while climber.position.y < 367.0 and drops < 7:
		if not await _jump_until_rest(t, climber, true):
			break
		drops += 1
	var end_y := climber.position.y
	var descent := climber.is_on_floor() and absf(end_y - 368) < 1.0
	var arrived := await _walk_to(t, climber, Geometry.safe_feet().x)
	descent = descent and arrived
	var safe := climber.health.hp == before_hp
	await t._cleanup(vertical)
	return {"aller": outbound, "retour": inbound, "monte": ascent, "descend": descent,
		"sain": safe, "sauts": leaps, "descentes": drops, "pieds_fin_y": end_y}


func _walk_to(t: Node, h: Hero, x: float) -> bool:
	for i: int in 120:
		var dx := x - h.position.x
		h.intent.move = clampf(dx / 8.0, -1.0, 1.0)
		if absf(dx) < 0.8 and absf(h.velocity.x) < 8.0 and h.is_on_floor():
			h.intent.move = 0.0
			return true
		await t.get_tree().physics_frame
	h.intent.move = 0.0
	return false


func _jump_until_rest(t: Node, h: Hero, down: bool) -> bool:
	var before := h.position.y
	h.intent.aim.y = 1.0 if down else 0.0
	h.intent.jump_pressed = true
	h.intent.jump_held = not down
	await t.get_tree().physics_frame
	await t.get_tree().physics_frame
	h.intent.jump_pressed = false
	for i: int in 90:
		await t.get_tree().physics_frame
		if h.is_on_floor() and absf(h.position.y - before) > 4.0:
			h.intent.jump_held = false
			return true
	h.intent.jump_held = false
	return false
