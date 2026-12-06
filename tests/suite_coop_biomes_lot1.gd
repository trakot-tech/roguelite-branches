extends RefCounted


func run(t: Node) -> void:
	var seed_value: int = 12345
	var descent := SectorBuilder.draw_puits_descent(seed_value, 1)
	var plans: Array[Dictionary] = [
		BiomeLayout.build_puits(descent, true, BiomeLayout.has_secret(seed_value), BiomeLayout.MERCHANT_VERSION),
		BiomeLayout.build_cretes(seed_value),
		BiomeLayout.build_foret(seed_value),
	]
	var fingerprints: Dictionary = {}
	for expected: Dictionary in plans:
		var biome: StringName = expected["biome_id"]
		var params := {"biome": String(biome), "seed": seed_value, "version": expected["version"]}
		if biome == BiomeLayout.PUITS:
			params["descent"] = descent
		else:
			params["passage"] = expected["passage"]
		var rebuilt := BiomeLayout.coop_plan(params)
		var fp := BiomeLayout.fingerprint(expected)
		t.check(not rebuilt.is_empty() and BiomeLayout.fingerprint(rebuilt) == fp and not fingerprints.has(fp),
			"Coop V4 : plan %s reproductible et distinct" % biome)
		fingerprints[fp] = true
		var id := WorldGraph.room_start(biome)
		var room := BiomeLayout.coop_room_def(id, expected)
		var geometry := BiomeLayout.coop_geometry(room)
		var geometry_fp := MapPool.fingerprint(geometry)
		var thresholds := BiomeLayout.coop_thresholds(room)
		var local := BiomeLayout.coop_room_def(id, expected)
		var grid: TerrainGrid = local["terrain"]
		grid = grid.duplicate_grid()
		grid.back[0] = 1 if grid.back[0] == 0 else 0
		local["terrain"] = grid
		var altered_fp := MapPool.fingerprint(BiomeLayout.coop_geometry(local))
		var raw: Variant = MapPool.unpack(MapPool.pack(geometry), MapPool.NET_MAX_RAW)
		t.check(altered_fp != geometry_fp and not BiomeLayout.coop_apply_geometry(local, raw, altered_fp),
			"Coop V4 : %s grille différente détectée et empreinte erronée refusée" % biome)
		t.check(BiomeLayout.coop_apply_geometry(local, raw, geometry_fp)
			and MapPool.fingerprint(BiomeLayout.coop_geometry(local)) == geometry_fp
			and BiomeLayout.coop_thresholds(local) == thresholds,
			"Coop V4 : %s grille autoritaire restaurée et seuils préservés" % biome)
		params["version"] = -1
		t.check(BiomeLayout.coop_plan(params).is_empty(), "Coop V4 : version inconnue du plan %s refusée" % biome)
	var legacy := {"mode": "host", "net_test": true, "net_test_legacy_coop": true}
	MainMenu._configure_flow(legacy, false)
	t.check(NetSync.PROTOCOL == 11 and not legacy.get("biomes", true) and not legacy.get("biome_rooms", true) and not legacy.get("coop_biomes", true),
		"Coop V4 : protocole 11 et parcours historique disponible pour les scénarios de compatibilité")
