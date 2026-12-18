extends RefCounted

const Policy := preload("res://scripts/arena/organica_block_camera.gd")
const DT := 1.0 / 60.0


class CountedMount extends OrganicaBlockMount:
	var revision := 0
	var queries := 0
	var entries: Array[Vector2i] = []

	func with_cells(cells: Array[Vector2i]) -> void:
		entries.assign(cells)
		entries.sort()
		revision += 1

	func camera_geometry_revision() -> int:
		return revision

	func camera_geometry_cells() -> Array[Vector2i]:
		queries += 1
		return entries


func run(t: Node) -> void:
	var current := _rig(t)
	var reference := _rig(t)
	var camera := current["camera"] as Camera2D
	var legacy_camera := reference["camera"] as Camera2D
	var fast := Policy.new()
	var legacy := Policy.new()
	var mount := CountedMount.new()
	var replacement := CountedMount.new()
	mount.with_cells([Vector2i.ZERO, Vector2i.RIGHT, Vector2i.DOWN])
	var other: CountedMount = mount
	var equal_frames := 0
	var rebuilds := 0
	var identity_refresh_kept_center := false
	var before_regions: Array = fast._regions
	for frame: int in 360:
		if frame == 100:
			# Echange réel d'une cellule résidente.
			mount.with_cells([Vector2i.ZERO, Vector2i.RIGHT, Vector2i.UP])
		elif frame == 160:
			# Nouveau viewport, aucune demande de liste au montage.
			current["viewport"].size = Vector2i(700, 390)
			reference["viewport"].size = Vector2i(700, 390)
		elif frame == 210:
			# Remplacer l'objet avec le même numéro et la même région : pas de recadrage.
			replacement.with_cells(mount.entries)
			replacement.revision = mount.revision
			other = replacement
		elif frame == 280:
			# Le cache de l'ancien montage ne doit jamais masquer le nouveau.
			replacement.with_cells([Vector2i.ZERO, Vector2i.LEFT, Vector2i.UP])
		var target := Vector2(sin(float(frame) / 42.0) * 690.0 + 240.0, cos(float(frame) / 31.0) * 240.0 + 80.0)
		var optimized := fast.update(camera, target, other, DT)
		var baseline := legacy.follow(legacy_camera, other.entries, target, DT)
		camera.force_update_scroll()
		legacy_camera.force_update_scroll()
		var exact := optimized and baseline and camera.global_position == legacy_camera.global_position \
			and camera.zoom == legacy_camera.zoom and camera.get_screen_center_position() == legacy_camera.get_screen_center_position()
		if exact:
			equal_frames += 1
		if frame == 210:
			identity_refresh_kept_center = exact and is_same(before_regions, fast._regions)
		if not is_same(before_regions, fast._regions):
			rebuilds += 1
			before_regions = fast._regions
	var query_counts: Array[int] = [mount.queries, replacement.queries]
	print("CB41 CAMERA ", JSON.stringify({"frames_exact": equal_frames, "mount_queries": query_counts, "covers": rebuilds}))
	t.check(equal_frames == 360 and identity_refresh_kept_center,
		"CB41 caméra : 360 centres, zooms et vraies caméras identiques à chaque image, même au remplacement")
	t.check(query_counts == [2, 2] and rebuilds == 4,
		"CB41 caméra : 4 lectures de cellules et 4 couvertures pour 360 images (montage, zone, viewport, remplacement)")
	var unchanged := camera.global_position
	var unchanged_zoom := camera.zoom
	var no_target := not fast.update(camera, Vector2.INF, other, DT)
	other.with_cells([])
	var empty := not fast.update(camera, Vector2.ZERO, other, DT)
	t.check(no_target and empty and camera.zoom == unchanged_zoom and camera.global_position == unchanged,
		"CB41 caméra : cible invalide ou montage vide ne réinitialisent pas un cadrage existant")
	fast.leave()
	t.check(camera.zoom == current["old_zoom"] and camera.position_smoothing_enabled and mount.entries.size() == 3,
		"CB41 caméra : sortie restaure les réglages et ne vide pas la liste empruntée")
	mount.free()
	replacement.free()
	current["viewport"].queue_free()
	reference["viewport"].queue_free()
	await t.get_tree().process_frame


func _rig(t: Node) -> Dictionary:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(640, 360)
	viewport.world_2d = World2D.new()
	t.add_child(viewport)
	var camera := Camera2D.new()
	camera.zoom = Vector2(1.25, 1.25)
	camera.position_smoothing_enabled = true
	viewport.add_child(camera)
	camera.make_current()
	return {"camera": camera, "viewport": viewport, "old_zoom": camera.zoom}
