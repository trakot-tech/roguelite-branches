extends RefCounted

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")


func run(t: Node) -> void:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.net_config = {"net_test": true}
	t.add_child(arena)
	# Le scénario ENet vérifie les vrais pairs. Ici tout se passe avant le prochain pas physique.
	arena.net.mode = NetSync.Mode.HOST
	arena.coop_biomes_active = true
	arena.world.world_seed = 12345
	arena.net._guest_peer = 2
	var host := arena.local_hero()
	var guest := arena.spawn_guest(&"mage")
	arena.run["biome"] = String(BiomeLayout.FORET)
	arena.load_sector(BiomeLayout.FORET_ROOTS, String(BiomeLayout.FORET_ENTRY))
	_test_doors(t, arena, host, guest)
	arena.net._guest_peer = 0
	arena.net.mode = NetSync.Mode.SOLO
	await t._cleanup(arena)


func _test_doors(t: Node, arena: TestArena, host: Hero, guest: Hero) -> void:
	var west := arena.gate_by_id(BiomeLayout.FORET_ENTRY)
	var east := arena.gate_by_id(BiomeLayout.FORET_PASSAGE)
	var visit: int = arena.sector_version
	if not is_instance_valid(west) or not is_instance_valid(east):
		t.check(false, "Portes V4 : la bifurcation de la Forêt possède deux seuils utilisables")
		return
	host.position = RunGraph.gate_foot(west.data)
	guest.position = RunGraph.gate_foot(east.data)
	arena.net._guest_ready_visit = visit
	arena._process_gates(SectorGate.HOLD_TIME)
	t.check(arena.sector_version == visit and west.hold == 0.0 and east.hold == 0.0,
		"Portes V4 : chacun à sa porte ne lance aucun passage")

	host.position = guest.position
	east.hold = 0.5
	arena.net._guest_ready_visit = visit - 1
	arena._process_gates(SectorGate.HOLD_TIME)
	t.check(arena.sector_version == visit and east.hold == 0.0,
		"Portes V4 : une ancienne confirmation ne suffit pas et annule le maintien")
	arena.net._guest_ready_visit = visit
	guest.state = Hero.State.DEAD
	arena._process_gates(SectorGate.HOLD_TIME)
	t.check(arena.sector_version == visit and east.hold == 0.0,
		"Portes V4 : les deux héros dans l’ouverture, dont un à terre, restent sur place")

	guest.revive_in_place()
	host.health.hp = 63
	var guest_hp: int = guest.health.hp
	host.ultimate_charge = 31.0
	var kit := host.kit
	var reward_id: StringName = RelicStats.ALL[0]["id"]
	arena._add_reward(NetSync.GUEST_SLOT, {"kind": &"bonus", "id": reward_id}, guest.position)
	var old_entry: String = east.data["entry"]
	east.data["entry"] = "inconnu"
	arena._process_gates(SectorGate.HOLD_TIME)
	t.check(arena.sector_version == visit and arena.encounter == BiomeLayout.FORET_ROOTS,
		"Portes V4 : une arrivée absente du plan ne change pas la visite")
	east.data["entry"] = old_entry

	arena._process_gates(SectorGate.HOLD_TIME)
	# L'ancien nœud reste vivant jusqu'à la fin de la frame.
	arena._take_gate(west)
	var crossed: bool = arena.sector_version == visit + 1 and arena.encounter == BiomeLayout.FORET_PASSAGE
	t.check(crossed and arena.net._guest_gated() and west.hold == 0.0 and east.hold == 0.0,
		"Portes V4 : un seul passage et remise à zéro des maintiens et de la confirmation")
	if not crossed:
		return
	var back := arena.gate_by_id(BiomeLayout.FORET_ROOTS)
	var foot: Vector2 = arena.sector_def()["entries"][old_entry]
	t.check(host.position == foot and guest.position == foot and not back.contains(host) and not back.contains(guest),
		"Portes V4 : les deux héros arrivent au seuil annoncé hors de la porte")
	var offers: Array = BiomeRoomState.read(arena.run, BiomeLayout.FORET_ROOTS).get("offers", [])
	t.check(offers.size() == 1 and offers[0].get("slot", -1) == NetSync.GUEST_SLOT
		and offers[0].get("id", &"") == reward_id, "Portes V4 : l’offre est gardée avec sa place")
	t.check(host.health.hp == 63 and guest.health.hp == guest_hp and host.ultimate_charge == 31.0 and host.kit == kit,
		"Portes V4 : le déplacement conserve les PV et le kit d’expédition")

	var offer_position: Vector2 = offers[0].get("pos", Vector2.INF) if offers.size() == 1 else Vector2.INF
	var return_foot := RunGraph.gate_foot(back.data)
	host.position = return_foot
	guest.position = return_foot
	arena.net._guest_ready_visit = arena.sector_version
	arena._process_gates(SectorGate.HOLD_TIME)
	var restored: Array[RewardPedestal] = []
	for node: Node in arena.actors.get_children():
		if is_instance_valid(node) and node is RewardPedestal:
			restored.append(node as RewardPedestal)
	t.check(arena.encounter == BiomeLayout.FORET_ROOTS and arena.sector_version == visit + 2
		and restored.size() == 1 and restored[0].owner_slot == NetSync.GUEST_SLOT
		and restored[0].offer_id == reward_id and restored[0].position == offer_position,
		"Portes V4 : le retour rétablit une seule offre, au même endroit et pour la même place")
