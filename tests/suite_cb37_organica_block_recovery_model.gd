extends RefCounted
## Contrat du snapshot (l'arrivée physique et la caméra sont dans leur banc séparé).
## godot --headless --path . --fixed-fps 60 res://tests/test_runner.tscn -- --only=res://tests/suite_cb37_organica_block_recovery_model.gd
const Model := preload("res://scripts/run/organica_block_recovery.gd")


func run(t: Node) -> void:
	var dir := "user://cb37-modele-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var path := SaveStore.recovery_path(dir)
	for seed_value: int in [7, 42, 51803]:
		var organica := OrganicaState.begin(seed_value)
		if organica == null:
			t.check(false, "CB37 modèle : graine Organica %d" % seed_value)
			continue
		var state := organica.to_dict()
		var count: int = state["plan"]["rooms"].size()
		var room_one := (int(state["plan"]["entry"]) + 1) % count
		var room_two := (room_one + 1) % count
		var positions := {1: {"room": room_one, "feet": Vector2(70.125, 220.5)},
			2: {"room": room_two, "feet": Vector2(86.375, 95.75)}}
		var old := {"sector": BiomeLayout.ORGANICA_WAITING, "entry": "arrival", "mode": "host",
			"run": {"organica": state}, "heroes": {1: {"hero": &"sabreur"}, 2: {"hero": &"mage"}}}
		var snapshot := old.duplicate(true)
		t.check(not Model.stamp(snapshot, false, true, count, positions)
			and not Model.stamp(snapshot, true, false, count, positions) and snapshot == old,
			"CB37 %d : OFF et acteur non autoritaire ne changent aucun octet du modèle" % seed_value)
		t.check(SaveStore.write(path, "reprise", snapshot), "CB37 %d : ancien point réellement écrit" % seed_value)
		var digest := FileAccess.get_sha256(path)
		var legacy := SaveStore.read(path, "reprise")
		t.check(Model.inspect(legacy, true, count)["status"] == "legacy"
			and Model.inspect(legacy, false, count)["status"] == "legacy"
			and legacy["sector"] == BiomeLayout.ORGANICA_WAITING and FileAccess.get_sha256(path) == digest,
			"CB37 %d : ancienne reprise lisible, aucun changement de fichier ni de seuil" % seed_value)
		t.check(Model.stamp(snapshot, true, true, count, positions)
			and snapshot[Model.FIELD]["version"] == 1 and snapshot[Model.FIELD]["seed"] == seed_value,
			"CB37 %d : nouvelle version liée à la graine Organica et au plan validé" % seed_value)
		var normalized := snapshot.duplicate(true)
		normalized.erase(Model.FIELD)
		t.check(normalized == old and SaveStore.write(path, "reprise", snapshot),
			"CB37 %d : écriture additive, aucun changement de l'ancien corps" % seed_value)
		var persisted := SaveStore.read(path, "reprise")
		var checked := Model.inspect(persisted, true, count)
		t.check(checked["status"] == "ok" and checked["slots"] == positions
			and checked["slots"][1]["room"] != checked["slots"][2]["room"],
			"CB37 %d : disque relu à deux places, pièces et coordonnées fractionnaires exactes" % seed_value)
		var asked: Array = []
		var preferred: Vector2 = Model.choose_safe(checked, 2, func(room: int, feet: Vector2) -> Vector2:
			asked.append([room, feet])
			return feet + Vector2(0, -8))
		t.check(asked == [[room_two, positions[2]["feet"]]] and preferred == positions[2]["feet"] + Vector2(0, -8)
			and Model.choose_safe(checked, 1, func(_room: int, _feet: Vector2) -> Vector2: return Vector2.INF) == Vector2.INF,
			"CB37 %d : seule la validation autoritaire de placement décide des pieds" % seed_value)
		var calls: Array = []
		var selector := func(room: int, feet: Vector2) -> Vector2:
			calls.append([room, feet])
			return Vector2.INF
		t.check(Model.choose_safe({"status": "blocked", "slots": positions}, 1, selector) == Vector2.INF
			and Model.choose_safe(checked, 3, selector) == Vector2.INF
			and Model.choose_safe(checked, 1, Callable()) == Vector2.INF and calls.is_empty(),
			"CB40 %d : codec refusé, place absente et callback absent sans faux placement" % seed_value)
		t.check(Model.choose_safe(checked, 1, selector) == Vector2.INF
			and calls == [[room_one, positions[1]["feet"]]],
			"CB40 %d : refus explicite du terrain capturé sans repli portail" % seed_value)
		digest = FileAccess.get_sha256(path)
		t.check(Model.inspect(persisted, false, 0)["status"] == "blocked" and FileAccess.get_sha256(path) == digest,
			"CB37 %d : nouvelle reprise avec option OFF refusée intacte" % seed_value)
		var wrong := persisted.duplicate(true)
		wrong[Model.FIELD]["version"] = Model.VERSION + 1
		var bad_version: bool = Model.inspect(wrong, true, count)["status"] == "blocked"
		wrong = persisted.duplicate(true)
		wrong[Model.FIELD]["seed"] = seed_value + 1
		var bad_seed: bool = Model.inspect(wrong, true, count)["status"] == "blocked"
		wrong = persisted.duplicate(true)
		wrong[Model.FIELD]["slots"][2]["room"] = count
		t.check(bad_version and bad_seed and Model.inspect(wrong, true, count)["status"] == "blocked"
			and Model.inspect(persisted, true, count - 1)["status"] == "blocked" and FileAccess.get_sha256(path) == digest,
			"CB37 %d : futur format, autre graine, mauvaise salle et plan divergent refusés" % seed_value)
		checked["slots"][1]["room"] = count
		t.check(persisted[Model.FIELD]["slots"][1]["room"] == room_one,
			"CB37 %d : la lecture renvoie une copie indépendante" % seed_value)
		var one := old.duplicate(true)
		one["mode"] = "solo"
		one["heroes"].erase(2)
		t.check(not Model.stamp(one, true, true, count, positions)
			and Model.stamp(one, true, true, count, {1: positions[1]})
			and Model.inspect(one, true, count)["slots"].size() == 1,
			"CB37 %d : solo n'accepte et ne relit que sa place" % seed_value)
	SaveStore.clear(path)
