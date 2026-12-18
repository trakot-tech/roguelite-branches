extends "res://tests/organica_bloc_shots.gd"


## Comparaison avec l'habillage d'origine : le terrain « chair vivante » généralisé (18/12) est coupé ici.
static func _static_init() -> void:
	OrganicaBlockMount.living_flesh_all = false
## Vrai avant/après natif. Aucun déplacement de caméra ni frame de physique
## de l’arène entre les deux images ; omettre le switch de jeu pour l’avant.
var room := -1
const BEFORE := "01_terrain_original.png"
const AFTER := "02_sprites_visceraux.png"
const BASELINE_50 := "03_cb50_meme_camera.png"
const CROP_50 := "04_tendon_cb50_x2.png"
const CROP_51 := "05_tendon_cb51_x2.png"
const TARGET := Vector2i(640, 360)


func _run() -> void:
	if OS.has_feature("web") or (DisplayServer.get_name() == "headless" and not dry_run):
		_finish(false, "rendu natif requis")
		return
	if not dry_run:
		get_window().size = TARGET
		get_window().content_scale_size = TARGET
		await get_tree().process_frame
	if not dry_run:
		if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output)) != OK:
			_finish(false, "sortie inaccessible")
			return
		var expected_files: Array[String] = [BEFORE, AFTER, BASELINE_50, CROP_50, CROP_51, "result_cb51.json",
			"15_fixture_plateforme_avant.png", "16_fixture_plateforme_apres.png"]
		for i: int in 12:
			expected_files.append("anim_%02d.png" % i)
		for expected: String in expected_files:
			if FileAccess.file_exists(output.path_join(expected)):
				_finish(false, "utiliser un dossier sans preuve précédente")
				return
	_part = "arène réelle et appui de la salle choisie"
	if not await _start_trial():
		_finish(false, "vraie salle du pilote inaccessible")
		return
	room = arena.organica_block_mount.choose_sprite_pilot_room()
	if not closeup_room(room):
		_finish(false, "salle choisie inaccessible")
		return
	await frames(9)
	var a := arena
	var m := a.organica_block_mount
	var h := a.local_hero()
	var panel := a.hud._help_panel
	var skin := m.primary_skin(room)
	var actual_platform := Rect2()
	for member: TerrainSkin in m._zones[room]["terrain"]:
		if not member.grid.one_way_rects().is_empty():
			skin = member
			var rect := member.grid.one_way_rects()[0]
			actual_platform = Rect2(member.to_global(rect.position), rect.size)
			break
	if m._sprite_pilot_room >= 0 or not skin.solid_layer.visible or skin.get_node_or_null("SpriteViscera") != null \
			or h == null or panel == null or h.is_dead() or not SpriteArt.has_sheet(h.data.hero_id):
		_finish(false, "l’original sans nouveau réglage n’est pas chargé")
		return
	h.use_device_input = false
	var wall_hearts := m.zone_actors(room).get_children().filter(func(n: Node) -> bool: return n is OrganicaHeart)
	var origin := m.stream.origin(room)
	var point := origin + Vector2(260, 145)
	if not wall_hearts.is_empty():
		point = (wall_hearts[0] as Node2D).global_position - Vector2(70, 0)
	if actual_platform.has_area():
		point = Vector2(actual_platform.get_center().x, actual_platform.position.y - 0.1)
	var foot := m.recovery_foot(room, point)
	if not foot.is_finite():
		_finish(false, "aucun appui réel trouvé")
		return
	h.enter_biome_room(foot)
	h.health.grant_invulnerability(10.0)
	await frames(18)
	if not h.is_on_floor():
		_finish(false, "le héros ne touche pas le vrai sol")
		return
	a.camera.force_update_scroll()
	await get_tree().process_frame
	_part = "gel, deux cadrages identiques, puis restauration"
	var original_mode := a.process_mode
	var visible := panel.visible
	var protection := h.health.invulnerable_time
	a.process_mode = Node.PROCESS_MODE_DISABLED
	if a.can_process() or h.can_process() or h.health.can_process():
		a.process_mode = original_mode
		_finish(false, "arène pas entièrement gelée")
		return
	panel.hide()
	h.health.invulnerable_time = 0.0
	h.queue_redraw()
	var original := await _frame(BEFORE)
	var old := _snapshot(a, m, h)
	var first_alpha := _visible_alpha(h)
	m.set_sprite_pilot_enabled(true)
	var visual := skin.get_node_or_null("SpriteViscera")
	var renders := visual != null and not skin.solid_layer.visible
	var detail := _projected_rect(old.camera, visual.detail_world_rect()) if renders else Rect2i()
	for member: TerrainSkin in m._zones[room]["terrain"]:
		var art := member.get_node_or_null("SpriteViscera")
		if art != null:
			art.set_living_time(0.0)
	if renders:
		visual.set_detail_enabled(false)
	var baseline_50 := await _frame(BASELINE_50)
	var stable_50 := old == _snapshot(a, m, h)
	if renders:
		visual.set_detail_enabled(true)
	var new := await _frame(AFTER)
	var detail_result := _check_detail(detail, baseline_50 and new and stable_50)

	var motion_ok := renders
	var phases := {}
	var local_phases := {}
	var hashes := {}
	var motion_delta := 0
	var platform_motion_delta := 0
	var platform_motion_columns := 0
	var motion_baseline: Image
	var canvas: Transform2D = old.camera
	var platform_crop := _platform_crop(canvas, actual_platform, 38)
	var is_real_crop := actual_platform.has_area() and platform_crop.size.x > 40 and platform_crop.size.y > 15
	if renders:
		for i: int in 12:
			var filename := "anim_%02d.png" % i
			for member: TerrainSkin in m._zones[room]["terrain"]:
				var living := member.get_node_or_null("SpriteViscera")
				if living != null:
					living.set_living_time(float(i) / 8.0)
			motion_ok = await _frame(filename) and motion_ok and old == _snapshot(a, m, h)
			phases[visual.living_fingerprint()] = true
			local_phases[visual.local_fold_phase()] = true
			if not dry_run:
				hashes[FileAccess.get_sha256(output.path_join(filename))] = true
				var sample := Image.load_from_file(output.path_join(filename))
				if sample != null and not sample.is_empty():
					if motion_baseline == null:
						motion_baseline = sample
					else:
						motion_delta = maxi(motion_delta, _pixels_differ(motion_baseline, sample, Rect2i(0, 0, 640, 360)))
						if is_real_crop:
							platform_motion_delta = maxi(platform_motion_delta, _pixels_differ(motion_baseline, sample, platform_crop))
							platform_motion_columns = maxi(platform_motion_columns, _motion_columns(motion_baseline, sample, platform_crop))
	var pixel_motion_ok := hashes.size() >= 5 and motion_delta >= 120
	if actual_platform.has_area():
		pixel_motion_ok = pixel_motion_ok and is_real_crop and platform_motion_delta >= 90 and platform_motion_columns >= 12
	motion_ok = motion_ok and phases.size() >= 5 and local_phases.size() == 4 and (dry_run or pixel_motion_ok)
	var after := _snapshot(a, m, h)
	var second_alpha := _visible_alpha(h)
	var pixels_changed := dry_run or (original and new and FileAccess.get_sha256(output.path_join(BEFORE)) \
		!= FileAccess.get_sha256(output.path_join(AFTER)))
	var real_platform_delta := 0
	if not dry_run and original and new and actual_platform.has_area():
		var crop := _platform_crop(canvas, actual_platform, 24)
		if crop.size.x > 40 and crop.size.y > 10:
			real_platform_delta = _pixels_differ(Image.load_from_file(output.path_join(BEFORE)),
				Image.load_from_file(output.path_join(AFTER)), crop)
	var real_platform_ok := dry_run or not actual_platform.has_area() or real_platform_delta >= 48
	var correct := original and new and pixels_changed and real_platform_ok and renders and motion_ok and bool(detail_result.ok) and old == after and not a.hud.is_help_visible() \
		and not h.health.is_invulnerable() and (dry_run or (h.sprite_drawn and is_equal_approx(first_alpha, 1.0) \
		and is_equal_approx(second_alpha, 1.0)))
	var surface_count := int(visual._contours.size()) if visual != null else 0
	var tendon_count := int(visual._tendons.size()) if visual != null else 0
	m.set_sprite_pilot_enabled(false)
	var restored := skin.solid_layer.visible and skin.get_node_or_null("SpriteViscera") == null and old == _snapshot(a, m, h)
	h.health.invulnerable_time = protection
	h.queue_redraw()
	panel.visible = visible
	a.process_mode = original_mode
	var fixture := await _fixture()
	var accepted := correct and restored and surface_count > 0 and bool(fixture.ok)
	var manifest := {
		"seed": SEED, "room": room, "size": [TARGET.x, TARGET.y], "mode": "dry-run" if dry_run else "native",
		"ok": accepted, "motion_phases": phases.size(), "motion_max_changed_pixels": motion_delta, "true_platform_motion_px": platform_motion_delta,
		"true_platform_motion_columns": platform_motion_columns, "animation_fps": 8, "detail": detail_result, "detail_phases": local_phases.size(), "distinct_native_motion_frames": hashes.size(), "platform_fixture": fixture, "real_platform": str(actual_platform), "real_platform_changed_pixels": real_platform_delta, "camera": str(old.camera), "feet": str(old.feet),
		"visit": a.sector_version, "same_frame_state": old == after, "same_physical_shapes": old.physical == after.physical,
		"opaques_native": not dry_run and is_equal_approx(first_alpha, 1.0) and is_equal_approx(second_alpha, 1.0),
		"restored": restored, "surface_runs": surface_count, "tendons": tendon_count,
		"pixels_changed": not dry_run and pixels_changed, "shots": [] if dry_run else _labels.keys()
	}
	print("CB51 COMPARE ", JSON.stringify(manifest))
	if not dry_run:
		var file := FileAccess.open(output.path_join("result_cb51.json"), FileAccess.WRITE)
		if file == null:
			_finish(false, "manifeste inaccessible")
			return
		file.store_string(JSON.stringify(manifest, "  ") + "\n")
		file.close()
	if dry_run:
		_labels.clear()
	_finish(accepted, "avant/après et 12 images 640×360" if not dry_run else "états vérifiés, pas de PNG")


func _frame(filename: String, surface: Viewport = null) -> bool:
	if dry_run:
		await get_tree().process_frame
		_labels[filename] = "dry-run only"
		return true
	for index: int in 2:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
	var image := (surface if surface != null else get_viewport()).get_texture().get_image()
	if _done or image == null or image.is_empty() or image.get_size() != TARGET:
		return false
	var sample := image.get_pixel(0, 0)
	var diverse := false
	for y: int in range(25, TARGET.y, 23):
		for x: int in range(23, TARGET.x, 23):
			diverse = diverse or not image.get_pixel(x, y).is_equal_approx(sample)
	if not diverse or image.save_png(output.path_join(filename)) != OK:
		return false
	var readback := Image.load_from_file(output.path_join(filename))
	if readback == null or readback.get_size() != TARGET:
		return false
	_labels[filename] = "640×360 natif"
	return true


static func _visible_alpha(h: Hero) -> float:
	if is_instance_valid(h.art._layer) and h.art._layer.is_visible_in_tree() and h.art._frame.size() >= 5:
		var color: Color = h.art._frame[4]
		return color.a * _canvas_alpha(h.art._layer)
	return _canvas_alpha(h)


static func _canvas_alpha(item: CanvasItem) -> float:
	var a := item.self_modulate.a
	var current: Node = item
	while current is CanvasItem:
		a *= (current as CanvasItem).modulate.a
		current = current.get_parent()
	return a

func _snapshot(a: TestArena, m: OrganicaBlockMount, h: Hero) -> Dictionary:
	var signatures: Array[String] = []
	var descriptors: Array = []
	for terrain: TerrainSkin in m._zones[room]["terrain"]:
		descriptors.append([terrain.grid.checksum(), terrain.grid.style, terrain.grid.one_way_rects()])
		for node: Node in terrain.get_children():
			if node is StaticBody2D:
				for shape: Node in node.get_children():
					if shape is CollisionShape2D and shape.shape is RectangleShape2D:
						signatures.append(str([shape.global_transform, shape.shape.size, node.collision_layer,
							node.collision_mask, shape.one_way_collision, shape.one_way_collision_margin, shape.disabled]))
	signatures.sort()
	var residents: Array = []
	for actor: Node in m.zone_actors(room).get_children():
		if actor is Enemy:
			residents.append([actor.get_instance_id(), actor.global_position, actor.phase, actor.health.hp])
	var gates: Array = []
	for gate: SectorGate in a.gates:
		gates.append([gate.get_instance_id(), gate.rect()])
	return {"room":m.stream.focus(), "visit":a.sector_version, "camera":a.camera.get_canvas_transform(),
		"zoom":a.camera.zoom, "hero_atlas_frame":h.art._frame.duplicate(), "feet":h.global_position, "face":h.facing, "hp":h.health.hp, "hero_state":h.state,
		"grid":descriptors, "physical":signatures, "actors":residents, "gates":gates}

# Fixture séparée : un vrai StaticBody2D traversable, jamais ajouté à Organica.
func _fixture() -> Dictionary:
	var container := SubViewportContainer.new()
	container.size = Vector2(TARGET)
	add_child(container)
	var viewport := SubViewport.new()
	viewport.size = TARGET
	viewport.world_2d = World2D.new()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	container.add_child(viewport)
	var terrain := TerrainSkin.new()
	viewport.add_child(terrain)
	var grid := TerrainGrid.new(80, 45, TerrainGrid.AIR)
	grid.style = &"organica"
	for x: int in range(80):
		for y: int in range(34, 45):
			grid.set_cell(x, y, TerrainGrid.SOLID)
		for y: int in range(5 + (x % 18) / 8):
			grid.set_cell(x, y, TerrainGrid.SOLID)
	for x: int in range(25, 55):
		grid.set_cell(x, 21, TerrainGrid.ONE_WAY)
	terrain.build(grid, true)
	var platform := grid.one_way_rects()[0]
	var support := OrganicaBlockMount._add_collision(terrain, platform, true)
	var shape := support.get_child(0) as CollisionShape2D
	var body := CharacterBody2D.new()
	body.collision_layer = 0
	body.collision_mask = Combat.PLATFORM_MASK
	var collider := CollisionShape2D.new()
	var box := RectangleShape2D.new()
	box.size = Vector2(12, 24)
	collider.shape = box
	body.add_child(collider)
	viewport.add_child(body)
	var margin := shape.one_way_collision_margin
	var baseline := await _probe_platform(body, platform, support)
	var before := await _frame("15_fixture_plateforme_avant.png", viewport)
	var art := preload("res://scripts/visual/organica_viscera_sprite_pilot.gd").new()
	art.setup(grid, Vector2.ZERO)
	terrain.add_child(art)
	terrain.solid_layer.hide()
	var pilot := await _probe_platform(body, platform, support)
	var after := await _frame("16_fixture_plateforme_apres.png", viewport)
	var delta := 0
	if not dry_run and before and after:
		var old := Image.load_from_file(output.path_join("15_fixture_plateforme_avant.png"))
		var now := Image.load_from_file(output.path_join("16_fixture_plateforme_apres.png"))
		delta = _pixels_differ(old, now, Rect2i(200, 168, 240, 21))
	var result := {"platform_roi_changed_pixels": delta, "label": "fixture indépendante, hors salle réelle", "rect": str(platform),
		"up_and_land_before": baseline, "up_and_land_after": pilot,
		"ok": before and after and baseline.size() == 2 and pilot == baseline
			and (dry_run or delta >= 48) and shape.one_way_collision and shape.one_way_collision_margin == margin
			and art._tendons == [platform] and support.collision_layer == Combat.PLATFORM_MASK}
	remove_child(container)
	container.queue_free()
	return result

func _probe_platform(body: CharacterBody2D, platform: Rect2, support: StaticBody2D) -> Array:
	body.position = Vector2(platform.get_center().x, platform.position.y + 44.0)
	var up_hit := false
	for i: int in range(20):
		await get_tree().physics_frame
		up_hit = body.move_and_collide(Vector2(0, -4)) != null or up_hit
	var crossed := body.position.y + 12.0 < platform.position.y - 2
	var hit := false
	for i: int in range(24):
		await get_tree().physics_frame
		var contact := body.move_and_collide(Vector2(0, 4))
		if contact != null:
			hit = contact.get_collider() == support
			break
	if not crossed or up_hit or not hit or absf(body.position.y + 12.0 - platform.position.y) > 1.0:
		return []
	return [crossed, snappedf(body.position.y, 0.01)]

static func _pixels_differ(a: Image, b: Image, area: Rect2i) -> int:
	if a == null or b == null or a.get_size() != b.get_size() or a.get_size() != TARGET:
		return 0
	var count := 0
	for y: int in range(area.position.y, area.end.y):
		for x: int in range(area.position.x, area.end.x):
			count += int(a.get_pixel(x, y) != b.get_pixel(x, y))
	return count

static func _platform_crop(canvas: Transform2D, span: Rect2, below: float) -> Rect2i:
	var p := Vector2i((canvas * span.position).floor())
	var q := Vector2i((canvas * (span.end + Vector2(0, below))).ceil())
	return Rect2i(p, q - p).intersection(Rect2i(Vector2i.ZERO, TARGET))

static func _motion_columns(a: Image, b: Image, area: Rect2i) -> int:
	# Count columns with a visible vertical span of differences, at least
	# 5 pixels at the native capture resolution. This doesn't judge taste.
	var count := 0
	var y0 := area.position.y + 8 # exclude fixed contact band from the metric
	for x: int in range(area.position.x, area.end.x):
		var first := -1
		var last := -1
		for y: int in range(y0, area.end.y):
			if a.get_pixel(x, y) != b.get_pixel(x, y):
				if first < 0:
					first = y
				last = y
		count += int(first >= 0 and last - first >= 5)
	return count


static func _projected_rect(canvas: Transform2D, region: Rect2) -> Rect2i:
	if not region.has_area():
		return Rect2i()
	var p := Vector2i((canvas * region.position).floor())
	var q := Vector2i((canvas * region.end).ceil())
	return Rect2i(p, q - p).intersection(Rect2i(Vector2i.ZERO, TARGET))


func _check_detail(region: Rect2i, frames_ok: bool) -> Dictionary:
	var crop := region.grow(15).intersection(Rect2i(Vector2i.ZERO, TARGET))
	var result := {"ok": false, "roi_640": str(region), "crop_640": str(crop),
		"zoom": 2, "filter": "nearest", "inside_changed": 0, "outside_changed": 0}
	if not frames_ok or region.size.x < 140 or region.size.y < 60:
		return result
	if dry_run:
		result["ok"] = true
		return result
	var before := Image.load_from_file(output.path_join(BASELINE_50))
	var after := Image.load_from_file(output.path_join(AFTER))
	if before == null or after == null or before.get_size() != TARGET or after.get_size() != TARGET:
		return result
	# Allow the one-pixel snap at the raster perimeter, not changes to adjacent terrain.
	var inside := _pixels_differ(before, after, region.grow(1))
	var outside := _pixels_differ(before, after, Rect2i(Vector2i.ZERO, TARGET)) - inside
	result["inside_changed"] = inside
	result["outside_changed"] = outside
	for pair: Array in [[before, CROP_50], [after, CROP_51]]:
		var source: Image = pair[0]
		var crop_image := source.get_region(crop)
		crop_image.resize(crop.size.x * 2, crop.size.y * 2, Image.INTERPOLATE_NEAREST)
		if crop_image.save_png(output.path_join(pair[1])) != OK:
			return result
		_labels[pair[1]] = "crop du PNG natif x2 nearest"
	result["ok"] = inside >= 110 and outside <= 32
	return result
