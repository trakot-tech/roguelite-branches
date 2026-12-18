extends Node
@onready var root := get_tree().root
const SOURCE := 7
const TARGET := 9
const VIEW := Vector2i(640, 360)
var output := ""
var dry := false
var clean_framing := false
var done := false
var report: Dictionary = {}
var limit := 0

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--cb44-pilot-out=") or arg.begins_with("--out="): output = arg.get_slice("=", 1)
		elif arg == "--dry-run-cb44-pilot": dry = true
		elif arg == "--clean-pilot-framing": clean_framing = true
	var data := OS.get_environment("XDG_DATA_HOME")
	var isolated := output.begins_with("/tmp/rb-cb44-pilot.") and data.begins_with(output + "/")
	var workflow := output == ProjectSettings.globalize_path("res://out/shots") \
		and data == ProjectSettings.globalize_path("res://out/data")
	if OS.has_feature("web") or not (isolated or workflow):
		get_tree().quit(2)
		return
	if clean_framing:
		# Separate evidence namespace; never replace the official pilot.
		output = output.path_join("clean-framing")
		if (DirAccess.dir_exists_absolute(output) and not DirAccess.get_files_at(output).is_empty()) \
				or DirAccess.make_dir_recursive_absolute(output) != OK:
			get_tree().quit(2)
			return
		report["capture_mode"] = "clean-framing"
	if not dry and (DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_driver_name() in ["", "dummy"]):
		_end(false, "real native framebuffer required; use explicit dry-run for model only")
		return
	var cfg := MainMenu.organica_block_save_dir()
	var path := SaveStore.world_path(cfg)
	var world := WorldState.new()
	world.world_seed = 51803
	if FileAccess.file_exists(path) or DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(cfg)) != OK \
			or not SaveStore.write(path, "monde", {"world":world.to_dict()}):
		_end(false, "disposable world not created")
		return
	root.content_scale_size = VIEW
	root.size = VIEW
	limit = Time.get_ticks_msec() + 32000
	get_tree().change_scene_to_file.call_deferred("res://scenes/ui/main_menu.tscn")
	_run.call_deferred()

func _process(_delta: float) -> void:
	if not done and limit > 0 and Time.get_ticks_msec() >= limit:
		_end(false, "global deadline")

func _run() -> void:
	var a: TestArena
	for i: int in 150:
		await get_tree().physics_frame
		a = get_tree().current_scene as TestArena
		if a != null and a.local_hero() != null: break
	if a == null or a.world.world_seed != 51803 or a.encounter != BiomeLayout.ORGANICA_WAITING:
		_end(false, "actual seeded hall missing")
		return
	var entry := a.gate_by_id(&"organica_entree")
	if entry == null:
		_end(false, "hall entrance missing")
		return
	a._take_gate(entry) # staging only
	a.load_sector(_name(TARGET), "arrival")
	var h := a.local_hero()
	var m := a.organica_block_mount
	var heart := _heart(m)
	if m == null or m.stream.focus() != TARGET or h == null or heart == null:
		_end(false, "live actual heart missing")
		return
	var before := _variant(a)
	var geometry_before := _geometry(m, before)
	var count: int = a.organica.to_dict()["applied"].size()
	var hp: int = heart.health.hp
	h.health.grant_invulnerability(10.0)
	if hp <= 0 or not heart.receive_hit(DamageInfo.from_player(NetSync.HOST_SLOT, hp * 10, &"cb44_pilot"),h) \
			or heart.health.hp != 0 or a.organica.pending_contraction() != TARGET or a.organica.standing_heart(TARGET) != &"":
		_end(false, "actual hit failed to defeat heart and announce contraction")
		return
	report["heart_impact"] = {"room":TARGET,"hp_before":hp,"hp_after":heart.health.hp,"pending":TARGET,"variant_before":before}
	# Real gate operation is measured from here; only source staging is synthetic.
	a.load_sector(_name(SOURCE), "arrival")
	var ticks := await _pass(a)
	m = a.organica_block_mount
	var after := _variant(a)
	var geometry_after := _geometry(m, after)
	var model := a.organica.to_dict()
	var reverse := a.gate_by_id(_name(SOURCE))
	if ticks < 0 or m == null or m.stream.focus() != TARGET or after == before or a.organica.pending_contraction() != -1 \
			or geometry_before < 0 or geometry_after < 0 or geometry_before == geometry_after \
			or model["applied"].size() != count + 1 or _heart(m) != null or not _valve(reverse):
		_end(false, "accepted passage did not commit exactly one contraction, new terrain and reversed valve")
		return
	h = a.local_hero()
	var anchor := m.stream.origin(TARGET)
	var foot := m.recovery_foot(TARGET,anchor + Vector2(260,160))
	if not foot.is_finite():
		_end(false,"no safe composition foot in transformed room")
		return
	_place(h,foot)
	await _frames(18)
	if not h.is_on_floor() or not _shown(h,h.global_position+Vector2.UP*14.0) \
			or not is_instance_valid(a._organica_habillage) or not a._organica_habillage.is_inside_tree():
		_end(false, "transformed surface, player or art not ready")
		return
	report["contraction"] = {"room":TARGET,"previous_variant":before,"variant":after,"revision":count+1,
		"shape_before":geometry_before,"shape_after":geometry_after,"hold_frames":ticks,"visit":a.sector_version,"reverse_to":SOURCE,"camera":_camera(a)}
	if not await _capture(a,"01_coeur_apres_contraction.png"):
		return
	if not await _fight(a):
		_end(false, "no real exchange with two visible natural beasts and telegraph beside live valve")
		return
	_end(true, "two real verified states, no PNG" if dry else "two original 640×360 PNGs")

func _pass(a: TestArena) -> int:
	var h := a.local_hero()
	var g := a.gate_by_id(_name(TARGET))
	if h == null or not _valve(g): return -1
	h.use_device_input = true
	h.health.grant_invulnerability(10.0)
	_place(h, Vector2(g.rect().get_center().x,g.rect().end.y))
	await _frames(15)
	if not h.is_on_floor() or not g.contains(h): return -1
	var old := a.sector_version
	Input.action_press("interact")
	for i: int in 72:
		await get_tree().physics_frame
		if a.sector_version != old:
			Input.action_release("interact")
			return i+1 if i+1 >= 35 and a.sector_version == old+1 and a.encounter == _name(TARGET) else -1
	Input.action_release("interact")
	return -1

func _fight(a: TestArena) -> bool:
	var m := a.organica_block_mount
	var h := a.local_hero()
	var door := a.gate_by_id(_name(SOURCE))
	if h == null or m == null or not _valve(door): return false
	var beasts: Array[OrganicaBeast] = []
	for n: Node in m.zone_actors(TARGET).get_children():
		if n is OrganicaBeast and n.is_alive() and n.monster_id > 0:
			beasts.append(n)
	report["skirmish_natural_count"] = beasts.size()
	if beasts.size() < 2: return false
	var gate_foot := Vector2(door.rect().get_center().x,door.rect().end.y)
	var spots: Array[Vector2] = []
	var desired: Array = []
	for dx: float in [31.0,64.0,-46.0,-72.0,90.0,112.0,-101.0]:
		var aim := gate_foot + Vector2(dx,0)
		var spot := _floor(m,aim)
		desired.append({"aim":str(aim),"spot":str(spot)})
		if not spot.is_finite() or spot.distance_to(gate_foot) > 105.0 or absf(spot.y - gate_foot.y) > 18.0:
			continue
		var overlapping := false
		for other: Vector2 in spots:
			overlapping = overlapping or other.distance_to(spot) < 27.0
		if not overlapping:
			spots.append(spot)
		if spots.size() == 3:
			break
	report["skirmish_feet"] = {"gate":str(gate_foot),"probes":desired,"chosen":[str(spots[0]),str(spots[1]),str(spots[2])] if spots.size()==3 else []}
	if spots.size() != 3:
		return false
	for i: int in 2:
		beasts[i].global_position = spots[i+1] - Vector2(0,0.2)
		beasts[i].velocity = Vector2.ZERO
	_place(h,spots[0]) # only the starting formation, then unchanged production AI
	h.use_device_input = true
	h.facing = 1
	h.health.grant_invulnerability(5.0)
	var visit := a.sector_version
	var hp := h.health.hp
	var initial := {}
	for beast: OrganicaBeast in beasts: initial[beast.monster_id] = beast.health.hp
	var exchange := false
	for i: int in 450:
		await get_tree().physics_frame
		if not is_instance_valid(h) or h.is_dead() or a.sector_version != visit or not is_instance_valid(door):
			Input.action_release("attack")
			return false
		if i % 23 == 12: Input.action_press("attack")
		elif i % 23 == 16: Input.action_release("attack")
		var visible: Array[Dictionary] = []
		var warnings := 0
		for beast: OrganicaBeast in beasts:
			if not is_instance_valid(beast): continue
			exchange = exchange or (beast.health.hp < int(initial[beast.monster_id]) and beast.last_hit_by.has(NetSync.HOST_SLOT)) or h.health.hp < hp
			if not beast.is_alive() or not _shown(h,beast.global_position + Vector2.UP*beast.body_size.y*0.5): continue
			var visible_telegraphs: Array = []
			for box: Rect2 in beast.telegraph_rects():
				var view_box := root.get_canvas_transform() * box
				if h.get_viewport_rect().grow(-8).intersects(view_box):
					visible_telegraphs.append(str(view_box))
			var warn := (beast.phase == Enemy.Phase.WINDUP or beast.phase == Enemy.Phase.ACTIVE) and not visible_telegraphs.is_empty()
			warnings += 1 if warn else 0
			visible.append({"id":beast.monster_id,"species":str(beast.kind),"hp":beast.health.hp,
				"phase":beast.phase,"announced":warn,"telegraphs":visible_telegraphs,"initial_hp":initial[beast.monster_id],"feet":str(beast.global_position)})
		var gate_visible := _shown(h,door.rect().get_center())
		report["skirmish_attempt"] = {"tick":i,"visible":visible,"actual_exchange":exchange,"warnings":warnings,
			"valve_visible":gate_visible,"feet":str(h.global_position),"hero_hp":h.health.hp}
		if visible.size() >= 2 and exchange and warnings > 0 and gate_visible and h.is_on_floor() \
				and h.global_position.distance_to(gate_foot) < 115.0 and _shown(h,h.global_position+Vector2.UP*14.0):
			Input.action_release("attack")
			report["skirmish"] = {"room":TARGET,"visit":visit,"gate":str(door.id()),"camera":_camera(a),"action":report["skirmish_attempt"]}
			return await _capture(a,"02_escarmouche_valve.png")
	Input.action_release("attack")
	return false

func _geometry(m: OrganicaBlockMount, variant: int) -> int:
	if m == null or variant < 0: return -1
	var index := OrganicaGridTerrain.compile(m.layout)
	var cells: Array = []
	for cell: Vector2i in m.stream.footprint(TARGET):
		var g := OrganicaGridTerrain.cell_grid(index,cell,variant)
		if g == null: return -1
		cells.append(g.cells)
	return hash(cells) if not cells.is_empty() else -1

func _floor(m: OrganicaBlockMount, want: Vector2) -> Vector2:
	var index := OrganicaGridTerrain.compile(m.layout)
	var variant := int(m.model.room_definition(TARGET).get("room_terrain",{}).get("passage",-1))
	var best := Vector2.INF
	var distance := INF
	for cell: Vector2i in m.stream.footprint(TARGET):
		var g := OrganicaGridTerrain.cell_grid(index,cell,variant)
		if g == null: continue
		for p: Vector2 in g.standing_spots():
			var spot := OrganicaGridTerrain.cell_origin(cell) + p
			var d := spot.distance_to(want)
			if d < distance:
				distance = d
				best = spot
	return best

func _capture(a: TestArena, filename: String) -> bool:
	if root.get_visible_rect().size != Vector2(VIEW):
		_end(false,"wrong 640×360 viewport")
		return false
	var sky := a._organica_habillage
	var skin := a.organica_block_mount.primary_skin(TARGET)
	var gate := a.gate_by_id(_name(SOURCE))
	if not is_instance_valid(sky) or not sky._bowel_pilot or not skin._bowel_atlas \
			or not is_instance_valid(gate) or not gate.has_node("ValveBowelArt"):
		_end(false, "missing a real pilot render binding")
		return false
	report["art_binding"] = {"bowel_atlas":skin._bowel_atlas, "bowel_background":sky._bowel_pilot,
		"valve":gate.get_node("ValveBowelArt").texture.resource_path}
	if clean_framing:
		return await _capture_clean(a, filename)
	if dry: return true
	var before := a.process_mode
	a.camera.force_update_scroll()
	a.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	a.process_mode = before
	if img == null or img.is_empty() or img.get_size() != VIEW or img.save_png(output.path_join(filename)) != OK:
		_end(false,"native framebuffer unavailable")
		return false
	report.get_or_add("pngs",[]).append(filename)
	return true

func _capture_clean(a: TestArena, filename: String) -> bool:
	var h := a.local_hero()
	var panel := a.hud._help_panel
	if not is_instance_valid(h) or not is_instance_valid(panel) or h.is_dead() \
			or h.data == null or not SpriteArt.has_sheet(h.data.hero_id):
		_end(false, "clean shot needs a live production sprite and real commands panel")
		return false
	var mode := a.process_mode
	var visible := panel.visible
	var protection := h.health.invulnerable_time
	var hp := h.health.hp
	var state := h.state
	var feet := h.global_position
	var visit := a.sector_version
	a.camera.force_update_scroll()
	a.process_mode = Node.PROCESS_MODE_DISABLED
	if h.can_process() or h.health.can_process() or a.can_process():
		a.process_mode = mode
		_end(false, "freeze refused: clean shot cannot alter live combat")
		return false
	panel.hide() # composition only; preserve HUD's requested help state
	h.health.invulnerable_time = 0.0 # only while the whole Arena is disabled
	h.queue_redraw()
	var img: Image
	if not dry:
		# HeroArt can forward draw to a nested CanvasItem, one redraw later.
		for index: int in 2:
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
		img = root.get_texture().get_image()
	else:
		await get_tree().process_frame
	var alpha := _canvas_alpha(h)
	var layer := h.art._layer
	if not dry and is_instance_valid(layer) and layer.is_visible_in_tree() and h.art._frame.size() >= 5:
		var tint: Color = h.art._frame[4]
		alpha = tint.a * _canvas_alpha(layer)
	var unchanged := h.health.hp == hp and h.state == state and h.global_position == feet and a.sector_version == visit
	var good := not done and unchanged and not a.hud.is_help_visible() and is_equal_approx(alpha,1.0) \
			and not h.health.is_invulnerable() and (dry or h.sprite_drawn)
	report.get_or_add("clean_frames", {})[filename] = {"commands_visible":a.hud.is_help_visible(),
		"hero_alpha":alpha, "native_draw":not dry, "hp_unchanged":h.health.hp == hp,
		"state_position_visit_unchanged":unchanged, "invulnerability_restored":protection}
	h.health.invulnerable_time = protection # BEFORE resuming any physics
	panel.visible = visible
	h.queue_redraw()
	a.process_mode = mode
	if not good:
		_end(false, "clean capture proof changed, help visible or hero not opaque")
		return false
	if dry:
		return true
	if img == null or img.is_empty() or img.get_size() != VIEW or img.save_png(output.path_join(filename)) != OK:
		_end(false, "native framebuffer unavailable")
		return false
	report.get_or_add("pngs",[]).append(filename)
	return true

static func _canvas_alpha(item: CanvasItem) -> float:
	var a := item.self_modulate.a
	var current: Node = item
	while current is CanvasItem:
		a *= (current as CanvasItem).modulate.a
		current = current.get_parent()
	return a

func _heart(m: OrganicaBlockMount) -> OrganicaHeart:
	if m != null and m.zone_actors(TARGET) != null:
		for n: Node in m.zone_actors(TARGET).get_children():
			if n is OrganicaHeart and n.is_alive(): return n
	return null

func _name(i: int) -> StringName: return StringName("organica_%d" % i)
func _variant(a: TestArena) -> int: return int(a.organica.room_definition(TARGET).get("room_terrain",{}).get("passage",-1))
func _valve(g: SectorGate) -> bool: return is_instance_valid(g) and g.visible and g.is_open and g.data.get("block_portal") == &"valve"
func _shown(h: Hero, p: Vector2) -> bool: return h.get_viewport_rect().grow(-8.0).has_point(root.get_canvas_transform() * p)
func _camera(a: TestArena) -> Dictionary: return {"view":[640,360],"center":str(a.camera.get_screen_center_position()),"zoom":str(a.camera.zoom)}
func _place(h: Hero, p: Vector2) -> void:
	h.global_position = p - Vector2(0,0.2)
	h.velocity = Vector2.ZERO
func _frames(n: int) -> void:
	for i: int in n: await get_tree().physics_frame

func _end(ok: bool, message: String) -> void:
	if done: return
	done = true
	Input.action_release("attack")
	Input.action_release("interact")
	var d := {"ok":ok,"stage":message,"mode":"dry-run" if dry else "native","seed":51803,"facts":report}
	var f := FileAccess.open(output.path_join("result.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(d,"  ") + "\n")
		f.close()
	print("CB44 PILOT ",JSON.stringify(d))
	get_tree().quit(0 if ok else 1)
