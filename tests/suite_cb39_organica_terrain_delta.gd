extends RefCounted

func run(t: Node) -> void:
	var model := OrganicaState.begin(51803)
	var arena_mount := OrganicaBlockMount.new()
	t.add_child(arena_mount)
	t.check(arena_mount.setup(model), "CB39 : plan et terrain réels")
	var heart_room := 4
	var endpoint := 11
	t.check(model.standing_heart(heart_room) != &"" and arena_mount.show_room(endpoint),
		"CB39 : cœur et extrémité de valve de la graine")
	var old_def := model.room_definition(endpoint)
	var old_zone := arena_mount.zone_node(endpoint)
	var old_skin := arena_mount.primary_skin(endpoint)
	var old_actors := arena_mount.zone_actors(endpoint)
	var old_beast := _beast(old_actors)
	t.check(old_beast != null and not model.announce_contraction(heart_room).is_empty(),
		"CB39 : témoin vivant avant mutation réelle")
	var outcome := _stage(model, endpoint)
	var new_def := model.room_definition(endpoint)
	t.check(not outcome.is_empty() and old_def["terrain"] == new_def["terrain"]
		and old_def["room_terrain"]["c"] != new_def["room_terrain"]["c"]
		and old_def["room_terrain"]["passage"] == new_def["room_terrain"]["passage"],
		"CB39 : la direction de valve change sans changement de grille")
	t.check(arena_mount.show_room(endpoint) and arena_mount.zone_node(endpoint) == old_zone
		and arena_mount.primary_skin(endpoint) == old_skin and arena_mount.zone_actors(endpoint) == old_actors
		and _beast(old_actors) == old_beast,
		"CB39 : valve seule préserve terrain, salle et faune, même instance")
	arena_mount.clear()
	arena_mount.queue_free()

	model = OrganicaState.begin(51803)
	var m := OrganicaBlockMount.new()
	t.add_child(m)
	t.check(m.setup(model) and m.show_room(heart_room), "CB39 : véritable salle du cœur montée")
	var zone := m.zone_node(heart_room)
	var actors := m.zone_actors(heart_room)
	var skin := m.primary_skin(heart_room)
	var beast := _beast(actors)
	var sibling := Node2D.new()
	zone.add_child(sibling)
	if beast == null:
		t.check(false, "CB39 : salle du cœur avec bête native")
		m.queue_free()
		return
	var before_passage: int = model.room_definition(heart_room)["room_terrain"]["passage"]
	var before_position := beast.position
	var damage := DamageInfo.make(5, &"cb39_stage")
	t.check(beast.receive_hit(damage, t) and beast.is_alive(), "CB39 : vrai dommage au témoin à conserver")
	var hp: int = beast.health.hp
	var phase := beast.phase
	var phase_time := beast.phase_time
	var grace := beast.grace
	var kills := model.bestiary.to_dict()
	model.announce_contraction(heart_room)
	outcome = _stage(model, heart_room)
	var changed: int = model.room_definition(heart_room)["room_terrain"]["passage"]
	t.check(not outcome.is_empty() and changed != before_passage, "CB39 : vraie variante différente")
	if outcome.is_empty():
		m.queue_free()
		return
	var normal_safe := m.can_apply_terrain_variant_changes()
	var hazard := _new_rock(m, heart_room, before_passage, changed)
	t.check(hazard.is_finite(), "CB39 : point dans la roche ajoutée trouvé sur les vraies grilles")
	if hazard.is_finite():
		beast.global_position = hazard + Vector2(0, 3)
		t.check(not m.can_apply_terrain_variant_changes(),
			"CB39 : une bête vivante recouverte par la roche ajoutée diffère la mutation")
		beast.phase = Enemy.Phase.DEAD
		t.check(m.can_apply_terrain_variant_changes(),
			"CB39 : même point, corps mort ne bloque pas la mutation")
		beast.phase = phase
		beast.position = before_position
	t.check(normal_safe and m.can_apply_terrain_variant_changes() and m.show_room(heart_room)
		and m.zone_node(heart_room) == zone and m.zone_actors(heart_room) == actors
		and m.primary_skin(heart_room) != skin and not skin.is_inside_tree() and sibling.get_parent() == zone,
		"CB39 : la vraie variante renouvelle une fois le terrain uniquement")
	t.check(_beast(actors) == beast and beast.position == before_position and beast.health.hp == hp
		and beast.phase == phase and beast.phase_time == phase_time and beast.grace == grace
		and model.bestiary.to_dict() == kills, "CB39 : IA, position, PV et registre exacts")
	var after := m.primary_skin(heart_room)
	t.check(m.show_room(heart_room) and m.primary_skin(heart_room) == after,
		"CB39 : un nouveau focus identique ne réapplique pas la mutation")
	m.queue_free()


func _stage(model: OrganicaState, destination: int) -> Dictionary:
	return model.stage_duo_contraction({1: {"room": destination,
		"feet": model.room_definition(destination)["entries"]["arrival"]}})


func _beast(container: Node) -> OrganicaBeast:
	for child: Node in container.get_children():
		if child is OrganicaBeast:
			return child
	return null


func _new_rock(m: OrganicaBlockMount, room: int, from: int, into: int) -> Vector2:
	for cell: Vector2i in m.stream.footprint(room):
		var before := OrganicaGridTerrain.cell_grid(m._geometry, cell, from)
		var after := OrganicaGridTerrain.cell_grid(m._geometry, cell, into)
		for y: int in range(5, 19):
			for x: int in range(2, 61):
				if before.get_cell(x, y) != TerrainGrid.SOLID and after.get_cell(x, y) == TerrainGrid.SOLID:
					return OrganicaGridTerrain.cell_origin(cell) + Vector2(x * 8 + 4, y * 8 + 4)
	return Vector2.INF
