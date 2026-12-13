extends RefCounted

func run(t: Node) -> void:
	var model := OrganicaState.begin(51803)
	var layout := OrganicaGridLayout.place(OrganicaLayout.generate(model.run_seed()), model.run_seed())
	var focus := model.entry_room()
	var spec := OrganicaBlockWire.descriptor(model, layout, focus)
	t.check(OrganicaBlockWire.verify(layout, spec), "CB35 4c : preuve de zone recalculable")
	t.check(not OrganicaBlockWire.compatible(null) and not OrganicaBlockWire.compatible(true)
		and not OrganicaBlockWire.compatible("1") and not OrganicaBlockWire.compatible(2)
		and OrganicaBlockWire.compatible(1), "CB35 4c : capacité versionnée stricte")
	var false_focus := spec.duplicate(true)
	false_focus["focus"] = 100
	var false_terrain := spec.duplicate(true)
	false_terrain["variants"][focus] = posmod(int(false_terrain["variants"][focus]) + 1, 4)
	var polluted := spec.duplicate(true)
	polluted["variants"][-7] = 0
	t.check(not OrganicaBlockWire.verify(layout, false_focus)
		and not OrganicaBlockWire.verify(layout, false_terrain)
		and not OrganicaBlockWire.verify(layout, polluted),
		"CB35 4c : rejet d'une zone, d'un terrain ou d'une variante non prouvés")
	var remote := OrganicaBlockMount.new()
	t.add_child(remote)
	t.check(remote.setup_replica(spec["seed"]) and remote.mount_replica(spec) and remote.model == null,
		"CB35 4c : la réplique monte les collisions sans copie d'état privé ou faune autoritaire")
	t.check(not remote.mount_replica(false_terrain) and remote.stream.focus() == focus,
		"CB35 4c : refuser une preuve ne remplace pas le terrain déjà prêt")
	remote.set_frontier(focus, focus, true)
	var locked: int = remote._barriers.size()
	remote.set_frontier(focus, focus, false)
	t.check(locked > remote._barriers.size(), "CB35 4c : sans accord, les bords de sortie du centre restent matériellement bloqués")
	remote.clear()
	remote.queue_free()
	_conflicting_branch(t, model, layout)


func _conflicting_branch(t: Node, model: OrganicaState, layout: Dictionary) -> void:
	var policy := OrganicaBlockStream.new()
	policy.setup(layout)
	var center := -1
	var target := -1
	var partner := -1
	for entry: Dictionary in layout["rooms"]:
		var id: int = entry["id"]
		for a: int in policy.zone_for(id):
			for b: int in policy.zone_for(id):
				if a != id and b != id and a != b and b not in policy.zone_for(a):
					center = id
					target = a
					partner = b
					break
	t.check(center >= 0, "CB35 4c : embranchement où le changement déchargerait J2")
	if center < 0:
		return
	var mount := OrganicaBlockMount.new()
	t.add_child(mount)
	t.check(mount.setup_replica(model.run_seed()) and mount.mount_replica(OrganicaBlockWire.descriptor(model, layout, center)),
		"CB35 4c : le centre et la branche de J2 sont réellement chargés")
	var edge := Vector4i.ZERO
	var index := OrganicaGridTerrain.compile(layout)
	for seam: Dictionary in index["seams"]:
		var a: Vector2i = seam["a"]
		var b: Vector2i = seam["b"]
		var owners: Dictionary = index["owners"]
		if center in [owners[a], owners[b]] and target in [owners[a], owners[b]]:
			edge = Vector4i(a.x, a.y, b.x, b.y)
			break
	mount.set_frontier(center, partner, false)
	var keep := mount.zone_node(partner)
	var blocked: bool = mount._barriers.get(edge) is StaticBody2D
	mount.set_frontier(center, center, false)
	t.check(blocked and not mount._barriers.has(edge) and keep == mount.zone_node(partner),
		"CB35 4c : le mur protège J2 dans une branche, s’enlève après regroupement sans retirer son terrain")
	mount.clear()
	mount.queue_free()
