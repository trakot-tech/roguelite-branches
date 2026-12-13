extends RefCounted

const CameraPolicy := preload("res://scripts/arena/organica_block_camera.gd")
const VIS := Vector2(320, 180)
const DT := 1.0 / 60.0


func run(t: Node) -> void:
	var policy := CameraPolicy.new()
	var cells: Array[Vector2i] = [Vector2i.ZERO]
	var first := policy.step(cells, VIS, Vector2(505, 197), DT)
	t.check(first == Vector2(352, 118) and _covered(cells, first),
		"CB37 caméra : case isolée, zoom entier et cadrage sans dépasser")
	cells = [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN]
	policy.reanchor()
	var last := policy.step(cells, VIS, Vector2(740, 100), DT)
	var max_step := 0.0
	var no_hole := true
	for i: int in range(260):
		var center := policy.step(cells, VIS, Vector2(240, 340), DT)
		no_hole = no_hole and _covered(cells, center)
		max_step = maxf(max_step, center.distance_to(last))
		last = center
	t.check(no_hole and last.distance_to(Vector2(240, 326)) < 0.1 and max_step <= 12.0,
		"CB37 caméra : 260 images, virage en L sans case vide (pas max %.2f px)" % max_step)
	cells = [Vector2i.LEFT, Vector2i.ZERO, Vector2i.RIGHT]
	policy.reanchor()
	last = policy.step(cells, VIS, Vector2(470, 120), DT)
	var seam_safe := true
	var crossed := false
	for i: int in range(100):
		var hero_x := 470.0 + i * 2.2
		if hero_x >= 512.0:
			cells = [Vector2i.ZERO, Vector2i.RIGHT, Vector2i(2, 0)]
		var center := policy.step(cells, VIS, Vector2(hero_x, 120), DT)
		seam_safe = seam_safe and _covered(cells, center) and center.distance_to(last) <= 12.0
		last = center
		crossed = crossed or center.x > 512.0
	t.check(seam_safe and crossed, "CB37 caméra : bord ordinaire et changement de zone sans saut brusque")
	var peers: Array[Vector2i] = [Vector2i.LEFT, Vector2i.ZERO, Vector2i.RIGHT]
	var p1 := CameraPolicy.new()
	var p2 := CameraPolicy.new()
	var a := p1.step(peers, VIS, Vector2(-190, 110), DT)
	var b := p2.step(peers, VIS, Vector2(616, 110), DT)
	t.check(a.x < 0.0 and b.x > 512.0 and _covered(peers, a) and _covered(peers, b),
		"CB37 caméra : deux cadrages indépendants pour deux héros dans la même zone")
	await _engine_camera(t)


func _covered(cells: Array[Vector2i], center: Vector2) -> bool:
	if not center.is_finite():
		return false
	# Vérification indépendante : chaque case touchée par la boîte de vue
	# doit être réellement résidente, pas simplement celles aux quatre coins.
	var minp := center - VIS * 0.5 + Vector2.ONE * 0.01
	var maxp := center + VIS * 0.5 - Vector2.ONE * 0.01
	var unit := Vector2(OrganicaGridLayout.CELL_SIZE)
	var lo := Vector2i(floori(minp.x / unit.x), floori(minp.y / unit.y))
	var hi := Vector2i(floori(maxp.x / unit.x), floori(maxp.y / unit.y))
	for y: int in range(lo.y, hi.y + 1):
		for x: int in range(lo.x, hi.x + 1):
			if Vector2i(x, y) not in cells:
				return false
	return true


func _engine_camera(t: Node) -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(640, 360)
	viewport.world_2d = World2D.new()
	t.add_child(viewport)
	var camera := Camera2D.new()
	camera.zoom = Vector2(1.25, 1.25)
	camera.position_smoothing_enabled = true
	camera.limit_left = -1024
	camera.limit_right = 1024
	camera.limit_top = -416
	camera.limit_bottom = 416
	viewport.add_child(camera)
	camera.make_current()
	var policy := CameraPolicy.new()
	var native := [camera.zoom, camera.position_smoothing_enabled, camera.limit_left, camera.limit_top,
		camera.limit_right, camera.limit_bottom]
	policy.leave()
	t.check(native == [camera.zoom, camera.position_smoothing_enabled, camera.limit_left, camera.limit_top,
		camera.limit_right, camera.limit_bottom], "CB37 caméra : OFF ne change aucun réglage")
	var fixture: Array[Vector2i] = [Vector2i(-1, -1)]
	var followed := policy.follow(camera, fixture, Vector2(-430, -30), DT)
	camera.force_update_scroll()
	await t.get_tree().process_frame
	var real_center := camera.get_screen_center_position()
	t.check(followed and camera.zoom == Vector2(2, 2) and not camera.position_smoothing_enabled
		and _covered(fixture, real_center),
		"CB37 caméra : centre réellement affiché par Camera2D dans une case à indices négatifs (%s)" % real_center)
	policy.leave()
	t.check(native == [camera.zoom, camera.position_smoothing_enabled, camera.limit_left, camera.limit_top,
		camera.limit_right, camera.limit_bottom], "CB37 caméra : sortie restaure exactement zoom, lissage et limites")
	# Vraies cases répliquées: la caméra ne compte que les nœuds chargés.
	var mount := OrganicaBlockMount.new()
	viewport.add_child(mount)
	var seeded := mount.setup_replica(12345)
	var focus: int = OrganicaLayout.generate(12345)["entry"]
	var zone: Array[int] = mount.stream.zone_for(focus)
	var variants: Dictionary = {}
	for id: int in zone:
		variants[id] = 0
	var spec := {"version": OrganicaBlockWire.VERSION, "seed": 12345, "focus": focus, "variants": variants}
	spec["hash"] = OrganicaBlockWire.fingerprint(mount.layout, spec)
	var mounted := seeded and mount.mount_replica(spec)
	var loaded: Array[Vector2i] = []
	for id: int in mount.zone_ids():
		loaded.append_array(mount.stream.footprint(id))
	var used_mount := mounted and policy.update(camera, Vector2(280, 116), mount, DT)
	camera.force_update_scroll()
	await t.get_tree().process_frame
	t.check(used_mount and not loaded.is_empty() and _covered(loaded, camera.get_screen_center_position()),
		"CB37 caméra : Camera2D suit le héros local avec la vraie zone répliquée")
	t.check(not policy.update(camera, Vector2(280, 116), null, DT) and camera.zoom == native[0],
		"CB37 caméra : aucun montage ne maintient le zoom du bloc")

	viewport.queue_free()
	await t.get_tree().process_frame
