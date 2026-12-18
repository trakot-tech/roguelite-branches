extends RefCounted

func run(t: Node) -> void:
	var host := OrganicaHeart.new()
	var guest := OrganicaHeart.new()
	t.add_child(host)
	t.add_child(guest)
	host.set_physics_process(false)
	guest.set_physics_process(false)
	var old := host.net_state()
	t.check(not old.has("block_visible_scars") and OrganicaHeart.scar_tier(host.health.hp, host.health.max_hp) == 0,
		"CB41 cœur : OFF sans champ additionnel et intact sans marque")
	host.block_visible_scars = true
	var maximum := host.health.max_hp
	var cases := {maximum: 0, maximum * 3 / 4 + 1: 0, maximum * 3 / 4: 1,
		maximum / 2 + 1: 1, maximum / 2: 2, maximum / 4 + 1: 2, maximum / 4: 3}
	for hp: int in cases:
		host.health.hp = hp
		var snapshot := host.net_state()
		guest.apply_net_state(snapshot)
		t.check(snapshot.get("block_visible_scars") is bool and guest.block_visible_scars
			and guest.health.hp == hp and guest.health.max_hp == maximum
			and OrganicaHeart.scar_tier(guest.health.hp, guest.health.max_hp) == cases[hp],
			"CB41 cœur : %d/%d, palier %d depuis les vrais PV répliqués" % [hp, maximum, cases[hp]])
	guest.apply_net_state(old)
	t.check(not guest.block_visible_scars and not guest.net_state().has("block_visible_scars") and guest.health.hp == maximum,
		"CB41 cœur : ancien instantané intact réinitialise le rendu opt-in")
	guest.apply_net_state(host.net_state())
	var disabled := old.duplicate()
	disabled["block_visible_scars"] = false
	guest.apply_net_state(disabled)
	t.check(not guest.block_visible_scars, "CB41 cœur : seul vrai booléen ON active la forme renforcée")
	host.queue_free()
	guest.queue_free()
