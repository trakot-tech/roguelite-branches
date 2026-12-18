extends RefCounted

const PUITS: StringName = &"biome_puits"
const CRETES: StringName = &"biome_cretes"
const FORET: StringName = &"biome_foret"
const GEOLIER: StringName = &"boss_geolier"
const FINAL: StringName = WorldGraph.FINAL_ID


func run(t: Node) -> void:
	_check_graph(t)
	_check_routes_invalides(t)
	_check_flow(t)
	_check_serialization(t)


func _apres_boss(id: StringName) -> Dictionary:
	return {"biome_id": id, "defeated_boss_id": WorldGraph.biome(id)["boss_id"]}


func _check_graph(t: Node) -> void:
	var errors: Array[String] = WorldGraph.validate()
	t.check(errors.is_empty(), "V4 : graphe valide %s" % str(errors))
	t.check(WorldGraph.starts() == [PUITS, CRETES, FORET], "V4 : trois départs distincts")
	for id: StringName in WorldGraph.starts():
		var exits: Array[Dictionary] = WorldGraph.exits_after(id, _apres_boss(id))
		t.check(exits.size() >= 2 and exits.size() <= 3, "V4 : deux à trois sorties depuis %s" % id)
		for edge: Dictionary in exits:
			t.check(edge["type"] == WorldGraph.NORMAL and _reaches_final(edge["to"], []),
				"V4 : la sortie %s → %s permet de rejoindre le final" % [id, edge["to"]])
	t.check(WorldGraph.is_available(PUITS), "V4 : les Puits sont jouables")
	t.check(WorldGraph.is_available(CRETES), "V4 : les Crêtes sont jouables")
	t.check(WorldGraph.is_available(FORET), "V4 : la Forêt est jouable")
	t.check(WorldGraph.is_available(FINAL) and FINAL not in WorldGraph.starts()
		and not WorldGraph.destination_available(FINAL, false),
		"V4 : la Retenue est jouable via une expédition éligible")
	t.check(WorldGraph.biome(&"puits").is_empty() and WorldGraph.biome(&"cretes").is_empty(),
		"V4 : anciennes clés distinctes")
	t.check(WorldGraph.exits_after(CRETES, {"biome_id": CRETES}).is_empty()
		and WorldGraph.exits_after(CRETES, _apres_boss(PUITS)).is_empty(),
		"V4 : sorties fermées avant le bon boss")
	# Les Puits n'ont pas de boss (17/12) : leurs sorties ne dépendent d'aucune victoire et ne mènent jamais à la Retenue.
	var puits_exits: Array[Dictionary] = WorldGraph.exits_after(PUITS, {"biome_id": PUITS})
	t.check(not WorldGraph.has_boss(PUITS) and puits_exits.size() == 2
		and puits_exits.all(func(edge: Dictionary) -> bool: return edge["to"] != FINAL),
		"V4 : les Puits sans boss ouvrent Crêtes et Forêt, jamais la Retenue")
	for to: StringName in [FINAL, PUITS, &"inconnu"]:
		t.check(not WorldGraph.can_travel(PUITS, to, _apres_boss(PUITS)),
			"V4 : trajet indisponible ou absent refusé vers %s" % to)


func _reaches_final(id: StringName, visited: Array[StringName]) -> bool:
	if id == FINAL:
		return true
	if id in visited or WorldGraph.biome(id).is_empty():
		return false
	visited.append(id)
	for edge: Dictionary in WorldGraph.exits_after(id, _apres_boss(id)):
		if edge["type"] == WorldGraph.NORMAL and _reaches_final(edge["to"], visited):
			return true
	return false


func _check_routes_invalides(t: Node) -> void:
	var routes: Dictionary = {
		PUITS: [{"to": PUITS, "type": WorldGraph.NORMAL}, {"to": &"inconnu", "type": WorldGraph.NORMAL}],
		CRETES: [{"to": FORET, "type": WorldGraph.NORMAL}],
		FORET: [{"to": CRETES, "type": WorldGraph.NORMAL}],
	}
	var errors: String = "\n".join(WorldGraph._validate_routes(routes))
	t.check("vers soi" in errors and "sorties normales" in errors
		and "Final inaccessible" in errors and "Aucune issue" in errors,
		"V4 : le validateur repère les mauvaises arêtes et le cycle sans issue")
	routes[FORET].append({"to": FINAL, "type": WorldGraph.SECRET, "secret_boss_id": &"boss_secret"})
	errors = "\n".join(WorldGraph._validate_routes(routes))
	t.check("Un secret remplace un chemin obligatoire" in errors,
		"V4 : aucune route obligatoire ne dépend d'un secret")


func _check_flow(t: Node) -> void:
	var flow: RunFlow = RunFlow.new()
	t.check(flow.state == RunFlow.State.REFUGE and not flow.explore() and not flow.die()
		and not flow.return_to_refuge(), "V4 : transitions interdites depuis le refuge")
	t.check(flow.prepare() and not flow.prepare() and flow.explore(), "V4 : refuge, préparation, exploration")
	t.check(not flow.enter_boss(GEOLIER, &"") and flow.enter_boss(GEOLIER, &"combat_1")
		and not flow.credit_reward(&"combat_1") and not flow.defeat_boss(&"autre"),
		"V4 : seule la rencontre en cours peut être gagnée")
	t.check(flow.defeat_boss(&"combat_1") and flow.state == RunFlow.State.RECOMPENSE
		and not flow.defeat_boss(&"combat_1") and not flow.finish_content(), "V4 : victoire de biome")
	t.check(flow.credit_reward(&"combat_1") and not flow.credit_reward(&"combat_1")
		and flow.choose_destination() and flow.explore(), "V4 : récompense unique puis départ")
	t.check(not flow.enter_boss(GEOLIER, &"combat_1") and flow.enter_boss(GEOLIER, &"combat_2")
		and flow.defeat_boss(&"combat_2") and flow.credit_reward(&"combat_2")
		and flow.finish_content() and flow.state == RunFlow.State.FIN_CONTENU,
		"V4 : nouvelle rencontre du même boss puis fin de contenu")
	t.check(flow.return_to_refuge() and flow.prepare() and flow.explore()
		and flow.enter_boss(FINAL, &"final") and flow.defeat_boss(&"final")
		and flow.state == RunFlow.State.VICTOIRE_FINALE and not flow.finish_content()
		and not flow.choose_destination() and flow.return_to_refuge(),
		"V4 : victoire finale distincte et retour au refuge")
	t.check(flow.prepare() and flow.explore() and flow.die() and flow.state == RunFlow.State.MORT
		and flow.return_to_refuge(), "V4 : mort en exploration")
	t.check(flow.prepare() and flow.explore() and flow.enter_boss(GEOLIER, &"combat_1")
		and flow.die() and not flow.defeat_boss(&"combat_1") and flow.return_to_refuge(),
		"V4 : mort pendant le boss et nouveau départ possible")


func _check_serialization(t: Node) -> void:
	var flow: RunFlow = RunFlow.new()
	flow.prepare()
	flow.explore()
	flow.enter_boss(GEOLIER, &"combat_1")
	flow.defeat_boss(&"combat_1")
	flow.credit_reward(&"combat_1")
	var data: Dictionary = flow.to_dict()
	var decoded: Variant = JSON.parse_string(JSON.stringify(data))
	var restored: RunFlow = RunFlow.from_dict(decoded)
	t.check(restored.to_dict() == data and not restored.credit_reward(&"combat_1")
		and restored.finish_content(), "V4 : reprise JSON après récompense sans double crédit")
	var invalid: Array = [
		null, [], {}, {"version": 2, "state": "MORT"}, {"version": 1, "state": 1},
		{"version": 1, "state": "INCONNU"}, {"version": 1, "state": "BOSS"},
		{"version": 1, "state": "MORT", "credited_encounters": [3]},
		{"version": 1, "state": "MORT", "credited_encounters": ["x", "x"]},
		{"version": 1, "state": "VICTOIRE_FINALE", "boss_id": "boss_geolier", "encounter_id": "x"},
		{"version": 1, "state": "FIN_CONTENU", "credited_encounters": []},
	]
	for payload: Variant in invalid:
		t.check(RunFlow.from_dict(payload).to_dict() == RunFlow.new().to_dict(),
			"V4 : donnée invalide écartée %s" % str(payload))
