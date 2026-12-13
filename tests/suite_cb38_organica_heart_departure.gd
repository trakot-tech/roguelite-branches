extends RefCounted
## Real streamed mount and heart; canonical occupancy is supplied by the fixture.
## Physical seams, portal arbitration and checkpoint scheduling are Arena tests.


func run(t: Node) -> void:
	var model := OrganicaState.begin(51803)
	var mount := OrganicaBlockMount.new()
	t.add_child(mount)
	t.check(mount.setup(model), "CB38 cœur : géométrie Organica réelle montée")
	var room := -1
	var near := -1
	var far := -1
	for r: int in mount.layout["rooms"].size():
		if model.standing_heart(r) == &"":
			continue
		for candidate: int in mount.layout["rooms"].size():
			if candidate != r and r in mount.stream.zone_for(candidate):
				near = candidate
			elif candidate != r:
				far = candidate
		if near >= 0 and far >= 0:
			room = r
			break
	t.check(room >= 0 and mount.show_room(room), "CB38 cœur : salle avec voisins et éviction reproductibles")
	if room < 0:
		mount.queue_free()
		return
	var heart := _spawn(mount, model, room)
	var maximum: int = heart.health.max_hp
	var before := model.to_dict()
	heart.phase = Enemy.Phase.RECOVERY
	var accepted := heart.receive_hit(DamageInfo.make(241, &"cb38_test"), t)
	var raw: int = heart.health.hp
	t.check(accepted and raw < maximum and raw > 0, "CB38 cœur : vrai impact accepté, cœur vivant")
	var copy := mount.active_heart_hp([room, room])
	t.check(copy == {room: raw} and mount.active_heart_hp([near]).is_empty()
		and not mount.commit_heart_departures([room, room], [near, room])
		and model.to_dict() == before and heart.health.hp == raw,
		"CB38 cœur : checkpoint et départ hôte seul avec invité présent, aucun soin")
	t.check(mount.show_room(near) and mount.zone_actors(room) == heart.get_parent()
		and heart.health.hp == raw, "CB38 cœur : même acteur après déplacement du focus")
	var loss := clampi(roundi(float(maximum - raw) * OrganicaBestiary.WOUND_SCALE / maximum),
		0, OrganicaBestiary.WOUND_SCALE - 1) / 2
	var expected := maxi(1, maximum - roundi(float(maximum) * loss / OrganicaBestiary.WOUND_SCALE))
	t.check(mount.commit_heart_departures([room, room], [near])
		and model.heart_hp(room, maximum) == expected and heart.health.hp == expected,
		"CB38 cœur : dernier départ, une demi-blessure gardée y compris sans éviction")
	t.check(not mount.commit_heart_departures([room], [near])
		and not mount.commit_heart_departures([near], [near])
		and heart.health.hp == expected and model.heart_hp(room, maximum) == expected,
		"CB38 cœur : départ répété, ni nouvelle blessure ni second soin")
	t.check(mount.show_room(far) and mount.zone_node(room) == null and mount.show_room(room),
		"CB38 cœur : éviction puis vrai remontage de la salle")
	heart = _spawn(mount, model, room)
	t.check(heart.health.hp == expected and mount.stream.recalled(room).is_empty(),
		"CB38 cœur : l’ancien cache ne réinjecte pas les PV blessés à l’éviction")
	t.check(not mount.restore_active_heart_hp([room], {room: raw, far: 1})
		and not mount.restore_active_heart_hp([room], {room: 0}) and heart.health.hp == expected
			and mount.restore_active_heart_hp([room], {room: raw}) and heart.health.hp == raw
			and model.heart_hp(room, maximum) == expected,
		"CB38 cœur : reprise exacte des PV bruts, validation atomique et dossier inchangé")
	# Fixture: force a resident pin mismatch to exercise the technical re-mount
	# without pretending to test Arena's physical contraction transaction.
	mount._zones[room]["pin"] = "technical-test"
	t.check(mount.show_room(room) and mount.active_heart_hp([room]) == {room: raw},
		"CB38 cœur : reconstruction technique (même visite) transfère uniquement les PV bruts")
	heart = _spawn(mount, model, room)
	t.check(heart.health.hp == raw and mount._replaced_hearts.is_empty(),
		"CB38 cœur : les PV du remontage technique sont consommés une fois")
	model.announce_contraction(room)
	t.check(model.standing_heart(room) == &"" and not mount.commit_heart_departures([room], [])
		and mount.active_heart_hp([room]).is_empty() and heart.health.hp == raw,
		"CB38 cœur : la destruction annoncée prime, aucun soin ni rappel du mort")
	var replica := OrganicaBlockMount.new()
	t.add_child(replica)
	t.check(replica.setup_replica(51803) and not replica.commit_heart_departures([room], [])
		and replica.active_heart_hp([room]).is_empty() and not replica.restore_active_heart_hp([room], {room: raw}),
		"CB38 cœur : aucune écriture du modèle par le miroir")
	replica.queue_free()
	mount.queue_free()


func _spawn(mount: OrganicaBlockMount, model: OrganicaState, room: int) -> OrganicaHeart:
	var heart := OrganicaHeart.new()
	mount.zone_actors(room).add_child(heart)
	heart.health.hp = model.heart_hp(room, heart.health.max_hp)
	mount.heart_hp_after_mount(room, heart)
	return heart
