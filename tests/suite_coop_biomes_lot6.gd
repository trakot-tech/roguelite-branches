extends RefCounted


func run(t: Node) -> void:
	var arena := TestArena.new()
	arena.world.world_seed = 12345
	var started := arena.world.begin_expedition()
	var conflict := ConflictState.new()
	conflict.setup(started["conflict"])
	var legacy := {"sector": &"a1", "entry": "arrival", "mode": "host",
		"world": arena.world.to_dict(), "conflict": conflict.to_dict(),
		"run": {"expedition": started["expedition"]}, "heroes": {NetSync.HOST_SLOT: {}}}
	t.check(arena.recovery_problem(legacy) == "" and TestArena.recovery_flow(legacy) == "communautes",
		"Reprise V4 : ancien fichier hôte sans champs duo lu au format historique")

	arena.coop_biomes_active = true
	var saved_run := {"expedition": started["expedition"], "biome": String(BiomeLayout.PUITS),
		"puits_layout_version": BiomeLayout.MERCHANT_VERSION,
		"puits_descent": SectorBuilder.draw_puits_descent(arena.world.world_seed, started["expedition"])}
	var params := TestArena._coop_saved_plan_params(BiomeLayout.PUITS, arena.world.world_seed, saved_run)
	var plan := BiomeLayout.coop_plan(params)
	var room := BiomeLayout.coop_room_def(BiomeLayout.CACHOT, plan)
	var pin := arena._coop_room_identity(BiomeLayout.CACHOT, "arrival", room, params)
	var snap := {"sector": BiomeLayout.CACHOT, "entry": "arrival", "sector_version": 3,
		"world": arena.world.to_dict(), "run": saved_run, "conflict": {}, "flow": "biomes", "mode": "host",
		"biome_layout": pin, "guest_token": "jeton-reprise",
		"heroes": {NetSync.HOST_SLOT: {"hero": &"sabreur"}, NetSync.GUEST_SLOT: {"hero": &"mage"}}}
	t.check(arena.recovery_problem(snap) == "", "Reprise V4 : seuil accepté pour une session coop V4")
	arena.coop_biomes_active = false
	t.check(arena.recovery_problem(snap) != "", "Reprise V4 : seuil coop refusé hors d’une session compatible")
	arena.coop_biomes_active = true
	var changed := snap.duplicate(true)
	changed["biome_layout"]["plan"] = "empreinte-altérée"
	t.check(arena.recovery_problem(changed).contains("empreinte"), "Reprise V4 : plan divergent refusé")

	var dir := "user://test_coop_biomes_lot6_%d" % Time.get_ticks_usec()
	var path := SaveStore.recovery_path(dir)
	var key := "%s/%s" % [BiomeLayout.PUITS, BiomeLayout.CACHOT]
	var next := "%s/%s" % [BiomeLayout.PUITS, BiomeLayout.DESCENTE]
	var error_before := SaveStore.last_error
	var warning_before := SaveStore.last_warning
	BiomeRoomState.credit_coop_clear(saved_run, key, 5)
	t.check(SaveStore.write(path, "reprise", snap, true), "Reprise V4 : seuil et crédit répliqués sur disque")
	var bad := FileAccess.open(path, FileAccess.WRITE)
	t.check(bad != null, "Reprise V4 : fichier principal ouvert pour le corrompre")
	if bad != null:
		bad.store_string("{}")
		bad.close()
		var recovered := SaveStore.read(path, "reprise")
		t.check(SaveStore.last_error.contains("copie de secours") and recovered == snap,
			"Reprise V4 : le secours contient le seuil et le crédit 3/2")
		var recovered_run: Dictionary = recovered.get("run", {})
		BiomeRoomState.credit_coop_clear(recovered_run, key, 5)
		BiomeRoomState.credit_coop_clear(recovered_run, next, 5)
		t.check(BiomeRoomState.coop_receipt(recovered_run, key) == Vector2i(3, 2)
			and BiomeRoomState.coop_receipt(recovered_run, next) == Vector2i(2, 3)
			and BiomeRoomState.coop_gold(recovered_run, NetSync.HOST_SLOT) == 5
			and BiomeRoomState.coop_gold(recovered_run, NetSync.GUEST_SLOT) == 5,
			"Reprise V4 : le rejeu conserve l’alternance et ne paie qu’une fois")
	SaveStore.clear(path)
	DirAccess.remove_absolute(dir)
	SaveStore.last_error = error_before
	SaveStore.last_warning = warning_before
	arena.free()
