extends "res://tests/organica_bloc_shots.gd"
## Same CB42 state helpers, genuine 640×360 texture only. No up/downsample.
const PAIRS := ["04_valve_fermee.png", "05_valve_ouverte.png", "06_coeur_blesse.png"]
var _facts: Dictionary = {}

func _run() -> void:
	if OS.has_feature("web") or (not dry_run and (DisplayServer.get_name() == "headless"
			or RenderingServer.get_current_rendering_driver_name() == "dummy")):
		_finish(false, "real native framebuffer required (headless only with explicit dry-run)")
		return
	if output.is_empty() or DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(output)) != OK:
		_finish(false, "output directory unavailable")
		return
	var window := get_window()
	window.content_scale_size = NATIVE_SIZE
	window.size = NATIVE_SIZE
	_part = "seeded solo arena"
	if not await _start_trial():
		_finish(false, "real Organica block failed to start")
		return
	_part = "three identical portal states"
	var script := load("res://tests/organica_bloc_shot_portals.gd") as GDScript
	if script == null or not script.can_instantiate():
		_finish(false, "original CB42 portal stage is unavailable")
		return
	var witness: RefCounted = script.new()
	if not await witness.run(self):
		_finish(false, "gameplay capture state was not produced")
		return
	var heart_script := load("res://tests/organica_bloc_shot_heart.gd") as GDScript
	if heart_script == null or not heart_script.can_instantiate():
		_finish(false, "original CB42 heart stage is unavailable")
		return
	var heart_witness: RefCounted = heart_script.new()
	_part = "injured heart, after physical return"
	if not await heart_witness._heart(self, arena):
		_finish(false, "real injured heart witness failed")
		return
	if _facts.size() != PAIRS.size():
		_finish(false, "missing matched shot")
		return
	for shot: String in PAIRS:
		if not _facts.has(shot) or (not dry_run and not _png_valid(output.path_join(shot))):
			_finish(false, "the native file is absent/invalid: " + shot)
			return
	var f := FileAccess.open(output.path_join("manifest.json"), FileAccess.WRITE)
	if f == null:
		_finish(false, "manifest could not be written")
		return
	f.store_string(JSON.stringify({"format":1, "size":[640,360], "mode":"dry-run" if dry_run else "native",
		"renderer":RenderingServer.get_current_rendering_driver_name() if not dry_run else "none",
		"display":DisplayServer.get_name(), "screen":_xy(get_viewport().get_visible_rect().size),
		"states":_facts}, "  ") + "\n")
	f.close()
	_finish(true, "dry model/pose comparison, no PNG" if dry_run else "true 640×360 readback, not resized")

func capture(file: String, legend: String) -> bool:
	if file == "03_portail_maintien.png":
		return not _done # état nécessaire au scénario original, pas une des trois paires
	if _done or file not in PAIRS or _facts.has(file) or legend.is_empty() or arena.local_hero() == null:
		return false
	var camera := arena.camera
	var original_smoothing := camera.position_smoothing_enabled
	# Snap to the actual Camera2D target at the real fixture state; removes
	# frame-history-dependent lag equally in both runs. No new camera framing.
	camera.position_smoothing_enabled = false
	camera.reset_smoothing()
	camera.force_update_scroll()
	# Canvas transform is what the screenshot actually uses, not just target position.
	var ambient := arena.level.get_node_or_null("OrganicaHabillage")
	if ResourceLoader.exists("res://art/environment/organica/far.png") and ambient == null:
		camera.position_smoothing_enabled = original_smoothing
		return false # Attrape une perte de couche après une vraie jonction du bloc.
	if ambient != null:
		ambient._process(0.0) # aligner le décor après le snap avant le gel de la scène
	var original := arena.process_mode
	arena.process_mode = Node.PROCESS_MODE_DISABLED
	if not dry_run:
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
	else:
		await get_tree().process_frame
	if _done or get_viewport().get_visible_rect().size != Vector2(NATIVE_SIZE):
		_restore(camera, original, original_smoothing)
		return false
	var facts := _state(file, legend)
	if not dry_run:
		var texture := get_viewport().get_texture()
		var image := texture.get_image() if texture != null else null
		if image == null or image.is_empty() or image.get_size() != NATIVE_SIZE or not _nonblank(image) \
				or image.save_png(output.path_join(file)) != OK:
			_restore(camera, original, original_smoothing)
			return false
	_facts[file] = facts
	_labels[file] = legend
	_restore(camera, original, original_smoothing)
	print("CB43 SHOT ", file, " ", JSON.stringify(facts))
	return true

func _restore(camera: Camera2D, original: ProcessMode, smoothing: bool) -> void:
	arena.process_mode = original
	camera.position_smoothing_enabled = smoothing

func _state(file: String, legend: String) -> Dictionary:
	var h := arena.local_hero()
	var m := arena.organica_block_mount
	var camera := arena.camera
	var tr := get_viewport().get_canvas_transform()
	var gates: Array[Dictionary] = []
	for g: SectorGate in arena.gates:
		var rect := g.rect()
		gates.append({"id":str(g.id()), "open":g.is_open, "world_origin":_xy(rect.position),
			"size":_xy(rect.size), "hold":snappedf(g.hold, 0.00001)})
	var chart := arena.organica_chart_view()
	var heart_hp := -1
	if file == "06_coeur_blesse.png":
		for actor: Node in m.zone_actors(m.stream.focus()).get_children():
			if actor is OrganicaHeart and actor.is_alive():
				heart_hp = actor.health.hp
				break
	var seen: Array = chart.get("rooms", {}).keys()
	seen.sort()
	return {"file":file, "legend":legend, "world_seed":arena.world.world_seed, "run_seed":arena.organica.run_seed(),
		"focus":m.stream.focus(), "sector":str(arena.encounter), "visit":arena.sector_version,
		"heart_hp":heart_hp, "terrain_variant":arena.sector_def().get("room_terrain", {}).get("passage", -1),
		"hero_feet":_xy(h.global_position), "hero_facing":h.facing, "hero_hp":h.health.hp, "hero_floor":h.is_on_floor(),
		"camera_target":_xy(camera.get_target_position()), "camera_center":_xy(camera.get_screen_center_position()),
		"camera_zoom":_xy(camera.zoom), "canvas":[_xy(tr.x), _xy(tr.y), _xy(tr.origin)],
		"gates":gates, "seen_rooms":seen, "chart_current":chart.get("current", -1)}

static func _xy(v: Vector2) -> Array:
	return [snappedf(v.x, 0.00001), snappedf(v.y, 0.00001)]

static func _png_valid(path: String) -> bool:
	var image := Image.load_from_file(path)
	return image != null and not image.is_empty() and image.get_size() == NATIVE_SIZE and _nonblank(image)

static func _nonblank(image: Image) -> bool:
	var colors: Dictionary = {}
	for y: int in range(4, image.get_height(), 8):
		for x: int in range(4, image.get_width(), 8):
			var color := image.get_pixel(x, y)
			if color.a > 0.01:
				colors[color.to_rgba32()] = true
			if colors.size() >= 8:
				return true
	return false
