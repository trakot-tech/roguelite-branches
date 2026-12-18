extends RefCounted

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const TOKEN: String = "jeton-relecture-v4"


func run(t: Node) -> void:
	var dir := "user://test_coop_biomes_relecture_%d" % Time.get_ticks_usec()
	var error_before := SaveStore.last_error
	var warning_before := SaveStore.last_warning
	var arena := _open_gains_fixture(t, dir)
	_test_join_techniques(t, arena)
	var guest := _test_guest_unlock(t, arena)
	_test_cabre(t, arena, guest)
	_test_altar(t, arena)
	await _test_gains(t, arena, dir, true)
	var shadow_dir := dir + "_secours"
	arena = _open_gains_fixture(t, shadow_dir)
	_test_guest_unlock(t, arena)
	_test_altar(t, arena)
	await _test_gains(t, arena, shadow_dir, false)
	SaveStore.last_error = error_before
	SaveStore.last_warning = warning_before


func _open_gains_fixture(t: Node, dir: String) -> TestArena:
	t.check(SaveStore.write(SaveStore.world_path(dir), "monde", {"world": {"world_seed": 12345}}),
		"Relecture coop : monde de test créé")
	return _open(t, dir)


func _open(t: Node, dir: String) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.net_config = {"mode": "host", "bind": "127.0.0.1", "port": 24996,
		"coop_biomes": true, "biomes": true, "save_dir": dir, "net_test": true,
		"recovery": "resume", "guide": false, "no_journal": true}
	(arena.get_node("Hero") as Hero).use_device_input = false
	t.add_child(arena)
	t.check(arena.net.is_host(), "Relecture coop : hôte de test démarré")
	return arena


func _test_join_techniques(t: Node, arena: TestArena) -> void:
	arena.profile.techniques.assign([&"prison_givre"])
	var legacy_arg: Variant = arena.net._join_techniques()
	var legacy_catalogue := PlayerProfile.network_techniques(legacy_arg)
	t.check(NetSync.PROTOCOL == 12 and legacy_arg is Array and legacy_catalogue == [&"prison_givre"]
		and arena.net._join_options().get("coop_v4", false),
		"Protocole 12 : le filtre historique reçoit les techniques et le registre annonce V4")
	arena.profile.techniques.clear()


func _test_guest_unlock(t: Node, arena: TestArena) -> Hero:
	var host_profile: PlayerProfile = arena.profile
	var guest_profile := PlayerProfile.new()
	var quest := ReaperQuest.new()
	for biome: StringName in ReaperQuest.MINIBOSS_BY_BIOME:
		quest.record_miniboss(biome, ReaperQuest.MINIBOSS_BY_BIOME[biome])
	quest.record_secret_boss()
	guest_profile.reaper_quest = quest.to_dict()
	arena.profile = guest_profile
	var options := arena.net._join_options()
	arena.profile = host_profile
	arena.net._apply_guest_join_options(options, false)
	t.check(not arena.faucheuse_allowed() and arena.faucheuse_allowed(NetSync.GUEST_SLOT)
		and arena.next_hero(TestArena.MAGE, NetSync.GUEST_SLOT) == TestArena.FAUCHEUSE,
		"Faucheuse : la quête de l’invité suffit pour le choix et la rotation de sa place")
	var guest := arena.spawn_guest(arena.net._guest_starting_hero(&"faucheuse"))
	arena.net.reserve_for(TOKEN)
	var travelled := arena._travel_to_sector(BiomeLayout.ENTRY, "arrival", true)
	var snap := SaveStore.read(SaveStore.recovery_path(arena.save_dir), "reprise")
	t.check(travelled and snap.get("guest_faucheuse_unlocked", false)
		and arena.recovery_problem(snap) == "", "Faucheuse : le déblocage de l’invité suit son seuil")
	if travelled and not snap.is_empty():
		arena.remove_guest()
		guest.free()
		arena.net.guest_faucheuse_unlocked = false
		arena._restore_sector_recovery(snap, BiomeLayout.ENTRY)
		guest = arena.hero_for_slot(NetSync.GUEST_SLOT)
	t.check(is_instance_valid(guest) and guest.data.hero_id == &"faucheuse",
		"Faucheuse : la reprise conserve le héros de l’invité malgré le profil hôte verrouillé")
	arena.net._apply_guest_join_options({}, true)
	t.check(arena.faucheuse_allowed(NetSync.GUEST_SLOT)
		and not arena.net._join_options().get("faucheuse_unlocked", true),
		"Faucheuse : un retour du même jeton sans le champ conserve son déblocage")
	arena.net._apply_guest_join_options({}, false)
	t.check(arena.net._guest_starting_hero(&"faucheuse") == &"mage",
		"Faucheuse : une nouvelle place sans déblocage revient au Mage")
	guest.swap_data(TestArena.MAGE)
	arena.set_guest_absent(false)
	return guest


func _test_cabre(t: Node, arena: TestArena, guest: Hero) -> void:
	var travelled := arena._travel_to_sector(BiomeLayout.MERCHANT, "arrival")
	t.check(travelled and is_instance_valid(arena.biome_merchant), "Cabre : salle et boutique créées")
	if not travelled or not is_instance_valid(arena.biome_merchant):
		return
	var shop: BiomeMerchant = arena.biome_merchant
	var stock := BiomeRoomState.shop(arena.run, NetSync.GUEST_SLOT, true)
	var relic := StringName(stock.get(BiomeRoomState.RELIC_OFFER, ""))
	guest.position = shop.position + BiomeMerchant.RELIC_OFFSET
	var equipped := guest.add_stat_relic(relic)
	var viewer: Hero = TestArena.HERO_SCENE.instantiate()
	viewer.player_slot = NetSync.GUEST_SLOT
	viewer.data = TestArena.MAGE
	viewer.use_device_input = false
	arena.add_child(viewer)
	viewer.apply_net_state(guest.net_state(), TestArena.hero_data_by_id)
	shop.update_offer(viewer, arena.run, 0.0, true, true, false, 2 * BiomeMerchant.RELIC_PRICE)
	t.check(equipped and shop._relic_caption.text.contains("Déjà équipée"),
		"Cabre : l’instantané donne à l’invité le motif de refus pour un doublon")
	guest.stat_relics.clear()
	for def: Dictionary in RelicStats.ALL:
		var id: StringName = def["id"]
		if id != relic and BiomeRoomState.is_shop_relic(def):
			guest.add_stat_relic(id)
	viewer.apply_net_state(guest.net_state(), TestArena.hero_data_by_id)
	shop.update_offer(viewer, arena.run, 0.0, true, true, false, 2 * BiomeMerchant.RELIC_PRICE)
	t.check(guest.stat_relics.size() == RelicDefs.SLOTS and shop._relic_caption.text.contains("Inventaire plein"),
		"Cabre : l’invité voit aussi que son inventaire est plein")
	viewer.free()


func _test_altar(t: Node, arena: TestArena) -> void:
	var travelled := arena._travel_to_sector(BiomeLayout.ALTAR, "arrival")
	var offers := _altar_offers(arena)
	t.check(travelled and offers.size() == 2, "Halte : un socle d’arme pour chacune des deux places")
	if not travelled or offers.size() != 2:
		return
	var host_offer: RewardPedestal = offers.get(NetSync.HOST_SLOT, null)
	var guest_offer: RewardPedestal = offers.get(NetSync.GUEST_SLOT, null)
	if not is_instance_valid(host_offer) or not is_instance_valid(guest_offer):
		t.check(false, "Halte : les deux socles ont des propriétaires distincts")
		return
	var guest_id: StringName = guest_offer.offer_id
	var host_id: StringName = host_offer.offer_id
	var guest := arena.hero_for_slot(NetSync.GUEST_SLOT)
	guest_offer._grant(arena.hero, -1)
	t.check(not guest_offer.is_taken, "Halte : l’hôte ne peut pas prendre l’offre de l’invité")
	arena.net._guest_peer = 2
	arena.net._guest_ready_visit = arena.sector_version
	guest.position = guest_offer.position
	guest.intent.interact_held = true
	guest_offer._physics_process(RewardPedestal.TAKE_TIME)
	guest.intent.interact_held = false
	arena.net._guest_peer = 0
	t.check(guest.loadout.weapon_upgrades.has(guest_id) and host_offer.active and not host_offer.is_taken,
		"Halte : la prise invitée laisse l’offre hôte disponible")
	var snap := SaveStore.read(SaveStore.recovery_path(arena.save_dir), "reprise")
	t.check(arena.recovery_problem(snap) == "", "Halte : le seuil écrit après la prise reste valide")
	if snap.is_empty():
		return
	arena.remove_guest()
	guest.free()
	arena._restore_sector_recovery(snap, BiomeLayout.ALTAR)
	guest = arena.hero_for_slot(NetSync.GUEST_SLOT)
	offers = _altar_offers(arena)
	host_offer = offers.get(NetSync.HOST_SLOT, null)
	t.check(offers.size() == 1 and is_instance_valid(host_offer) and host_offer.offer_id == host_id
		and is_instance_valid(guest) and guest.absent and guest.loadout.weapon_upgrades.has(guest_id),
		"Halte : seule l’offre hôte revient et l’invité garde son amélioration")
	if is_instance_valid(host_offer):
		arena.hero.position = host_offer.position
		arena.hero.intent.interact_held = true
		host_offer._physics_process(RewardPedestal.TAKE_TIME)
		arena.hero.intent.interact_held = false
		t.check(arena.hero.loadout.weapon_upgrades.has(host_id) and _altar_offers(arena).is_empty(),
			"Halte : l’hôte prend sa propre offre après la reprise")


func _altar_offers(arena: TestArena) -> Dictionary:
	var offers: Dictionary = {}
	for child: Node in arena.actors.get_children():
		if is_instance_valid(child) and child is RewardPedestal and child.offer_kind == &"arme" \
				and child.active and not child.is_taken:
			offers[child.owner_slot] = child
	return offers


func _test_gains(t: Node, arena: TestArena, dir: String, block_shadow: bool) -> void:
	var recovery_path := SaveStore.recovery_path(dir)
	var gains_path := PlayerProfile.path_for(dir) + ".gains"
	var shadow_path := gains_path + ".shadow"
	var barrier := gains_path + ".tmp"
	var shadow_barrier := shadow_path + ".tmp"
	t.check(DirAccess.make_dir_absolute(barrier) == OK, "Gains : panne d’écriture .gains provoquée")
	if block_shadow:
		t.check(DirAccess.make_dir_absolute(shadow_barrier) == OK, "Gains : panne d’écriture du secours provoquée")
	var recipient := arena.net.coop_reward_recipient(NetSync.GUEST_SLOT)
	t.check(not recipient.is_empty(), "Gains : les lots sont réservés au jeton de l’invité")
	var reward := {"hero": &"mage", "xp": 2}
	var expected := {"premier": reward, "suivant": reward}
	arena._coop_sector_profile_rewards = {recipient: {"premier": reward}}
	var first := arena._travel_to_sector(BiomeLayout.CACHOT, "from_altar")
	arena._coop_sector_profile_rewards = {recipient: {"suivant": reward}}
	var second := arena._travel_to_sector(BiomeLayout.MERCHANT, "arrival")
	var snap := SaveStore.read(recovery_path, "reprise")
	var pending: Dictionary = snap.get("coop_threshold_rewards", {}).get(recipient, {})
	t.check(first and second and not snap.is_empty() and not FileAccess.file_exists(gains_path),
		"Gains : les deux seuils sont écrits pendant la panne du principal")
	if block_shadow:
		t.check(not FileAccess.file_exists(shadow_path) and pending == expected,
			"Gains : le deuxième seuil conserve les deux lots pendant la double panne")
	else:
		var shadow := SaveStore.read(shadow_path, "gains_coop_v4")
		t.check(shadow.get("pending", {}).get(recipient, {}) == expected,
			"Gains : le secours durable contient les deux lots du deuxième seuil")

	expected["cloture"] = reward
	arena._coop_sector_profile_rewards = {recipient: {"cloture": reward}}
	arena.load_sector(SectorDefs.START)
	if block_shadow:
		snap = SaveStore.read(recovery_path, "reprise")
		pending = snap.get("coop_threshold_rewards", {}).get(recipient, {})
		t.check(pending == expected, "Gains : la reprise de clôture conserve les trois lots")
	else:
		var shadow := SaveStore.read(shadow_path, "gains_coop_v4")
		t.check(shadow.get("pending", {}).get(recipient, {}) == expected and not SaveStore.recovery_exists(dir),
			"Gains : le secours conserve les trois lots et permet d’effacer la reprise")
	arena.net.close()  # libère le port fixe avant le redémarrage (sinon « Couldn't create an ENet host »)
	await t._cleanup(arena)

	arena = _open(t, dir)
	t.check(arena.encounter == SectorDefs.START and SaveStore.recovery_exists(dir) == block_shadow
		and arena.net._coop_pending_batch(recipient) == expected
		and not FileAccess.file_exists(gains_path),
		"Gains : au redémarrage, les trois lots reviennent %s" % (
			"depuis la reprise conservée" if block_shadow else "depuis le secours durable"))
	DirAccess.remove_absolute(barrier)
	if block_shadow:
		DirAccess.remove_absolute(shadow_barrier)
		arena.net._pump_coop_profile_rewards(Time.get_ticks_msec() + 2000)
		var disk := SaveStore.read(gains_path, "gains_coop_v4")
		t.check(disk.get("pending", {}).get(recipient, {}) == expected and not SaveStore.recovery_exists(dir),
			"Gains : la reprise est effacée après persistance des trois lots dans .gains")
	await t._cleanup(arena)
	for filename: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(filename))
	DirAccess.remove_absolute(dir)
