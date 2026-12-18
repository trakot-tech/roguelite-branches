extends RefCounted

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")


func run(t: Node) -> void:
	await _test_replay(t, false)
	await _test_replay(t, true)


func _test_replay(t: Node, absent: bool) -> void:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.net_config = {"net_test": true}
	t.add_child(arena)
	var bestiary_before := Bestiary.enabled
	var error_before := SaveStore.last_error
	var warning_before := SaveStore.last_warning
	Bestiary.enabled = true
	arena.net.mode = NetSync.Mode.HOST
	arena.coop_biomes_active = true
	var guest := arena.spawn_guest(&"mage")
	arena.net_config["local_guest"] = true
	arena.world.world_seed = 12345
	arena.run["biome"] = String(BiomeLayout.PUITS)
	arena.run["puits_layout_version"] = BiomeLayout.MERCHANT_VERSION
	arena.run["puits_descent"] = SectorBuilder.draw_puits_descent(
		arena.world.world_seed, int(arena.run.get("expedition", 0)))
	arena.save_dir = "user://test_coop_biomes_lot4_%d" % Time.get_ticks_usec()
	_check_replay(t, arena, guest, absent)
	arena.net.mode = NetSync.Mode.SOLO
	var dir: String = arena.save_dir
	await t._cleanup(arena)
	SaveStore.clear(SaveStore.recovery_path(dir))
	DirAccess.remove_absolute(dir)
	Bestiary.enabled = bestiary_before
	SaveStore.last_error = error_before
	SaveStore.last_warning = warning_before


func _check_replay(t: Node, arena: TestArena, guest: Hero, absent: bool) -> void:
	t.check(BiomeRoomState.valid_coop_economy({}), "Or V4 : les champs de l’économie restent facultatifs")
	var key := arena._biome_route_key(BiomeLayout.CACHOT)
	arena.run[TestArena.ROUTE_ENCOUNTERS] = {key: {
		"grunts": [Vector2(350, 320)], "beasts": [{
			"kind": &"chauve_souris", "variant": Beast.Variant.GIVRE,
			"pos": Vector2(320, 320), "corruption_target": true,
		}],
	}}
	arena.load_sector(BiomeLayout.CACHOT, "arrival")
	t.check(arena.encounter == BiomeLayout.CACHOT and arena._remaining == 2,
		"Or V4 : le Cachot charge une vraie cible et un autre ennemi")
	if arena.encounter != BiomeLayout.CACHOT or arena._remaining != 2:
		return
	var prior_guest_gold := 7 if absent else 0
	if absent:
		BiomeRoomState.add_coop_gold(arena.run, NetSync.GUEST_SLOT, prior_guest_gold)
	var guest_share := 0 if absent else 2
	var guest_gold := prior_guest_gold + guest_share
	var label := "Or V4 (invité absent)" if absent else "Or V4 (invité présent)"
	t.check(arena.write_recovery("arrival"), label + " : seuil du Cachot écrit")
	arena.set_guest_absent(absent)
	_clear_room(arena)
	var offers := _offers(arena, NetSync.GUEST_SLOT)
	t.check(guest.absent == absent and arena._resolved
		and arena.coop_gold_view(NetSync.GUEST_SLOT) == Vector2i(guest_gold, guest_share)
		and offers.is_empty() == absent,
		label + " : le nettoyage respecte le solde antérieur et l’éligibilité à l’offre")
	arena._remember_room_offers()
	arena.load_sector(BiomeLayout.MERCHANT, "arrival")
	arena.load_sector(BiomeLayout.CACHOT, "from_merchant")
	arena.set_guest_absent(false)
	t.check(not guest.absent and arena._remaining == 0
		and arena.coop_gold_view(NetSync.GUEST_SLOT) == Vector2i(guest_gold, guest_share)
		and _offers(arena, NetSync.GUEST_SLOT) == offers,
		label + " : la revisite conserve le solde et l’état de l’offre")

	var path := SaveStore.recovery_path(arena.save_dir)
	var resumed := SaveStore.read(path, "reprise")
	var saved_run: Dictionary = resumed.get("run", {})
	var backup := SaveStore.read(path + ".bak", "reprise")
	t.check(BiomeRoomState.valid_coop_economy(saved_run)
		and BiomeRoomState.coop_gold(saved_run, NetSync.HOST_SLOT) == 3
		and BiomeRoomState.coop_gold(saved_run, NetSync.GUEST_SLOT) == guest_gold
		and BiomeRoomState.coop_receipt(saved_run, key) == Vector2i(3, guest_share)
		and backup.get("run", {}).get(BiomeRoomState.COOP_WALLET, {}) == saved_run.get(BiomeRoomState.COOP_WALLET, {}),
		label + " : reçu, soldes et alternance sont écrits ensemble dans le principal et le secours")
	if resumed.is_empty():
		return
	arena.remove_guest()
	arena._restore_sector_recovery(resumed, BiomeLayout.CACHOT)
	t.check(arena._remaining == 2, label + " : la reprise remet en jeu les ennemis du seuil")
	arena.set_guest_absent(absent)
	_clear_room(arena)
	t.check(arena._resolved and arena.coop_gold_view(NetSync.HOST_SLOT) == Vector2i(3, 3)
		and arena.coop_gold_view(NetSync.GUEST_SLOT) == Vector2i(guest_gold, guest_share),
		label + " : rejouer le nettoyage conserve les deux soldes")
	if absent:
		t.check(_offers(arena, NetSync.GUEST_SLOT).is_empty(),
			label + " : rejouer le nettoyage ne crée pas d’offre pour l’invité")
	var second_key := arena._biome_route_key(BiomeLayout.DESCENTE)
	BiomeRoomState.credit_coop_clear(arena.run, second_key, TestArena.CORRUPTION_ROUTE_GOLD)
	t.check(BiomeRoomState.coop_receipt(arena.run, second_key) == Vector2i(2, 3)
		and BiomeRoomState.coop_gold(arena.run, NetSync.HOST_SLOT) == 5
		and BiomeRoomState.coop_gold(arena.run, NetSync.GUEST_SLOT) == guest_gold + 3,
		label + " : le nettoyage suivant à deux donne la pièce supplémentaire à l’invité")


func _offers(arena: TestArena, slot: int) -> Array:
	var offers: Array = []
	for node: Node in arena.actors.get_children():
		if is_instance_valid(node) and node is RewardPedestal:
			if node.owner_slot == slot and node.active and not node.is_taken:
				offers.append([node.offer_kind, node.offer_id, node.position])
	return offers


func _clear_room(arena: TestArena) -> void:
	for node: Node in arena.actors.get_children():
		if is_instance_valid(node) and node is Enemy and node.is_alive():
			node.receive_hit(DamageInfo.make(10000, &"test_or"), null)
