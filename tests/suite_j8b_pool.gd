extends RefCounted
## J8-b unité 6b : réservoir de cartes prévalidées. Sélection déterministe sans doublon immédiat, aucune génération /
## validation / ReachSim au chargement, désérialisée = générée, identité, compatibilité des reprises sans identité.

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")

var t: Node


func run(runner: Node) -> void:
	t = runner
	test_manifest()
	test_selection()
	await test_load_without_search()
	test_deserialized_equals_generated()
	await test_resume_compat()
	test_grid_transfer()
	test_grid_hardening()


func _arena(generated: bool) -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.auto_respawn = false
	arena.generated_routes = generated
	var h: Hero = arena.get_node("Hero")
	h.data = SABREUR
	h.use_device_input = false
	t.add_child(arena)
	await t._frames(2)
	return arena


func test_manifest() -> void:
	var m := MapPool.manifest()
	t.check(m != null and m.pool_version >= 1 and m.schema_version == MapPool.SCHEMA, "réservoir : manifeste versionné (catalogue %d, schéma %d)" % [m.pool_version if m else -1, m.schema_version if m else -1])
	for pid: StringName in [&"a1", &"b1"]:
		var n: int = MapPool.size(pid)
		t.check(n == 48, "réservoir %s : 48 cartes (%d)" % [pid, n])
		var fps: Dictionary = {}
		var seeds: Dictionary = {}
		var sums: Dictionary = {}
		var readable: int = 0
		for i: int in n:
			var e: Dictionary = (m.routes[String(pid)] as Array)[i]
			fps[e["fp"]] = true
			seeds[e["seed"]] = true
			var card := load(MapPool.card_path(pid, i)) as MapPoolCard
			var rec := MapPool.decode_record(card.data) if card != null else {}
			if not rec.is_empty() and MapPool.fingerprint(rec) == String(e["fp"]) and int(e["index"]) == i:
				readable += 1
				var g := TerrainGrid.new(int(rec["w"]), int(rec["h"]))
				g.cells = rec["cells"]
				g.back = rec["back"]
				g.mat = rec["mat"]
				g.supports = rec["sup"]
				sums[g.checksum()] = true
		t.check(fps.size() == n and seeds.size() == n and sums.size() == n, "réservoir %s : cartes distinctes (empreintes, graines, grilles)" % pid)
		t.check(readable == n, "réservoir %s : %d/%d cartes décodées, empreinte conforme au manifeste" % [pid, readable, n])


func test_selection() -> void:
	for pid: StringName in [&"a1", &"b1"]:
		var n: int = MapPool.size(pid)
		for ws: int in [0, 7, 12345, 987654321]:
			var again: bool = true
			var dup: int = 0
			var cover_ok: bool = true
			var prev: int = -1
			var total: int = n * 12
			var cyc: Dictionary = {}
			for ex: int in range(1, total + 1):
				var i: int = MapPool.pick(ws, ex, pid)
				again = again and i == MapPool.pick(ws, ex, pid)
				if i == prev:
					dup += 1
				prev = i
				var c: int = (ex - 1) / n
				if not cyc.has(c):
					cyc[c] = {}
				cyc[c][i] = true
			for c: int in cyc:
				cover_ok = cover_ok and (cyc[c] as Dictionary).size() == n
			t.check(again and dup == 0 and cover_ok, "sélection %s graine %d : déterministe, aucun doublon immédiat sur %d expéditions, chaque carte une fois par cycle" % [pid, ws, total])
		t.check(MapPool.pick(1, 5, pid) != MapPool.pick(2, 5, pid) or MapPool.pick(1, 6, pid) != MapPool.pick(2, 6, pid) or MapPool.pick(1, 7, pid) != MapPool.pick(2, 7, pid),
			"sélection %s : la graine du monde change l'ordre" % pid)
		# Garde à la jonction : un monde où le cycle suivant commencerait par la dernière carte du précédent.
		var found: int = -1
		for ws2: int in 3000:
			if MapPool.cycle_order(ws2, pid, 1, n)[0] == MapPool.cycle_order(ws2, pid, 0, n)[n - 1]:
				found = ws2
				break
		t.check(found >= 0, "sélection %s : cas de jonction trouvé (graine %d)" % [pid, found])
		if found >= 0:
			var last: int = MapPool.pick(found, n, pid)
			var first: int = MapPool.pick(found, n + 1, pid)
			t.check(last != first and MapPool.cycle_guarded(found, pid, 1, n).size() == n, "sélection %s : garde de jonction (%d puis %d)" % [pid, last, first])
	t.check(MapPool.pick(5, 1, &"zz") == -1, "sélection : route sans réservoir -> -1")


## Chemin normal : ni génération, ni validation, ni graphe de navigation ; identité exposée.
func test_load_without_search() -> void:
	var arena := await _arena(true)
	arena.world.world_seed = 3
	var g0: int = SectorGenerator.attempts_made
	var v0: int = SectorValidator.started
	var r0: int = ReachSim.builds
	var seen: Dictionary = {}
	var all_ok: bool = true
	for ex: int in range(1, 5):
		arena.run["expedition"] = ex
		for id: StringName in [&"a1", &"b1"]:
			arena._gen_cache.clear()
			arena.load_sector(id)
			var ident: Dictionary = arena.map_identity()
			var def: Dictionary = arena.sector_def()
			all_ok = all_ok and not ident.is_empty() and def.has("terrain") and def.has("phenomena") and not (def["phenomena"] as Dictionary).is_empty() \
				and ident["sector"] == String(id) and int(ident["index"]) == MapPool.pick(3, ex, id) and String(ident["fp"]).length() == 64
			seen["%s%d" % [id, ident.get("index", -1)]] = true
			await t._frames(1)
	t.check(all_ok, "chargement réservoir : identité {secteur, version, index, empreinte}, tracés du phénomène présents")
	t.check(SectorGenerator.attempts_made == g0 and SectorValidator.started == v0 and ReachSim.builds == r0,
		"chargement réservoir : aucun appel au générateur (%d), au validateur (%d) ni à ReachSim (%d)" % [SectorGenerator.attempts_made - g0, SectorValidator.started - v0, ReachSim.builds - r0])
	t.check(seen.size() == 8, "chargement réservoir : 4 expéditions consécutives = 4 cartes différentes par route")
	# Anticipation au refuge : décodage + habillage par tranches, même carte, toujours sans générateur.
	arena.run["expedition"] = 9
	arena._gen_cache.clear()
	arena.prefetch_routes()
	var guard: int = 0
	while not arena._pregen_queue.is_empty() and guard < 100000:
		await t.get_tree().process_frame
		guard += 1
	arena.load_sector(&"b1")
	t.check(int(arena.map_identity().get("index", -1)) == MapPool.pick(3, 9, &"b1") and SectorGenerator.attempts_made == g0 and SectorValidator.started == v0 and ReachSim.builds == r0,
		"anticipation réservoir : même carte, aucun calcul de validation")
	# Option générateur : use_pool = false rend le chemin d'origine (graine -> génération validée).
	var arena2 := await _arena(true)
	arena2.use_pool = false
	arena2.run["expedition"] = 1
	arena2.load_sector(&"b1")
	t.check(not arena2.current_gen.is_empty() and not arena2.current_gen.has("pool") and SectorValidator.started > v0, "option générateur : génération validée, sans identité de réservoir")
	arena2.queue_free()
	arena.queue_free()
	await t._frames(2)


## Une carte de chaque route : définition désérialisée = définition générée (graine d'origine, générateur actuel).
func test_deserialized_equals_generated() -> void:
	var m := MapPool.manifest()
	for pid: StringName in [&"a1", &"b1"]:
		var e: Dictionary = (m.routes[String(pid)] as Array)[0]
		var def := MapPool.load_def(pid, 0)
		var gen := SectorBuilder.build(pid, int(e["seed"]))
		t.check(not def.is_empty() and gen.has("terrain") and MapPool.def_fingerprint(def) == MapPool.def_fingerprint(gen),
			"réservoir %s/0 : désérialisée = générée (empreinte de la définition complète)" % pid)
		t.check(MapPool.fingerprint(MapPool.record_from_def(gen)) == String(e["fp"]), "réservoir %s/0 : empreinte d'enregistrement = manifeste" % pid)
	# Une carte altérée est refusée (empreinte).
	var card := load(MapPool.card_path(&"a1", 1)) as MapPoolCard
	var rec := MapPool.decode_record(card.data)
	var cells: PackedByteArray = rec["cells"]
	cells[100] = cells[100] ^ 1
	rec["cells"] = cells
	t.check(MapPool.fingerprint(rec) != String((m.routes["a1"] as Array)[1]["fp"]), "réservoir : une cellule altérée change l'empreinte")


func _snap(sector: StringName, gen: Dictionary) -> Dictionary:
	var cw := WorldState.new()
	var c := ConflictState.new()
	c.setup(cw.begin_expedition()["conflict"])
	return {"sector": sector, "entry": "", "world": cw.to_dict(), "conflict": c.to_dict(), "run": {"expedition": 2}, "heroes": {}, "gen": gen}


func test_resume_compat() -> void:
	# Reprise SANS identité de carte (ancien monde.sav / reprise) : le secteur repris reste J7.
	var arena := await _arena(true)
	arena.restore_recovery(_snap(&"a1", {}))
	await t._frames(2)
	t.check(arena.encounter == &"a1" and arena.current_gen.is_empty() and arena.sector_def().get("terrain") == null,
		"reprise sans identité : le secteur repris reste J7 (géométrie écrite à la main)")
	# Reprise AVEC identité de réservoir : exactement la même carte.
	var def := MapPool.load_def(&"b1", 17)
	var snap := _snap(&"b1", def["gen"])
	arena.restore_recovery(snap)
	await t._frames(2)
	var ident: Dictionary = arena.map_identity()
	t.check(arena.encounter == &"b1" and int(ident.get("index", -1)) == 17 and ident["fp"] == def["gen"]["pool"]["fp"] and arena.sector_def().has("terrain"),
		"reprise avec identité : même carte du réservoir (index 17)")
	var saved: Dictionary = arena.current_gen.duplicate()
	t.check(saved.has("pool") and MapPool.identity(saved) == MapPool.identity(def), "reprise : l'identité est conservée dans le point de reprise suivant")
	# Identité périmée (version ou empreinte) : J7 explicite, jamais une autre carte.
	var stale: Dictionary = (def["gen"] as Dictionary).duplicate(true)
	stale["pool"]["version"] = 999
	arena.restore_recovery(_snap(&"b1", stale))
	await t._frames(2)
	t.check(arena.current_gen.is_empty() and arena.sector_def().get("terrain") == null, "reprise : version de réservoir inconnue -> J7 explicite")
	# Réservoir actif mais flag désactivé : J7 (reprise d'une partie non J8).
	var arena2 := await _arena(false)
	arena2.restore_recovery(_snap(&"a1", {}))
	await t._frames(2)
	t.check(arena2.current_gen.is_empty() and arena2.sector_def().get("terrain") == null, "reprise sans J8 : géométrie J7 inchangée")
	arena2.queue_free()
	arena.queue_free()
	await t._frames(2)


## J8-b u5 : la grille envoyée à l'invité redonne EXACTEMENT la définition de l'hôte (identité, phénomène, placements) ;
## une identité dont l'empreinte diffère, ou des octets altérés, sont refusés.
func test_grid_transfer() -> void:
	for pid: StringName in [&"a1", &"b1"]:
		var def := MapPool.load_def(pid, 3)
		var gen: Dictionary = def["gen"]
		var back := SectorBuilder.from_grid_bytes(pid, gen, SectorBuilder.grid_bytes(def))
		t.check(not back.is_empty() and MapPool.def_fingerprint(back) == MapPool.def_fingerprint(def) and MapPool.identity(back) == MapPool.identity(def),
			"coop %s : grille envoyée = définition de l'hôte (surfaces, portes, placements, phénomène, identité du réservoir)" % pid)
		var bad: Dictionary = gen.duplicate(true)
		bad["c"] = "autre"
		t.check(SectorBuilder.from_grid_bytes(pid, bad, SectorBuilder.grid_bytes(def)).is_empty(), "coop %s : empreinte de grille différente -> refusée" % pid)
		t.check(SectorBuilder.from_grid_bytes(pid, gen, PackedByteArray([1, 2, 3])).is_empty(), "coop %s : octets altérés -> refusés" % pid)


## J8-b u5 (revue) : schéma et bornes de la carte reçue, empreinte complète (origine, placements, phénomène), carte hors réservoir.
func test_grid_hardening() -> void:
	var valid: int = 0
	for pid: StringName in [&"a1", &"b1"]:
		for i: int in MapPool.size(pid):
			var rec := MapPool.decode_record((load(MapPool.card_path(pid, i)) as MapPoolCard).data)
			if MapPool.valid_record(rec, pid):
				valid += 1
	t.check(valid == 96, "carte reçue : le schéma accepte les 96 cartes du réservoir (%d/96)" % valid)
	var def := MapPool.load_def(&"a1", 5)
	var gen: Dictionary = def["gen"]
	t.check(String(gen["pool"]["fp"]) == SectorBuilder.record_fingerprint(def), "carte reçue : l'empreinte du réservoir = empreinte de l'enregistrement envoyé")
	var rec: Dictionary = MapPool.record_from_def(def)
	var tampered: Array[Dictionary] = []
	var r1: Dictionary = rec.duplicate(true); r1["o"] = Vector2(8, 0) + (r1["o"] as Vector2); tampered.append(r1)
	var r2: Dictionary = rec.duplicate(true); (r2["spawns"] as Dictionary)["entry"] = Vector2(50, 50); tampered.append(r2)
	var r3: Dictionary = rec.duplicate(true); ((r3["phenomena"] as Dictionary)["intro"] as Dictionary)["trace"] = Vector2(1, 1); tampered.append(r3)
	var refused: int = 0
	for r: Dictionary in tampered:
		if SectorBuilder.from_grid_bytes(&"a1", gen, MapPool.pack(r)).is_empty():
			refused += 1
	t.check(refused == 3, "carte reçue : origine, placements ou tracé modifiés -> refusés par l'empreinte complète (%d/3)" % refused)
	var bad: Array[Dictionary] = []
	var b1: Dictionary = rec.duplicate(true); b1["w"] = 1 << 20; bad.append(b1)
	var b2: Dictionary = rec.duplicate(true); b2["h"] = 100000; bad.append(b2)
	var b3: Dictionary = rec.duplicate(true); b3["cells"] = PackedByteArray([1]); bad.append(b3)
	var b4: Dictionary = rec.duplicate(true); var c4: PackedByteArray = b4["cells"]; c4[3] = 9; b4["cells"] = c4; bad.append(b4)
	var b5: Dictionary = rec.duplicate(true); b5["spawns"] = "x"; bad.append(b5)
	var b6: Dictionary = rec.duplicate(true); b6.erase("phenomena"); bad.append(b6)
	var b7: Dictionary = rec.duplicate(true); ((b7["spawns"] as Dictionary)["grunts"] as Array).append(Vector2(INF, 0)); bad.append(b7)
	var b8: Dictionary = rec.duplicate(true); b8["extra"] = 1; bad.append(b8)
	var rejected: int = 0
	for r: Dictionary in bad:
		if not MapPool.valid_record(r, &"a1"):
			rejected += 1
	t.check(rejected == 8, "carte reçue : dimensions démesurées, longueurs, valeurs, types, clés manquantes ou en trop, coordonnées infinies -> schéma refusé (%d/8)" % rejected)
	t.check(SectorBuilder.from_grid_bytes(&"a1", gen, PackedByteArray([0, 0, 0, 0, 1, 2, 3, 4])).is_empty() and SectorBuilder.from_grid_bytes(&"a1", gen, PackedByteArray([255, 255, 255, 127, 1, 2, 3])).is_empty(),
		"carte reçue : taille annoncée absurde ou octets invalides -> refusés sans allocation")
	var big := PackedByteArray(); big.resize(MapPool.NET_MAX_BLOB + 1)
	t.check(SectorBuilder.from_grid_bytes(&"a1", gen, big).is_empty(), "carte reçue : message plus grand que la borne -> refusé")
	# Hors réservoir : l'empreinte d'enregistrement `rf` annoncée tient lieu d'identité.
	var gdef := SectorBuilder.build(&"a1", 300000)
	(gdef["gen"] as Dictionary)["rf"] = SectorBuilder.record_fingerprint(gdef)  # annoncée par l'hôte (gen)
	var g2: Dictionary = (gdef["gen"] as Dictionary).duplicate(true)
	var back := SectorBuilder.from_grid_bytes(&"a1", g2, SectorBuilder.grid_bytes(gdef))
	t.check(not back.is_empty() and MapPool.def_fingerprint(back) == MapPool.def_fingerprint(gdef), "carte reçue hors réservoir : acceptée avec l'empreinte d'enregistrement annoncée, définition identique")
	var g3: Dictionary = g2.duplicate(true)
	g3["rf"] = "autre"
	t.check(SectorBuilder.from_grid_bytes(&"a1", g3, SectorBuilder.grid_bytes(gdef)).is_empty(), "carte reçue hors réservoir : empreinte annoncée différente -> refusée")
	var g4: Dictionary = g2.duplicate(true)
	g4.erase("rf")
	t.check(SectorBuilder.from_grid_bytes(&"a1", g4, SectorBuilder.grid_bytes(gdef)).is_empty(), "carte reçue hors réservoir : aucune empreinte annoncée -> refusée")
