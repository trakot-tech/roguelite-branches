extends Node2D
## Catalogue de production : 3 stades × repos/marche, dix vraies bêtes,
## pas une réimplémentation du choix d'atlas. En headless, manifeste seul.
const VIEW := Vector2i(640, 360)
const LEVELS: Array[StringName] = [OrganicaHostility.DORMANCE, OrganicaHostility.IRRITATION, OrganicaHostility.AGRESSION]
const TIER_FILE := ["originel","mute","abomination"]
const LANES := ["repos","marche"]
var out := ""
var dry := false
var done := false
var limit := 0
var manifest := {"size":[640,360],"sheets":{},"boards":[],"pngs":[]}

func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
		if a == "--dry-run-organica-species":
			dry = true
	limit = Time.get_ticks_msec() + 26000
	_run.call_deferred()

func _process(_delta: float) -> void:
	if not done and Time.get_ticks_msec() >= limit:
		_end(false, "délai du catalogue dépassé")

func _run() -> void:
	var display := DisplayServer.get_name()
	if OS.has_feature("web") or out.is_empty() or DirAccess.make_dir_recursive_absolute(out) != OK:
		_end(false,"dossier de preuve ou cible invalide")
		return
	if not dry and (display == "headless" or RenderingServer.get_current_rendering_driver_name() in ["", "dummy"]):
		_end(false,"framebuffer natif requis")
		return
	get_window().content_scale_size = VIEW
	get_window().size = VIEW
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var camera := Camera2D.new()
	camera.position = Vector2(VIEW) * 0.5
	add_child(camera)
	camera.make_current()
	camera.force_update_scroll()
	var background := OrganicaAmbience.mount_art(self,camera)
	if background != null:
		background._process(0.0)
		background.set_process(false)
	var header := _label(self,Vector2(12,6),416,16)
	var sub := _label(self,Vector2(12,28),614,10)
	for rank: int in 3:
		if background != null:
			background.show_rank(rank)
		header.text = "Organica   /   %s" % OrganicaBestiary.STAGE_NAMES[rank].to_upper()
		var board := Node2D.new()
		add_child(board)
		var beasts: Array[OrganicaBeast] = []
		var i := 0
		for kind: StringName in OrganicaBestiary.SPECIES:
			var actor := OrganicaPopulation.create(kind, rank, LEVELS[rank])
			if actor == null or actor._visual_species() != kind:
				_end(false,"identité de production absente : %s" % kind)
				return
			var x := 64.0 + float(posmod(i,5)) * 128.0
			var y := 128.0 if i < 5 else 275.0
			i += 1
			actor.position = Vector2(x,y)
			board.add_child(actor)
			actor.set_physics_process(false)
			actor.facing = 1
			beasts.append(actor)
			var label := _label(board,Vector2(x-60.0,y+11.0),120,11)
			label.text = OrganicaBestiary.SPECIES[kind]["title"]
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			if rank == 0 and not _atlas(actor,kind):
				_end(false,"atlas importé hors contrat : %s" % kind)
				return
		if beasts.size() != 10:
			_end(false,"dix espèces attendues")
			return
		for lane: int in 2:
			sub.text = "%s     /     dix bêtes     /     taille native" % LANES[lane]
			var bindings: Array[Dictionary] = []
			for actor: OrganicaBeast in beasts:
				actor.velocity = Vector2(40,0) if lane == 1 else Vector2.ZERO
				var rect := OrganicaBeast._visual_source(actor.stage, lane == 1, SpriteArt.now())
				var dest := OrganicaBeast._visual_dest(actor._visual_size(), false)
				if actor._visual_atlas() == null or actor.stage != rank or rect.position.y != rank*64 \
						or floori(rect.position.x/64.0) / 4 != lane or dest.size != Vector2(64,64):
					_end(false,"liaison erronée: %s" % actor.kind)
					return
				bindings.append({"species":String(actor.kind),"body":[actor.body_size.x,actor.body_size.y],
					"stage":actor.stage,"column":floori(rect.position.x/64.0),
					"texture":actor._visual_atlas().resource_path})
				actor.queue_redraw()
			manifest["boards"].append({"rank":rank,"lane":LANES[lane],"bindings":bindings})
			await get_tree().process_frame
			if not await _capture("especes_%s_%s.png" % [TIER_FILE[rank],LANES[lane]]):
				_end(false,"capture absente ou pas en 640×360")
				return
		remove_child(board)
		board.queue_free()
		await get_tree().process_frame
	_end(true,"30 acteurs, 60 liaisons, 240 cellules" + (" ; pas de PNG" if dry else " ; 6 vrais PNG"))

func _atlas(actor: OrganicaBeast, kind: StringName) -> bool:
	var texture := actor._visual_atlas()
	var image := texture.get_image() if texture != null else null
	if image == null or image.is_empty() or image.get_size() != Vector2i(512,192):
		return false
	var cells: Array[Array] = []
	for row: int in 3:
		for col: int in 8:
			var cell := image.get_region(Rect2i(col*64,row*64,64,64))
			var bounds := cell.get_used_rect()
			if not bounds.has_area() or bounds.end.y != 59 or bounds.position.x < 2 or bounds.end.x > 62:
				return false
			cells.append([bounds.position.x,bounds.position.y,bounds.size.x,bounds.size.y])
	manifest["sheets"][String(kind)] = {"path":texture.resource_path,"sha256":FileAccess.get_sha256(texture.resource_path),"cells":cells}
	return true

func _label(parent: Node, pos: Vector2, width: float, size: int) -> Label:
	var label := Label.new()
	label.position = pos
	label.size = Vector2(width,28)
	label.add_theme_font_size_override("font_size",size)
	parent.add_child(label)
	return label

func _capture(name: String) -> bool:
	if get_viewport().get_visible_rect().size != Vector2(VIEW):
		return false
	if dry:
		return true
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty() or image.get_size() != VIEW:
		return false
	var tones: Dictionary = {}
	for y: int in range(5,360,16):
		for x: int in range(5,640,16):
			tones[image.get_pixel(x,y).to_rgba32()] = true
	if tones.size() < 12:
		return false
	var file := out.path_join(name)
	if image.save_png(file) != OK or Image.load_from_file(file).get_size() != VIEW:
		return false
	manifest["pngs"].append(name)
	return true

func _end(ok: bool, message: String) -> void:
	if done:
		return
	done = true
	manifest["ok"] = ok
	manifest["mode"] = "dry-run" if dry else "native"
	manifest["message"] = message
	var file := FileAccess.open(out.path_join("organica_species_manifest.json"),FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(manifest,"  ")+"\n")
		file.close()
	print("CB44 SPECIES ", JSON.stringify({"ok":ok,"mode":manifest["mode"],"message":message,"pngs":manifest["pngs"]}))
	get_tree().quit(0 if ok else 1)
