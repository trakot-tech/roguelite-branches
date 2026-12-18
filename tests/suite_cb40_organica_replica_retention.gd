extends RefCounted


func run(t: Node) -> void:
	var world := Node2D.new()
	t.add_child(world)
	var from := Node2D.new()
	var next := Node2D.new()
	world.add_child(from)
	world.add_child(next)
	var net := NetSync.new()
	var stay := net._create_entity(&"rampant") as OrganicaBeast
	var gone := net._create_entity(&"oeil") as OrganicaBeast
	var other := net._create_entity(&"grunt") as Enemy
	for n: Node in [stay, gone, other]:
		n.process_mode = Node.PROCESS_MODE_DISABLED
		from.add_child(n)
	net._client_entities = {7: stay, 8: other, 9: gone}
	var latest := stay.net_state()
	latest["p"] = Vector2(220, -144)
	net.client_park_block_beasts([[7, &"rampant", latest], [8, &"grunt", {}],
		[9, &"gardien", {}]], world)
	net.client_clear_entities(true)
	t.check(net._client_entities.size() == 1 and net._client_entities.get(7) == stay,
		"CB40 réplique : même bête/ID/type seulement ; type divergent et autre acteur retirés")
	t.check(stay.get_parent() == world and not stay.visible and from.get_child_count() == 0,
		"CB40 réplique : bête masquée hors du nettoyage pendant le chargement")
	net.client_apply_entities([[7, &"rampant", latest]], next)
	t.check(net._client_entities.get(7) == stay and stay.get_parent() == next and stay.visible
		and stay.global_position == Vector2(220, -144) and next.get_child_count() == 1,
		"CB40 réplique : même instance réattachée une seule fois à l’état autoritaire")
	net.client_clear_entities()
	t.check(net.client_entity_count() == 0 and next.get_child_count() == 0,
		"CB40 réplique : nettoyage par défaut et sortie du bloc sans résidu")
	net.free()
	world.queue_free()
	await t.get_tree().process_frame
