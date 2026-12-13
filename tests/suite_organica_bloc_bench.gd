extends RefCounted

const BENCH := preload("res://scripts/bench/organica_block_bench.gd")


func run(t: Node) -> void:
	var bench := BENCH.new()
	t.add_child(bench)
	var seeds: Array[int] = [51803]
	var result: Dictionary = await bench.run(seeds, 4, 0)
	bench.queue_free()
	t.check(not result.has("error"), "Banc Organica : construction du bloc")
	if result.has("error"):
		return

	var path := "user://organica_bloc_test_%d.json" % Time.get_ticks_usec()
	var error := BENCH.write_report(result, path)
	t.check(error == OK, "Banc Organica : écriture du rapport")
	if error != OK:
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	DirAccess.remove_absolute(path)
	if not (parsed is Dictionary and parsed.get("cases") is Array and parsed["cases"].size() == 2):
		t.check(false, "Banc Organica : JSON lisible, deux scénarios")
		return

	var empty: Dictionary = parsed["cases"][0]
	var populated: Dictionary = parsed["cases"][1]
	var plan := OrganicaLayout.generate(seeds[0])
	var cells: Array = empty["room_cells"]
	var skipped: Array = empty["unplaced_detour_link"]
	var skipped_count := 0
	var occupied: Dictionary = {}
	for cell: Array in cells:
		occupied[Vector2i(int(cell[0]), int(cell[1]))] = true
	var adjacent: bool = occupied.size() == plan["rooms"].size()
	if adjacent:
		for link: Dictionary in plan["links"]:
			if link["kind"] in [&"artery", &"detour"]:
				# Le JSON relit les nombres en flottants : comparer en entiers.
				if link["kind"] == &"detour" and skipped.size() == 2 \
						and int(skipped[0]) == int(link["from"]) and int(skipped[1]) == int(link["to"]):
					skipped_count += 1
					continue
				var source: Array = cells[link["from"]]
				var target: Array = cells[link["to"]]
				adjacent = adjacent and absf(source[0] - target[0]) + absf(source[1] - target[1]) == 1
	t.check(adjacent and skipped_count == 1 and populated["room_cells"] == cells
		and populated["unplaced_detour_link"] == skipped,
		"Banc Organica : salles distinctes, artères et un raccord du détour adjacents")
	t.check(empty["tiles"] > 0 and empty["collision_shapes_terrain"] > 0
		and empty["tiles"] == populated["tiles"] and empty["collision_shapes_terrain"] == populated["collision_shapes_terrain"],
		"Banc Organica : décor et collisions présents dans les deux scénarios")
	t.check(empty["beasts_peak_sampled"] == 0 and populated["beasts_peak_sampled"] > 0
		and empty["frames"] == 4 and populated["frames"] == 4
		and empty.has("frame_p95_ms") and populated.has("static_memory_peak_bytes"),
		"Banc Organica : population et mesures sérialisées")
