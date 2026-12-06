extends RefCounted


func run(t: Node) -> void:
	var expedition := OrganicaState.begin(51803)
	if expedition == null:
		t.check(false, "REG-02 · préparation du seuil Organica")
		return
	var initial := expedition.to_dict()
	var rebuilt := OrganicaState.from_dict(initial)
	t.check(rebuilt != null and rebuilt.to_dict() == initial, "REG-02 · aller-retour du seuil d’entrée")
	_test_invalid(t, initial)

	var plan: Dictionary = initial["plan"]
	var valve_id := -1
	for index: int in range(plan["links"].size()):
		if plan["links"][index]["kind"] == &"valve":
			valve_id = index
			break
	if valve_id < 0:
		t.check(false, "MAP-01 · valve d’essai présente")
		return
	var valve: Dictionary = plan["links"][valve_id]
	var source: int = valve["from"]
	var target: int = valve["to"]
	var heart_room := -1
	for index: int in range(plan["rooms"].size()):
		if index != source and index != target and plan["rooms"][index]["heart"] != &"":
			heart_room = index
			break
	if heart_room < 0:
		t.check(false, "MAP-01 · cœur hors du champ de la valve")
		return
	var seen_valve: Array[int] = [valve_id]
	expedition.observe(0, source, seen_valve)
	var partial := expedition.chart(0, target)
	t.check(partial["rooms"].size() == 1 and not partial["rooms"].has(target)
		and partial["connections"].is_empty() and partial["current"] == -1
		and not expedition.mark_room(0, target, true), "MAP-01 · aucun voisin ni marqueur dans une salle inconnue")
	expedition.observe(0, target)
	expedition.mark_room(0, source, true)
	expedition.observe(0, heart_room)
	expedition.observe(1, heart_room)
	var observed := expedition.chart(0)
	t.check(_shows_valve(observed, source, target, false) and observed["rooms"][source]["marked"]
		and expedition.chart(1)["rooms"].size() == 1 and expedition.chart(1)["connections"].is_empty(),
		"MAP-01 · lien vu, flèche et marqueur réservés à leur place")

	var dir := "user://organica_lot4_%d" % Time.get_ticks_usec()
	_test_recovery(t, expedition, dir, heart_room, source, target, seen_valve)
	SaveStore.clear(dir.path_join(OrganicaState.FILE))
	DirAccess.remove_absolute(dir)


func _test_invalid(t: Node, initial: Dictionary) -> void:
	var forged := initial.duplicate(true)
	forged["plan"]["links"][0]["to"] = forged["plan"]["links"][0]["from"]
	t.check(OrganicaState.from_dict(forged) == null, "REG-02 · refus de liens falsifiés")
	forged = initial.duplicate(true)
	forged["positions"][0]["feet"] = Vector2(412, 120)
	t.check(OrganicaState.from_dict(forged) == null, "REG-02 · refus d’un appui falsifié")
	forged = initial.duplicate(true)
	forged["version"] = OrganicaState.VERSION + 1
	t.check(OrganicaState.from_dict(forged) == null, "REG-02 · refus d’une version inconnue")
	forged = initial.duplicate(true)
	forged["memory"] = {0: {"rooms": {99: {"revision": 0, "destroyed": false, "marked": true}}, "links": {}}}
	t.check(OrganicaState.from_dict(forged) == null, "REG-02 · refus d’une salle observée hors limites")


func _test_recovery(t: Node, expedition: OrganicaState, dir: String, heart_room: int,
		source: int, target: int, seen_valve: Array[int]) -> void:
	var positions := {
		0: {"room": heart_room, "feet": OrganicaTerrain.ENTRY_FEET},
		1: {"room": target, "feet": OrganicaTerrain.ENTRY_FEET},
	}
	var announced := expedition.announce_contraction(heart_room)
	if announced.is_empty() or not expedition.save(dir):
		t.check(false, "REG-02 · écriture du seuil avant contraction")
		return
	var pending := expedition.to_dict()
	var restored := OrganicaState.load_recovery(dir)
	if restored == null:
		t.check(false, "REG-02 · reprise de l’annonce")
		return
	t.check(restored.to_dict() == pending and restored.announce_contraction(heart_room).is_empty(),
		"REG-02 · cœur détruit et contraction encore en attente")
	t.check(not restored.commit_contraction("", positions) and restored.to_dict() == pending,
		"REG-02 · échec d’écriture sans changement du seuil ni de l’état courant")
	if not restored.commit_contraction(dir, positions):
		t.check(false, "REG-02 · écriture du terrain et du reçu")
		return
	var committed := restored.to_dict()
	var resumed := OrganicaState.load_recovery(dir)
	if resumed == null:
		t.check(false, "REG-02 · lecture du seuil contracté")
		return
	var room := resumed.room_definition(heart_room)
	t.check(resumed.to_dict() == committed and committed["applied"].size() == 1
		and committed["pending"] == -1 and committed["positions"] == positions
		and room["room_terrain"]["passage"] != pending["variants"][heart_room]
		and OrganicaTerrain.can_exit(room, positions[0]["feet"])
		and resumed.announce_contraction(heart_room).is_empty()
		and not resumed.commit_contraction(dir, positions),
		"REG-02 · reprise avec terrain, appuis et reçu, sans seconde contraction")

	resumed.observe(0, source)
	var revisited := resumed.chart(0, source)
	t.check(_shows_valve(revisited, source, target, true)
		and not revisited["rooms"][heart_room]["destroyed"]
		and revisited["rooms"][heart_room]["variant"] == pending["variants"][heart_room],
		"MAP-01 · la revisite sans voir la valve conserve la flèche incertaine et la salle hors champ")
	resumed.observe(0, source, seen_valve)
	resumed.observe(0, heart_room)
	t.check(_shows_valve(resumed.chart(0), target, source, false)
		and resumed.chart(0)["rooms"][heart_room]["destroyed"]
		and not resumed.chart(1)["rooms"][heart_room]["destroyed"],
		"MAP-01 · seule une nouvelle observation confirme l’inversion et le cœur brisé")

	# Simule un principal bien enveloppé mais de version inconnue. Le secours
	# doit rendre tout le seuil précédent, pas un mélange des deux états.
	var unknown := committed.duplicate(true)
	unknown["version"] = OrganicaState.VERSION + 1
	var path := dir.path_join(OrganicaState.FILE)
	var wrote_unknown := SaveStore.write(path, "reprise", unknown, false, false)
	var backup := OrganicaState.load_recovery(dir)
	t.check(wrote_unknown and backup != null and backup.to_dict() == pending,
		"REG-02 · relecture du secours complet après refus du principal")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		t.check(false, "REG-02 · simulation d’un principal tronqué")
		return
	file.store_string("incomplet")
	file.close()
	backup = OrganicaState.load_recovery(dir)
	t.check(backup != null and backup.to_dict() == pending, "REG-02 · secours après corruption du principal")


func _shows_valve(chart: Dictionary, source: int, target: int, uncertain: bool) -> bool:
	var links: Array = chart["connections"]
	return links.size() == 1 and links[0] == {
		"from": source, "to": target, "valve": true, "uncertain": uncertain,
	}
