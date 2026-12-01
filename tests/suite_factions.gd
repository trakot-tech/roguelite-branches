extends RefCounted

const ARENA := preload("res://scenes/arena/test_arena.tscn")

var t: Node


func run(runner: Node) -> void:
	t = runner
	test_legacy()
	await test_carrefour()


func test_legacy() -> void:
	var w := WorldState.from_dict({"world_seed": 418})
	var plan: Dictionary = w.begin_expedition()["conflict"]
	var twin := WorldState.from_dict({"world_seed": 418})
	t.check(plan == twin.begin_expedition()["conflict"] and plan["post_owner"] == WorldState.PUITS,
		"Factions : ancien monde sans historique et même plan pour le même état et la même graine")
	var target: StringName = plan["attacker"]
	plan.erase("post_owner")
	var st := ConflictState.from_dict({"plan": plan, "team_hits": {target: 9}})
	st.resolve(target, "offscreen")
	w.apply_conflict(st.result())
	st.settle_knowledge(w)
	var opposite := WorldState.opposing(target)
	t.check(w.relations[target]["grudge"] == 6 and w.relations[opposite]["debt"] == 6,
		"Factions : ancien épisode tout vu, plafond et aucune double application")


func make_arena() -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.generated_routes = false
	arena.dug_sites_enabled = false
	arena.net_config = {"net_test": true}
	var hero: Hero = arena.get_node("Hero")
	hero.use_device_input = false
	t.add_child(arena)
	return arena


func test_carrefour() -> void:
	var host := make_arena()
	host.spawn_guest(&"mage")
	host.load_sector(SectorDefs.CONVERGENCE, "from_a")
	var director := host.conflict_director
	var st := host.conflict
	var raiders: Array[FactionUnit] = []
	var defenders: Array[FactionUnit] = []
	for unit: FactionUnit in director.units:
		var camp := raiders if unit.faction == st.attacker else defenders
		camp.append(unit)
		unit.position = Vector2(1000, 320)
	var target := raiders[0]
	var messenger := raiders[-1]
	target.position.x = 300
	defenders[0].position.x = 330
	# Seul un adversaire voit le coup, porté par l'invité sur la simulation hôte.
	target.receive_hit(DamageInfo.from_player(NetSync.GUEST_SLOT, 1, &"suite_factions"), null)
	defenders[0].position.x = 1000
	messenger.position.x = 600
	messenger.receive_hit(DamageInfo.from_player(NetSync.GUEST_SLOT, 1, &"suite_factions"), null)
	target.receive_hit(DamageInfo.from_player(NetSync.GUEST_SLOT, 10000, &"suite_factions"), null)
	director.resolve_offscreen()
	var w := host.world
	t.check(st.first_engagement.get("slot") == NetSync.GUEST_SLOT
		and w.relations[st.defender]["debt"] == 1 and w.relations[st.attacker]["grudge"] == 0,
		"Factions : dette du témoin adverse, aucune rancune de la victime morte ni du porteur encore en scène")
	t.check(host.gate_by_id(&"to_lair").is_open, "Factions : accès au chef ouvert avec le poste")

	# Une attaque tardive vue par les deux camps, puis le rapport du porteur à sa sortie.
	var other := raiders[1]
	other.position.x = 570
	defenders[1].position.x = 630
	messenger.receive_hit(DamageInfo.from_player(NetSync.HOST_SLOT, 1, &"suite_factions"), null)
	messenger.carried_out.emit(messenger)
	# Une victime isolée survivante qui reste sur place ne transmet aucun rapport.
	var isolated := defenders[0]
	isolated.position.x = 280
	isolated.receive_hit(DamageInfo.from_player(NetSync.HOST_SLOT, 1, &"suite_factions"), null)
	var pillage := w.history.duplicate(true)
	var water := [w.water(st.attacker), w.water(st.defender)]
	var slot_state := ConflictState.from_dict(st.to_dict())
	host.conflict = slot_state  # comme à la reprise de l'entrée du secteur suivant
	t.check(w.relations[st.attacker]["grudge"] == 0 and w.relations[st.defender]["debt"] == 1,
		"Factions : mémoire tardive et rapport en attente du refuge")
	host.load_sector(SectorDefs.START)
	t.check(w.history == pillage and w.conflicts_resolved == 1
		and [w.water(st.attacker), w.water(st.defender)] == water
		and w.relations[st.attacker]["grudge"] == 2 and w.relations[st.defender]["debt"] == 2
		and w.relations[st.defender]["grudge"] == 0 and w.relations[st.attacker]["debt"] == 0,
		"Factions : reprise, rapport et coups tardifs appliqués au refuge sans rejouer le pillage")
	slot_state.settle_knowledge(w)
	t.check(w.relations[st.attacker]["grudge"] == 2 and w.relations[st.defender]["debt"] == 2,
		"Factions : la clôture de la mémoire ne crédite aucun coup une deuxième fois")

	var owner := st.winner
	var saved := WorldState.from_dict(w.to_dict())
	host.load_sector(SectorDefs.CONVERGENCE, "from_b")
	t.check(owner == st.attacker and owner != WorldState.PUITS and saved.carrefour_owner() == owner
		and host.faction_post != null and host.faction_post.faction == owner,
		"Factions : changement de fanion à l'expédition suivante, reconstruit depuis le monde sauvé")
	var m := host.meta()
	var guest_view := make_arena()
	guest_view.net.client_session_ended = true
	guest_view._client_sector_version = int(m["sv"])
	guest_view.load_sector(SectorDefs.CONVERGENCE, "from_b")
	var old_meta := m.duplicate(true)
	old_meta.erase("post_owner")
	guest_view.client_apply_meta(old_meta)
	t.check(guest_view.faction_post == null and guest_view.conflict_director == null,
		"Factions : un ancien hôte peut omettre le poste, l'invité ne simule aucun conflit")
	guest_view.client_apply_meta(m)
	t.check(guest_view.faction_post != null and guest_view.faction_post.faction == owner
		and guest_view.world.history.is_empty(),
		"Factions : l'invité affiche le poste autoritaire sans modifier son monde local")
	host.queue_free()
	guest_view.queue_free()
	await t._frames(2)
