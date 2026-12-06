extends RefCounted

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")


func run(t: Node) -> void:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.net_config = {"net_test": true}
	t.add_child(arena)
	arena.net.mode = NetSync.Mode.HOST
	t.check(not arena.can_view_world_map() and not arena.can_view_biome_map(),
		"Voyage V4 : les cartes restent hors de la coop publique")
	arena.coop_biomes_active = true
	arena.net._guest_peer = 2
	var guest := arena.spawn_guest(&"mage")
	var host := arena.local_hero()
	arena.world.world_seed = 12345
	arena.run["biome"] = String(BiomeLayout.PUITS)
	arena.run["puits_layout_version"] = BiomeLayout.MERCHANT_VERSION
	var descent := SectorBuilder.draw_puits_descent(arena.world.world_seed, int(arena.run["expedition"]))
	arena.run["puits_descent"] = descent
	arena.load_sector(BiomeLayout.RESERVE, "arrival")
	_test_travel(t, arena, host, guest, descent)
	arena.net._guest_peer = 0
	arena.net.mode = NetSync.Mode.SOLO
	await t._cleanup(arena)


func _test_travel(t: Node, arena: TestArena, host: Hero, guest: Hero, descent: Dictionary) -> void:
	var visit: int = arena.sector_version
	arena.net._guest_ready_visit = visit
	var foot := arena._coop_travel_marker(arena.sector_def(), false)
	t.check(arena.encounter == BiomeLayout.RESERVE and foot.is_finite(), "Voyage V4 : réserve et repère chargés")
	if arena.encounter != BiomeLayout.RESERVE or not foot.is_finite():
		return
	host.position = foot
	guest.position = foot
	t.check(not arena.teleport_in_biome(BiomeLayout.ENTRY) and arena.sector_version == visit,
		"Voyage V4 : le repère inconnu ne figure pas parmi les destinations")
	(arena.run["rooms_visited"] as Dictionary)[String(BiomeLayout.ENTRY)] = true

	guest.position += Vector2(3.0 * TestArena.COOP_TRAVEL_RADIUS, 0)
	t.check(not arena.teleport_in_biome(BiomeLayout.ENTRY) and arena.sector_version == visit,
		"Voyage V4 : un héros éloigné interdit le départ")
	guest.position = foot
	guest.state = Hero.State.DEAD
	t.check(not arena.teleport_in_biome(BiomeLayout.ENTRY) and arena.sector_version == visit,
		"Voyage V4 : les deux héros au repère doivent être debout")
	guest.revive_in_place()

	arena.run["puits_descent"] = {}
	var before := arena.run.duplicate(true)
	var old_gates := arena.gates.duplicate()
	var guest_hp: int = guest.health.hp
	t.check(not arena.teleport_in_biome(BiomeLayout.ENTRY) and arena.sector_version == visit
		and arena.encounter == BiomeLayout.RESERVE and arena.hud.banner.begins_with("Chargement impossible")
		and arena.run == before and arena.gates == old_gates and not arena.net._guest_gated()
		and host.position == foot and guest.position == foot and guest.health.hp == guest_hp,
		"Voyage V4 : un plan illisible conserve la salle, l'état, les positions et la confirmation")
	arena.run["puits_descent"] = descent

	arena.teleport_in_biome(BiomeLayout.ENTRY)
	var serial: int = arena._coop_travel_pending.get("id", -1)
	t.check(serial > 0 and arena.sector_version == visit, "Voyage V4 : la préparation laisse le duo au départ")
	arena.confirm_coop_travel(serial, visit, false)
	t.check(arena.sector_version == visit and arena._coop_travel_pending.is_empty()
		and arena.hud.banner.contains("Chargement impossible"), "Voyage V4 : l'invité refuse le plan et le duo reste au départ")
	arena.teleport_in_biome(BiomeLayout.ENTRY)
	var next_serial: int = arena._coop_travel_pending.get("id", -1)
	guest.position += Vector2(3.0 * TestArena.COOP_TRAVEL_RADIUS, 0)
	arena.confirm_coop_travel(next_serial, visit, true)
	t.check(arena.sector_version == visit and arena._coop_travel_pending.is_empty()
		and arena.hud.banner.contains("Réunissez"), "Voyage V4 : l'accord ne rend pas un repère quitté valide")
	guest.position = foot

	arena.teleport_in_biome(BiomeLayout.ENTRY)
	arena.confirm_coop_travel(serial, visit, true)
	t.check(arena.sector_version == visit, "Voyage V4 : l'ancienne confirmation ne valide pas le nouvel essai")
	arena.confirm_coop_travel(int(arena._coop_travel_pending.get("id", -1)), visit, true)
	t.check(arena.encounter == BiomeLayout.ENTRY
		and arena.sector_version == visit + 1 and arena.net._guest_gated() and guest.health.hp == guest_hp,
		"Voyage V4 : la même commande réussit après restauration du chargement")
	for gate: SectorGate in arena.gates:
		t.check(not gate.contains(host) and not gate.contains(guest) and gate.hold == 0.0,
			"Voyage V4 : arrivée des deux héros hors seuil")
	t.check(not arena.arbitrate_coop_travel(false, BiomeLayout.RESERVE, visit).is_empty()
		and arena.sector_version == visit + 1, "Voyage V4 : la visite consommée refuse une deuxième demande")
