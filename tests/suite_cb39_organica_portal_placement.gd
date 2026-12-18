extends RefCounted


func run(t: Node) -> void:
	var types := {"shortcut": 0, "valve": 0, "exit": 0}
	var failures: Array = []
	var contracted := 0
	var swept: Array[int] = [1, 7, 33, 51803, 91827, 2047]
	for seed: int in swept:
		var state := OrganicaState.begin(seed)
		var grid_plan := OrganicaGridLayout.place(OrganicaLayout.generate(seed), seed)
		for phase: int in [0, 1]:
			for room: Dictionary in grid_plan["rooms"]:
				if room["corridor"]:
					continue
				for gate: Dictionary in state.room_definition(room["id"])["gates"]:
					var destination := TestArena._organica_room_id(gate["to"])
					var kind := _kind(grid_plan, room["id"], destination, gate["to"])
					if kind == "":
						continue
					types[kind] += 1
					var rect: Rect2 = gate["rect"]
					var foot := Vector2(rect.get_center().x, rect.end.y)
					var to: Variant = state.room_definition(destination).get("entries", {}).get(gate["entry"])
					if not OrganicaBlockPortal.valid(state, room["id"], foot) or (destination >= 0
							and (not to is Vector2 or not OrganicaBlockPortal.valid(state, destination, to))):
						failures.append([seed, phase, room["id"], kind])
			if phase == 0:
				for room: Dictionary in grid_plan["rooms"]:
					if not room["corridor"] and state.standing_heart(room["id"]) != &"":
						state.announce_contraction(room["id"])
						if state.apply_pending({0: {"room": room["id"], "feet": Vector2(412, 160)}}):
							contracted += 1
						break
	t.check(contracted == swept.size() and types == {"shortcut": 24, "valve": 12, "exit": 12},
		"CB39 placement : chaque sens actif et type présent, avant et après tirage de contraction")
	t.check(failures.is_empty(), "CB39 placement : ancrages de départ et d’arrivée au sol dans le vrai bloc",
		{"gates": types, "failures": failures})


static func _kind(plan: Dictionary, room: int, other: int, destination: StringName) -> String:
	if destination == &"sortie":
		return "exit"
	for link: Dictionary in plan["links"]:
		if (room in [link["from"], link["to"]] and other in [link["from"], link["to"]]
				and String(link["kind"]) in ["shortcut", "valve", "exit"]):
			return String(link["kind"])
	return ""
