extends RefCounted

const TERRAIN: GDScript = preload("res://scripts/run/organica_terrain.gd")


func run(t: Node) -> void:
	var started := Time.get_ticks_msec()
	var trial: OrganicaTerrain = TERRAIN.new()
	var generated := true
	for run_seed: int in [-42, 0, 7, 51803, 2147483647]:
		if not trial.build(run_seed):
			t.check(false, "GEN-02 · génération du terrain, graine %d" % run_seed)
			return
		var plan: Dictionary = trial.state["plan"]
		var rooms: Array = trial.state["rooms"]
		generated = generated and rooms.size() == plan["rooms"].size()
		for room: Dictionary in rooms:
			generated = generated and not room["solid"].is_empty() and room["platforms"].is_empty()
			for feet: Vector2 in room["entries"].values():
				generated = generated and TERRAIN.can_exit(room, feet)
		generated = generated and _gates_match(plan, rooms)
	t.check(generated, "GEN-02 · chaque salle des cinq graines a des collisions et des seuils praticables pour les trois héros")
	_test_contractions(t, trial)
	print("Organica lot 3 : %d ms" % (Time.get_ticks_msec() - started))


func _test_contractions(t: Node, trial: OrganicaTerrain) -> void:
	var initial_plan: Dictionary = trial.state["plan"]
	var logical_rooms: Array = initial_plan["rooms"]
	var hearts: Array[int] = []
	for room_id: int in range(logical_rooms.size()):
		if logical_rooms[room_id].get("heart", &"") != &"":
			hearts.append(room_id)
	var heart_room: int = hearts[0]
	var other_room: int = initial_plan["exit"]
	var occupants: Array[Dictionary] = [
		{"room": heart_room, "feet": Vector2(37.25, 160)},
		{"room": other_room, "feet": Vector2(423.75, 160)},
	]
	var before: Array = trial.state["rooms"]
	t.check(_duo_can_exit(before, occupants), "GEN-02 · les deux positions initiales ont accès à toutes leurs sorties")
	t.check(not trial.apply_contraction(occupants), "GEN-03 · l’annonce précède le remplacement")
	var announcement := trial.announce_contraction(heart_room)
	t.check(not announcement.is_empty() and trial.state["rooms"] == before and trial.state["plan"] == initial_plan,
		"GEN-03 · l’annonce laisse les collisions et les liens en place")

	var airborne: Array = occupants.duplicate(true)
	airborne[1]["feet"] = Vector2(423.75, 120)
	t.check(not trial.apply_contraction(airborne) and trial.pending_room == heart_room and trial.state["rooms"] == before,
		"GEN-03 · position en l’air : report, puis nouvel examen des positions")
	if not trial.apply_contraction(occupants):
		t.check(false, "GEN-03 · repli sûr pour le héros au bord de la paroi")
		return
	var current: Array = trial.state["rooms"]
	var new_plan: Dictionary = trial.state["plan"]
	var old_grid: TerrainGrid = before[heart_room]["terrain"]
	var new_grid: TerrainGrid = current[heart_room]["terrain"]
	t.check(new_grid.cells != old_grid.cells and current[heart_room]["solid"] != before[heart_room]["solid"]
		and new_plan["links"] != initial_plan["links"] and new_plan["rooms"] == logical_rooms,
		"GEN-03 · la même contraction modifie les collisions et le sens d’un lien, avec des salles stables")
	t.check(_duo_can_exit(current, occupants) and _gates_match(new_plan, current)
		and OrganicaLayout.validate(new_plan).is_empty() and int(current[heart_room]["room_terrain"]["passage"]) < 2,
		"GEN-03 · le repli garde les deux appuis et les issues locales et globales")
	t.check(trial.announce_contraction(heart_room).is_empty(),
		"GEN-03 · un cœur déjà détruit ne déclenche pas une seconde contraction")

	var attempts: Array[int] = []
	var inject := func(variant_id: int, grid: TerrainGrid) -> void:
		attempts.append(variant_id)
		if variant_id >= 2:
			grid.cells.fill(TerrainGrid.SOLID)
	var next_room: int = hearts[1]
	var next_announcement := trial.announce_contraction(next_room)
	var block_both := func(_variant_id: int, grid: TerrainGrid) -> void:
		grid.cells.fill(TerrainGrid.SOLID)
	t.check(not trial.apply_contraction(occupants, block_both) and trial.pending_room == next_room
		and trial.state["rooms"] == current and trial.state["plan"] == new_plan,
		"GEN-03 · deux refus laissent les collisions et les liens en place")
	var fallback_ok := trial.apply_contraction(occupants, inject)
	t.check(not next_announcement.is_empty() and fallback_ok and attempts.size() == 2,
		"GEN-03 · une salle bouchée est refusée avant le choix d’une autre variante")
	t.check(_duo_can_exit(trial.state["rooms"], occupants) and trial.state["destroyed"].size() == 2,
		"GEN-03 · après le repli, les deux héros peuvent sortir et les deux destructions sont conservées")
	for index: int in range(2, hearts.size()):
		var message := trial.announce_contraction(hearts[index])
		t.check(not message.is_empty() and trial.apply_contraction(occupants),
			"GEN-03 · la destruction suivante transforme encore le terrain et les liens")


func _duo_can_exit(rooms: Array, occupants: Array[Dictionary]) -> bool:
	for occupant: Dictionary in occupants:
		if not TERRAIN.can_exit(rooms[occupant["room"]], occupant["feet"]):
			return false
	return true


func _gates_match(plan: Dictionary, rooms: Array) -> bool:
	var expected := 1 # Sortie externe de l'essai.
	var actual := 0
	for room: Dictionary in rooms:
		actual += room["gates"].size()
	for link: Dictionary in plan["links"]:
		var source: int = link["from"]
		var target: int = link["to"]
		var reversible: bool = link["kind"] != &"valve"
		expected += 2 if reversible else 1
		if not _has_gate(rooms[source], target) or _has_gate(rooms[target], source) != reversible:
			return false
		if not rooms[target]["entries"].has("organica_%d" % source):
			return false
	return actual == expected


func _has_gate(room: Dictionary, target: int) -> bool:
	for gate: Dictionary in room["gates"]:
		if gate["to"] == StringName("organica_%d" % target):
			return true
	return false
