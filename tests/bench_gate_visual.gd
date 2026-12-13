extends SceneTree
## Banc hors jeu : nécessite un affichage natif (pas --headless), OpenGL compatible.
## godot --path . --rendering-method gl_compatibility --audio-driver Dummy --script res://tests/bench_gate_visual.gd -- --bench-gate-visual
## Relancer en ajoutant --gate-visual-dirty et comparer les PIXEL par nom. Compteurs de dessin exacts ;
## intervalles p50/p95 du rendu logiciel indicatifs, aucun seuil de temps machine n'est imposé.

const GATE_COUNT := 24
const FRAMES := 120
var doors: Array[SectorGate] = []
var stage := Node2D.new()
var failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _make_gate(i: int) -> SectorGate:
	var g := SectorGate.new()
	var x := 12 + (i % 8) * 78
	var y := 35 + floori(i / 8.0) * 90
	g.setup({"id": StringName("test_%d" % i), "rect": Rect2(x, y, 38, 48),
		"requires_clear": i % 2 == 0, "label": "Seuil %d" % i, "closed_label": "Fermé %d" % i})
	return g


func _run() -> void:
	if DisplayServer.get_name() == "headless" or not OS.get_cmdline_user_args().has("--bench-gate-visual"):
		printerr("Lancer avec un affichage natif et --bench-gate-visual.")
		quit(2)
		return
	root.add_child(stage)
	for i: int in GATE_COUNT:
		var g := _make_gate(i)
		stage.add_child(g)
		doors.append(g)
	print("MODE ", "dirty" if SectorGate.visual_dirty_enabled() else "native")
	await _frames("warmup", 16, false)
	var reference := await _pixel_hash("initial")
	var idle := await _frames("idle", FRAMES, false)
	doors[0].is_open = true
	await _pixel_hash("open")
	var hold := await _frames("hold", FRAMES, true)
	doors[0].hold = 0.6
	await _pixel_hash("progress")
	doors[0].hide()
	await _pixel_hash("hidden")
	doors[0].is_open = false
	doors[0].hold = 0.0
	doors[0].show()
	var restored := await _pixel_hash("restored")
	doors[0].queue_free()
	await process_frame
	doors[0] = _make_gate(0)
	stage.add_child(doors[0])
	var replaced := await _pixel_hash("replacement")
	_check(reference.length() == 64 and restored == reference and replaced == reference,
		"retour au visuel d'origine après masquage et remplacement")
	if SectorGate.visual_dirty_enabled():
		_check(idle == [0, 0, 0] and hold == [FRAMES, 0, 0],
			"aucun dessin au repos ; seul le maintien actif dessine, sans allocations ni mesures répétées")
	else:
		var native := [GATE_COUNT * FRAMES, GATE_COUNT * FRAMES, GATE_COUNT * FRAMES]
		_check(idle == native and hold == native, "chemin natif inchangé")
	quit(1 if failures > 0 else 0)


func _frames(label: String, count: int, hold_active: bool) -> Array:
	var start_draw := SectorGate.bench_draws
	var start_style := SectorGate.bench_styles
	var start_label := SectorGate.bench_label_widths
	var times: Array[int] = []
	var last := Time.get_ticks_usec()
	for i: int in count:
		if hold_active:
			doors[0].hold = float(i % 37 + 1) / 37.0
		for g: SectorGate in doors:
			g.request_visual_redraw()
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append(now - last)
		last = now
	times.sort()
	var result := [SectorGate.bench_draws - start_draw, SectorGate.bench_styles - start_style,
		SectorGate.bench_label_widths - start_label]
	print("BENCH ", label, " frames=", count, " draws=", result[0], " styles=", result[1],
		" label_widths=", result[2], " p50_us=", times[count / 2], " p95_us=", times[int(count * 0.95)])
	return result


func _pixel_hash(label: String) -> String:
	for i: int in 2:
		for g: SectorGate in doors:
			if is_instance_valid(g):
				g.request_visual_redraw()
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.is_empty():
		_check(false, "rendu disponible : " + label)
		return ""
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(image.get_data())
	var digest := ctx.finish().hex_encode()
	print("PIXEL ", label, " ", image.get_size(), " ", digest)
	return digest


func _check(ok: bool, label: String) -> void:
	print("CHECK ", "OK" if ok else "ECHEC", " ", label)
	if not ok:
		failures += 1
