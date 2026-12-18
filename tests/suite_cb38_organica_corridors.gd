extends RefCounted

const ARENA := preload("res://scenes/arena/test_arena.tscn")


func run(t: Node) -> void:
	var model := OrganicaState.begin(51803)
	var arena: TestArena = ARENA.instantiate()
	var mount := OrganicaBlockMount.new()
	arena.add_child(mount)
	t.check(mount.setup(model), "CB38 couloir : plan déterministe reconstruit")
	arena.organica_block_mount = mount
	var sample := {}
	for link: Dictionary in mount.layout["links"]:
		if link["corridor_id"] >= 0:
			sample = link
			break
	t.check(not sample.is_empty(), "CB38 couloir : témoin non vide")
	if sample.is_empty():
		arena.free()
		return
	var corridor: int = sample["corridor_id"]
	var source: int = sample["from"]
	var target: int = sample["to"]
	var fake := {"seed": model.run_seed(), "slots": {1: {corridor: true, source: true, -1: true}, 2: {corridor: false}}}
	var read := arena._block_read_corridors(fake, mount)
	t.check(read.get(1) == {corridor: true} and read.get(2) == {},
		"CB38 couloir : reprise du seul couloir réellement vu par la bonne place")
	fake["seed"] += 1
	t.check(arena._block_read_corridors(fake, mount).is_empty(), "CB38 couloir : une autre graine ne transmet aucune découverte")
	var layout := OrganicaMinimapProjection.layout_for_seed(model.run_seed())
	var chart := {"rooms": {source: {}, target: {}}, "connections": [{"from": source, "to": target}],
		"current": corridor, "block_corridors": {}}
	var hidden := OrganicaMinimapProjection.project(layout, chart)
	t.check((hidden["rooms"] as Array).size() == 2 and hidden["passages"].is_empty(),
		"CB38 couloir : des extrémités connues ne dessinent pas un couloir non visité")
	chart["block_corridors"] = read[1]
	var seen := OrganicaMinimapProjection.project(layout, chart)
	var drawn := false
	for rec: Dictionary in seen["rooms"]:
		drawn = drawn or (rec["id"] == corridor and rec["current"] == true)
	t.check(drawn and (seen["passages"] as Array).size() == 1,
		"CB38 couloir : la case durable est visible, courante et reliée après passage")
	arena.free()
