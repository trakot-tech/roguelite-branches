extends RefCounted

const ARENA := preload("res://scenes/arena/test_arena.tscn")


func run(t: Node) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(640, 360)
	vp.world_2d = World2D.new()
	t.add_child(vp)
	var arena: TestArena = ARENA.instantiate()
	arena.net_config = {"mode": "solo", "save_dir": ""}
	vp.add_child(arena)
	var model := OrganicaState.begin(51803)
	var mount := OrganicaBlockMount.new()
	arena.add_child(mount)
	t.check(mount.setup(model), "CB37 autorité : plan terrain et rencontres montables")
	arena.organica_block_mount = mount
	var seams: Array = OrganicaGridTerrain.compile(mount.layout)["seams"]
	var seam := {}
	for candidate: Dictionary in seams:
		if candidate["a"].y == candidate["b"].y:
			seam = candidate
			break
	t.check(not seam.is_empty(), "CB37 autorité : un vrai raccord latéral")
	if not seam.is_empty():
		_cross_jitter(t, arena, mount, seam)
	_common_mount(t, mount)
	arena._clear_organica_block()
	vp.queue_free()
	await t.get_tree().process_frame


func _cross_jitter(t: Node, arena: TestArena, mount: OrganicaBlockMount, seam: Dictionary) -> void:
	var x: Vector2i = seam["a"]
	var y: Vector2i = seam["b"]
	var boundary := OrganicaGridTerrain.cell_origin(Vector2i(maxi(x.x, y.x), x.y)) + Vector2(0, 159.9)
	var left := mount.stream.room_at(boundary - Vector2(16, 0))
	var right := mount.stream.room_at(boundary + Vector2(16, 0))
	t.check(left >= 0 and right >= 0 and left != right and mount.show_room(left),
		"CB37 autorité : les deux côtés sont des salles distinctes")
	arena._block_record_room(NetSync.HOST_SLOT, left)
	var hero := arena.hero_for_slot(NetSync.HOST_SLOT)
	var stable := true
	for dx: float in [-3.0, 2.0, -0.5, 6.0, 0.1, -6.5]:
		hero.global_position = boundary + Vector2(dx, 0)
		stable = stable and arena._block_stable_room(hero, left) == left
	t.check(stable, "CB37 autorité : six oscillations sur le seuil ne font pas clignoter la salle")
	hero.global_position = boundary + Vector2(14.0, 0)
	var confirmed := arena._block_stable_room(hero, left)
	t.check(confirmed == right, "CB37 autorité : le pied entier franchit le seuil")
	arena._block_record_room(NetSync.HOST_SLOT, confirmed)
	hero.global_position = boundary + Vector2(-4.0, 0)
	t.check(arena._block_stable_room(hero, confirmed) == right
		and arena._block_room_for_slot(NetSync.HOST_SLOT) == right,
		"CB37 autorité : même hystérésis après le changement")


func _common_mount(t: Node, mount: OrganicaBlockMount) -> void:
	var joined := false
	for link: Dictionary in mount.layout["links"]:
		var id: int = link["corridor_id"]
		if id < 0:
			continue
		var one: int = link["from"]
		var two: int = link["to"]
		if two in mount.stream.zone_for(one):
			continue
		var result := TestArena._block_recovery_focus(mount.stream, {1: {"room": one}, 2: {"room": two}})
		var loaded := mount.stream.zone_for(result)
		joined = result >= 0 and result != one and one in loaded and two in loaded
		break
	t.check(joined, "CB37 reprise : deux ancres de part et d’autre d’un couloir gardées ensemble")
