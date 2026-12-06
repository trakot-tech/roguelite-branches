extends RefCounted


func run(t: Node) -> void:
	var hero := Hero.new()
	var gate := SectorGate.new()
	for plan: Dictionary in [BiomeLayout.build_cretes(2), BiomeLayout.build_cretes(3),
			BiomeLayout.build_cretes(2, [])]:
		for room_id: StringName in plan["rooms"]:
			var room := BiomeLayout.regional_room_def(room_id, plan)
			var entries: Dictionary = room.get("entries", {})
			var gates: Array = room.get("gates", [])
			t.check(not entries.is_empty() and not gates.is_empty(),
				"Crêtes : arrivées et seuils présents dans %s (variante %d)" % [room_id, plan["passage"]])
			for entry: String in entries:
				hero.position = entries[entry]
				for gate_data: Dictionary in gates:
					gate.setup(gate_data)
					t.check(hero.position.is_finite() and not gate.contains(hero),
						"Crêtes : arrivée %s hors du seuil %s dans %s (variante %d)"
						% [entry, gate.id(), room_id, plan["passage"]])
	gate.free()
	hero.free()
