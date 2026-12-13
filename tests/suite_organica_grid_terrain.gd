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
			if not _supports_are_anchored(grid, index["openings"][cell].has(Vector2i.DOWN)):
				issues.append("appui flottant %s %d" % [cell, seed_value])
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
			"CB38 · %s monte deux puits par les appuis ancrés et redescend sans dégât (%s)" % [data.hero_id, local_results])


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


func _supports_are_anchored(grid: TerrainGrid, bridge: bool) -> bool:
	# La roche entière doit appartenir à un massif relié au cadre. Les seules
	# surfaces traversables sont au y=160 et rejoignent la roche des deux côtés.
	var seen := {}
	var pending: Array[Vector2i] = []
	for y: int in grid.height:
		for x: int in grid.width:
			if (x in [0, grid.width - 1] or y in [0, grid.height - 1]) and grid.is_solid(x, y):
				var at := Vector2i(x, y)
				seen[at] = true
				pending.append(at)
	while not pending.is_empty():
		var a: Vector2i = pending.pop_back()
		for d: Vector2i in OrganicaGridLayout.DIRECTIONS:
			var b := a + d
			if grid.in_bounds(b.x, b.y) and not seen.has(b) and grid.get_cell(b.x, b.y) == TerrainGrid.SOLID:
				seen[b] = true
				pending.append(b)
	for y: int in grid.height:
		for x: int in grid.width:
			var value := grid.get_cell(x, y)
			if value == TerrainGrid.SOLID and not seen.has(Vector2i(x, y)):
				return false
			if value == TerrainGrid.ONE_WAY and (not bridge or y != 20 or x < 27 or x >= 37):
				return false
	if bridge:
		return grid.is_solid(26, 20) and grid.is_solid(37, 20)
	return true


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


func _install(parent: Node2D, dir: Vector2i, count: int = 2) -> void:
	var layout := {"ok": true, "rooms": [], "links": []}
	for i: int in count:
		layout["rooms"].append({"id": i, "cells": [dir * i]})
		if i > 0:
			layout["links"].append({"kind": &"artery", "from": i - 1, "to": i,
				"corridor_id": -1, "path": [dir * (i - 1), dir * i]})
	var index := Geometry.compile(layout)
	for i: int in count:
		var cell := dir * i
		var chunk := Node2D.new()
		chunk.position = Geometry.cell_origin(cell)
		parent.add_child(chunk)
		var g := Geometry.cell_grid(index, cell, posmod(i + 1, 4))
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
	_install(vertical, Vector2i.DOWN, 3)
	var shaft_x := 256.0
	var climber := _new_hero(vertical, data, Geometry.safe_feet() + Geometry.cell_origin(Vector2i.DOWN * 2))
	await t._frames(3)
	var before_hp := climber.health.hp
	var reached_shaft := await _walk_to(t, climber, shaft_x)
	var positions: Array[Vector2] = []
	var ascent := reached_shaft
	for offset_y: int in [208, 0]:
		var steps: Array[Vector2] = [Vector2(272, 328 + offset_y), Vector2(240, 280 + offset_y),
			Vector2(272, 232 + offset_y), Vector2(240, 192 + offset_y), Vector2(256, 160 + offset_y)]
		for goal: Vector2 in steps:
			var reached := await _leap_to(t, climber, goal)
			positions.append(climber.position)
			ascent = ascent and reached
			if not reached:
				break
		if not ascent:
			break
	var descent := false
	if ascent:
		var upper_left := await _walk_to(t, climber, Geometry.safe_feet().x)
		var upper_right := await _walk_to(t, climber, 320.0)
		var returned_to_shaft := await _walk_to(t, climber, shaft_x)
		ascent = ascent and upper_left and upper_right and returned_to_shaft
		var drops := 0
		for expected_y: float in [368.0, 576.0]:
			if not await _drop_in_axis(t, climber, expected_y):
				break
			drops += 1
		var arrived := await _walk_to(t, climber, Geometry.safe_feet().x)
		descent = drops == 2 and arrived
	var end_y := climber.position.y
	var safe := climber.health.hp == before_hp
	await t._cleanup(vertical)
	return {"aller": outbound, "retour": inbound, "monte": ascent, "descend": descent,
		"sain": safe, "appuis": positions, "pieds_fin_y": end_y}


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


func _leap_to(t: Node, h: Hero, target: Vector2) -> bool:
	h.intent.aim.y = 0.0
	h.intent.jump_pressed = true
	h.intent.jump_held = true
	h.intent.move = 0.0
	var cleared_lip := false
	for i: int in 85:
		await t.get_tree().physics_frame
		# Quitter l'aplomb du rebord de départ puis aborder la prochaine corniche par son nez.
		cleared_lip = cleared_lip or h.position.y <= target.y - 2.0
		var waypoint := target.x if cleared_lip else 256.0
		h.intent.move = clampf((waypoint - h.position.x) / 8.0, -1.0, 1.0)
		if i > 3 and h.is_on_floor():
			h.intent.move = 0.0
			h.intent.jump_held = false
			return absf(h.position.y - target.y) < 1.0 and absf(h.position.x - target.x) < 12.0
	h.intent.move = 0.0
	h.intent.jump_held = false
	return false


func _drop_in_axis(t: Node, h: Hero, target_y: float) -> bool:
	h.intent.aim.y = 1.0
	h.intent.jump_pressed = true
	h.intent.jump_held = false
	h.intent.move = 0.0
	for i: int in 100:
		await t.get_tree().physics_frame
		if i > 3 and h.is_on_floor():
			return absf(h.position.y - target_y) < 1.0
	return false
