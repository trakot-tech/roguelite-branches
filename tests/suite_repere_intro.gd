extends RefCounted

const ARENA_SCENE := preload("res://scenes/arena/test_arena.tscn")
const FORBIDDEN_LABELS := ["repaire", "chef", "boss", "flèche", "↑", "↓", "←", "→", "↖", "↗", "↘", "↙"]

var t: Node


func run(runner: Node) -> void:
	t = runner
	for id: StringName in SectorDefs.SECTORS:
		check_labels(SectorDefs.SECTORS[id])
		if SiteDug.has_site(id):
			check_labels(SiteDug.def(id))
	await check_marker(SectorDefs.SECTORS[&"carrefour"], "J7")
	await check_marker(SiteDug.def(&"carrefour"), "J8")
	await test_fast_crossing_and_split_team()
	await test_intro_catchup_and_open_gate()


func check_labels(def: Dictionary) -> void:
	for data: Dictionary in def["gates"]:
		var label: String = String(data["label"]).to_lower()
		# Mots interdits partout ; flèches interdites seulement vers le repaire (les autres sorties gardent leur flèche).
		for word: String in FORBIDDEN_LABELS:
			if word in ["flèche", "↑", "↓", "←", "→", "↖", "↗", "↘", "↙"] and data["to"] != &"repaire":
				continue
			t.check(not label.contains(word), "Porte %s : libellé sans « %s »" % [data["id"], word])


func check_marker(def: Dictionary, mode: String) -> void:
	var gate := SectorGate.new()
	gate.setup(def["gates"][0])
	t.add_child(gate)
	var marker := gate.get_node_or_null("VanneMarker") as Node2D
	t.check(gate.data["label"] == "" and gate.is_open and marker != null, "%s : seuil anonyme, ouvert et marqué" % mode)
	if marker != null:
		t.check(marker.get_child_count() == 3, "%s : trois pièces de la Vanne" % mode)
		for child: Node in marker.get_children():
			var sprite := child as Sprite2D
			t.check(sprite != null and sprite.texture is AtlasTexture and sprite.get_child_count() == 0
				and gate.rect().grow(80.0).encloses(Rect2(sprite.position, sprite.get_rect().size)),
				"%s : %s près du seuil, sprite sans corps physique" % [mode, child.name])
	gate.queue_free()
	await t._frames(2)


func new_arena() -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.generated_routes = false
	arena.auto_respawn = false
	var host: Hero = arena.get_node("Hero")
	host.use_device_input = false
	t.add_child(arena)
	arena.world.record_tier_boss_victory()
	arena.load_sector(SectorDefs.START)
	return arena


func place(h: Hero, feet: Vector2) -> void:
	h.set_physics_process(false)
	h.global_position = feet
	h.velocity = Vector2.ZERO


func test_fast_crossing_and_split_team() -> void:
	var arena := new_arena()
	var guest := arena.spawn_guest(&"mage")
	arena._take_gate(arena.gate_by_id(&"exit_b"))
	var imp := arena.imprint
	t.check(imp != null and imp.intro, "Route B : introduction programmée après la première victoire")
	if imp != null:
		imp.set_physics_process(false)
		var zone: Rect2 = imp.layout["zone"]
		var far := zone.position - Vector2(400, 0)
		place(guest, far)
		place(arena.hero, zone.get_center())
		imp._physics_process(Imprint.INTRO_DELAY + 0.01)
		t.check(imp.phase == Imprint.Phase.RISING, "Un héros de passage engage la montée")
		place(arena.hero, zone.end + Vector2(400, 0))
		imp._physics_process(Imprint.RISE_TIME + 0.01)
		t.check(imp.phase == Imprint.Phase.DORMANT and arena.world.supernatural_intro_pending
			and not arena.world.supernatural_intro_seen and arena.world.phenomena_witnessed == 0,
			"Traversée rapide, duo hors champ : aucun crédit, l’introduction reste en attente")

		place(guest, zone.get_center())
		imp._physics_process(Imprint.INTRO_DELAY + 0.01)
		place(guest, Vector2(zone.position.x - 280.0, zone.get_center().y))
		imp._physics_process(Imprint.RISE_TIME + 0.01)
		imp._physics_process(0.1)
		t.check(imp.phase == Imprint.Phase.SURFACED and arena.world.supernatural_intro_seen
			and not arena.world.supernatural_intro_pending and arena.world.phenomena_witnessed == 1
			and arena.meta()["b"] == TestArena.INTRO_TEXT,
			"Duo séparé : la marge de l’invité suffit, crédit unique et bannière partagée")
	arena.queue_free()
	await t._frames(2)


func test_intro_catchup_and_open_gate() -> void:
	var arena := new_arena()
	arena._take_gate(arena.gate_by_id(&"exit_a"))
	arena._take_gate(arena.gate_by_id(&"a1_exit"))
	var imp := arena.imprint
	t.check(imp != null and imp.intro and arena.world.supernatural_intro_pending,
		"Route A quittée sans témoin : l’introduction est disponible au carrefour")
	if imp != null:
		imp.set_physics_process(false)
		imp._physics_process(Imprint.INTRO_DELAY + 0.01)
		imp._physics_process(Imprint.RISE_TIME + 0.01)
		t.check(imp.phase == Imprint.Phase.SURFACED and arena.world.supernatural_intro_seen
			and imp.effective_def(arena.sector_def()) == arena.sector_def()
			and not imp.is_tangible() and imp.get_child_count() == 0, "Rattrapage observé : aucun changement d’appui ni de collision")
	var gate := arena.gate_by_id(&"to_lair")
	var foot := RunGraph.gate_foot(gate.data)
	var entries: Dictionary = arena.sector_def()["entries"]
	for from: Vector2 in entries.values():
		t.check(not RunGraph.surface_path(arena.effective_def(), from, foot, true).is_empty(),
			"Seuil accessible depuis %s pendant le rattrapage" % from)
	place(arena.hero, foot)
	arena._process_gates(SectorGate.HOLD_TIME + 0.01)
	t.check(arena.encounter == &"repaire" and arena.tier_boss != null, "Le maintien au seuil mène toujours au chef")
	arena.queue_free()
	await t._frames(2)
