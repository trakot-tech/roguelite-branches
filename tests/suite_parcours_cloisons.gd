extends RefCounted
## Parcours réel des Puits (17/12) : Refuge -> carte unique « Cloisons » (chute) -> corde -> Forêt.
## Graphe sans Geôlier ni passage Puits -> Retenue, seuils physiques, reprise au sol, anciennes sauvegardes.
## Les autres suites déroulent l'ancien plan des Puits (TestArena.historical_puits_default) : ici le parcours réel est forcé.

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const PUITS: StringName = BiomeLayout.PUITS
const CRETES: StringName = BiomeLayout.CRETES
const FORET: StringName = BiomeLayout.FORET
const FINAL: StringName = WorldGraph.FINAL_ID

var t: Node
var root: String


func run(runner: Node) -> void:
	t = runner
	root = "user://test_parcours_cloisons_%d" % Time.get_ticks_usec()
	var last_error := SaveStore.last_error
	var last_warning := SaveStore.last_warning
	_check_graph()
	_check_route_selection()
	await _check_walk()
	await _check_fall_function()
	await _check_bourg_well_fall()
	await _check_recovery()
	await _check_old_save()
	for folder: String in DirAccess.get_directories_at(root):
		var dir := root.path_join(folder)
		for file: String in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(file))
		DirAccess.remove_absolute(dir)
	DirAccess.remove_absolute(root)
	SaveStore.last_error = last_error
	SaveStore.last_warning = last_warning


func _arena(route: int, dir: String = "") -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = true
	arena.auto_respawn = false
	arena.quit_after_abandon = false
	arena.cloisons_route = route
	var config: Dictionary = {"net_test": true}
	if dir != "":
		config["save_dir"] = dir
		config["recovery"] = "resume"
	arena.net_config = config
	var hero_node: Hero = arena.get_node("Hero")
	hero_node.use_device_input = false
	t.add_child(arena)
	return arena


func _state(current: StringName, completed: Array) -> Dictionary:
	return {"biome_id": current, "completed_biomes": completed,
		"defeated_boss_id": WorldGraph.biome(current)["boss_id"], WorldGraph.FINAL_ACCESS: true}


# --- Graphe : aucun Geôlier exigé, aucun passage Puits -> Retenue -------------------

func _check_graph() -> void:
	t.check(WorldGraph.validate().is_empty(), "Parcours : le graphe validé n'a ni impasse ni sortie invalide %s" % str(WorldGraph.validate()))
	t.check(WorldGraph.route_start(PUITS) == PuitsCloisons.ID and WorldGraph.route_start(PUITS, false) == BiomeLayout.ENTRY
		and WorldGraph.route_start(FORET) == BiomeLayout.FORET_ENTRY and WorldGraph.route_start(CRETES) == BiomeLayout.CRETES_ENTRY,
		"Parcours : les Puits démarrent dans « Cloisons » (plan historique conservé pour les anciennes reprises)")
	t.check(not WorldGraph.has_boss(PUITS) and WorldGraph.has_boss(CRETES) and WorldGraph.has_boss(FORET),
		"Parcours : les Puits n'ont pas de boss, les Crêtes et la Forêt oui")
	var direct: bool = false
	for completed: Array in [[], [String(CRETES)], [String(FORET)], [String(CRETES), String(FORET)]]:
		var state := _state(PUITS, completed)
		for edge: Dictionary in WorldGraph.exits_after(PUITS, state):
			direct = direct or edge["to"] == FINAL
		direct = direct or WorldGraph.can_travel(PUITS, FINAL, state)
	t.check(not direct, "Parcours : aucun passage direct Puits -> Retenue, quel que soit l'historique")
	# Sans le Geôlier : la Retenue s'ouvre depuis Crêtes ou Forêt avec ces deux seuls biomes à boss.
	t.check(WorldGraph.can_travel(FORET, FINAL, _state(FORET, [String(CRETES)]))
		and WorldGraph.can_travel(CRETES, FINAL, _state(CRETES, [String(FORET)]))
		and WorldGraph.can_travel(FORET, FINAL, _state(FORET, [String(PUITS), String(CRETES)])),
		"Parcours : accès à la Retenue sans victoire sur le Geôlier (Puits traversés ou non)")
	t.check(not WorldGraph.can_travel(FORET, FINAL, _state(FORET, []))
		and not WorldGraph.can_travel(FORET, FINAL, _state(FORET, [String(PUITS)])),
		"Parcours : la Retenue reste fermée tant que les Crêtes n'ont pas été vaincues")
	var final_state := {"biome": String(FINAL), "boss_id": String(FINAL), WorldGraph.FINAL_ACCESS: true}
	var verdicts: Array = []
	for completed: Array in [[String(CRETES), String(FORET)], [String(PUITS), String(CRETES), String(FORET)],
			[String(FORET), String(CRETES)], [String(CRETES)], [String(PUITS), String(CRETES)], []]:
		var candidate := final_state.duplicate(true)
		candidate["completed_biomes"] = completed
		verdicts.append(TestArena._final_run_valid(candidate))
	t.check(verdicts == [true, true, true, false, false, false],
		"Parcours : _final_run_valid n'exige plus les Puits ni le Geôlier (%s)" % str(verdicts))
	t.check(WorldGraph.missing_after_boss(CRETES, _state(CRETES, [String(PUITS)])) == FORET
		and WorldGraph.missing_after_boss(CRETES, _state(CRETES, [String(FORET)])) == &"",
		"Parcours : le boss manquant ne désigne jamais les Puits")


func _check_route_selection() -> void:
	var saved: bool = TestArena.historical_puits_default
	TestArena.historical_puits_default = false
	var arena: TestArena = ARENA.instantiate()
	arena.net_config = {}
	var production: bool = arena.cloisons_route_on()
	arena.net_config = {"net_test": "x"}
	var net_test: bool = arena.cloisons_route_on()
	arena.net_config = {"fumee": true}
	var fumee: bool = arena.cloisons_route_on()
	arena.net_config = {"fumee_puits": {}}
	var fumee_puits: bool = arena.cloisons_route_on()
	arena.cloisons_route = TestArena.ROUTE_CLOISONS
	var forced_on: bool = arena.cloisons_route_on()
	arena.cloisons_route = TestArena.ROUTE_HISTORIQUE
	arena.net_config = {}
	var forced_off: bool = arena.cloisons_route_on()
	arena.cloisons_route = TestArena.ROUTE_AUTO
	TestArena.historical_puits_default = true
	var runner_default: bool = arena.cloisons_route_on()
	TestArena.historical_puits_default = saved
	arena.free()
	t.check(production and not net_test and not fumee and not fumee_puits and forced_on and not forced_off and not runner_default,
		"Parcours : le parcours réel est le défaut ; essais réseau, fumée d'export et suites historiques gardent l'ancien plan")


# --- Refuge -> Cloisons -> Forêt ----------------------------------------------------

func _check_walk() -> void:
	var arena := _arena(TestArena.ROUTE_CLOISONS)
	var gate := arena.gate_by_id(&"exit_a")
	t.check(gate != null and gate.data["to"] == PuitsCloisons.ID and gate.data["entry"] == "chute"
		and gate.data.get("biome", &"") == PUITS and gate.is_open,
		"Parcours : la porte (provisoire) des Puits du Refuge mène à « Cloisons », entrée « chute »")
	arena._take_gate(gate)
	var hero: Hero = arena.local_hero()
	t.check(arena.encounter == PuitsCloisons.ID and arena._room_entry == "chute" and arena.biome_run
		and arena.expedition_live(), "Parcours : le Refuge mène à la carte Cloisons, expédition en cours")
	t.check(arena.run.get("biome", "") == String(PUITS) and arena.run.get(PuitsCloisons.RUN_FIELD, -1) == PuitsCloisons.CLOISONS_VERSION
		and arena.run.get("boss_id", "") == String(WorldGraph.biome(PUITS)["boss_id"])
		and WorldGraph.final_enabled(arena.run) and not arena.run.has("puits_layout_version"),
		"Parcours : l'expédition est « Puits » (plan Cloisons v%d), sans plan historique" % PuitsCloisons.CLOISONS_VERSION)
	t.check(hero.global_position.distance_to(PuitsCloisons.ENTRY_CHUTE) < 40.0,
		"Parcours : arrivée en haut du conduit (%s)" % hero.global_position)
	# Continuité (18/12) : l'arrivée garde l'élan de la chute, le héros tombe encore dans le conduit.
	t.check(hero.velocity.y >= TestArena.FALL_ARRIVAL_SPEED and absf(hero.global_position.x - PuitsCloisons.ENTRY_CHUTE.x) <= TestArena.FALL_ARRIVAL_SPREAD,
		"Parcours : arrivée en pleine chute, sans arrêt (vitesse %.0f)" % hero.velocity.y)
	t.check(arena.gates.is_empty() and not arena.can_view_world_map() and not arena.can_view_biome_map()
		and not WorldGraph.destinations().any(arena.can_travel_world_map),
		"Parcours : aucune porte, aucune carte du monde ni voyage depuis Cloisons (aucun seuil vers la Retenue)")
	var landed: bool = false
	for i: int in 420:
		await t._frames(1)
		if hero.is_on_floor():
			landed = true
			break
	t.check(landed and absf(hero.global_position.y - 529.0) < 3.0,
		"Parcours : la chute s'achève dans l'eau peu profonde de la cuvette (%s)" % hero.global_position)
	# La margelle ne suffit pas : il faut atteindre le seuil au bout.
	arena.load_sector(PuitsCloisons.ID, "retour")
	hero.velocity = Vector2.ZERO
	await t._frames(5)
	t.check(arena.encounter == PuitsCloisons.ID and not PuitsCloisons.in_foret_threshold(hero.global_position),
		"Parcours : l'arrivée « retour » est sur la margelle, avant le seuil")
	hero.global_position = Vector2(PuitsCloisons.THRESHOLD_FORET.position.x + 10.0, PuitsCloisons.ENTRY_RETOUR.y)
	hero.velocity = Vector2.ZERO
	await t._frames(3)
	var completed: Variant = arena.run.get("completed_biomes", [])
	t.check(arena.encounter == BiomeLayout.FORET_ENTRY and arena.run.get("biome", "") == String(FORET)
		and arena.run.get("boss_id", "") == String(WorldGraph.biome(FORET)["boss_id"]),
		"Parcours : le seuil de la corde mène à la salle d'arrivée de la Forêt (%s)" % arena.encounter)
	t.check(completed is Array and completed == [String(PUITS)] and not arena.run.has(PuitsCloisons.RUN_FIELD)
		and WorldGraph.valid_final_progress(completed, FORET, arena.run),
		"Parcours : les Puits sont traversés (sans Geôlier), l'historique de biomes reste valide %s" % str(completed))
	t.check(arena.can_view_world_map() and not arena.gates.is_empty(), "Parcours : la Forêt reprend ses portes et sa carte")
	await t._cleanup(arena)


## La future porte-trou du Refuge appellera _enter_puits_by_fall() : elle doit marcher seule, et seulement depuis le Refuge.
func _check_fall_function() -> void:
	var arena := _arena(TestArena.ROUTE_CLOISONS)
	var travelled: bool = arena._enter_puits_by_fall()
	t.check(travelled and arena.encounter == PuitsCloisons.ID and arena.run.get("biome", "") == String(PUITS),
		"Parcours : _enter_puits_by_fall() depuis le Refuge pose l'équipe dans Cloisons")
	t.check(not arena._enter_puits_by_fall() and arena.encounter == PuitsCloisons.ID,
		"Parcours : _enter_puits_by_fall() refusée hors du Refuge")
	await t._cleanup(arena)
	var historical := _arena(TestArena.ROUTE_HISTORIQUE)
	var old_gate := historical.gate_by_id(&"exit_a")
	t.check(not historical._enter_puits_by_fall() and old_gate.data["to"] == BiomeLayout.ENTRY,
		"Parcours : le mode historique garde l'Entrée des Puits et refuse la chute")
	historical._take_gate(old_gate)
	t.check(historical.encounter == BiomeLayout.ENTRY and historical.run.get("puits_layout_version", -1) == BiomeLayout.MERCHANT_VERSION
		and not historical.run.has(PuitsCloisons.RUN_FIELD), "Parcours : le mode historique mène toujours à l'Entrée du plan des Puits")
	await t._cleanup(historical)


# --- Sauvegarde et reprise ----------------------------------------------------------

func _check_recovery() -> void:
	var dir := root.path_join("cloisons")
	var source := _arena(TestArena.ROUTE_CLOISONS, dir)
	source._take_gate(source.gate_by_id(&"exit_a"))
	var snap := SaveStore.read(SaveStore.recovery_path(dir), "reprise")
	var pin: Dictionary = snap.get("biome_layout", {})
	var seed_value: int = source.world.world_seed
	t.check(not snap.is_empty() and StringName(String(snap.get("sector", ""))) == PuitsCloisons.ID and snap.get("entry", "") == "eau"
		and pin.get("version", -1) == PuitsCloisons.CLOISONS_VERSION and pin.get("arrival", Vector2.ZERO) == PuitsCloisons.ENTRY_EAU
		and PuitsCloisons.resting_on_floor(PuitsCloisons.ENTRY_EAU) and not PuitsCloisons.resting_on_floor(PuitsCloisons.ENTRY_CHUTE),
		"Reprise : le point de reprise de Cloisons est écrit au sol (« eau »), pas en l'air (« chute »)")
	t.check(snap.has("biome_layout") and source.recovery_problem(snap) == "",
		"Reprise : le point de reprise de Cloisons est jugé utilisable (%s)" % source.recovery_problem(snap))
	for key: String in ["version", "seed", "fingerprint", "entry", "arrival", "room"]:
		var altered := snap.duplicate(true)
		altered["biome_layout"][key] = "intrus"
		t.check(source.recovery_problem(altered) != "", "Reprise : épingle altérée refusée (%s)" % key)
	var in_the_air := snap.duplicate(true)
	in_the_air["entry"] = "chute"
	t.check(source.recovery_problem(in_the_air) != "", "Reprise : une arrivée en l'air (« chute ») est refusée")
	var unversioned := snap.duplicate(true)
	(unversioned["run"] as Dictionary).erase(PuitsCloisons.RUN_FIELD)
	t.check(source.recovery_problem(unversioned) != "", "Reprise : sans version du plan Cloisons dans l'expédition, refusée")
	var wrong_biome := snap.duplicate(true)
	wrong_biome["run"]["biome"] = String(FORET)
	t.check(source.recovery_problem(wrong_biome) != "", "Reprise : Cloisons dans une expédition d'un autre biome est refusée")
	var coop_pin := PuitsCloisons.checkpoint(seed_value, true)
	t.check(coop_pin.get("p", "") == "coop_v4" and TestArena._is_coop_recovery({"biome_layout": coop_pin})
		and source._cloisons_recovery_problem(coop_pin, "eau", snap["run"], seed_value, true) == ""
		and source._cloisons_recovery_problem(coop_pin, "eau", snap["run"], seed_value, false) != "",
		"Reprise : l'épingle coop de Cloisons reste une reprise d'hôte (identité coop_v4)")
	t.check(PuitsCloisons.identity("chute").get("fingerprint", "") == pin.get("fingerprint", "x")
		and String(pin.get("fingerprint", "")).length() == 64, "Reprise : l'empreinte du plan est stable (invité et hôte)")
	await t._cleanup(source)
	var back := _arena(TestArena.ROUTE_CLOISONS, dir)
	var hero: Hero = back.local_hero()
	t.check(back.encounter == PuitsCloisons.ID and back._room_entry == "eau" and back.biome_run and back.expedition_live()
		and back.run.get("biome", "") == String(PUITS) and back.run.get(PuitsCloisons.RUN_FIELD, -1) == PuitsCloisons.CLOISONS_VERSION,
		"Reprise : l'expédition reprend dans Cloisons, biome Puits (%s, %s)" % [back.encounter, back._room_entry])
	t.check(hero.global_position.distance_to(PuitsCloisons.ENTRY_EAU) < 1.0 and hero.global_position.y > 500.0,
		"Reprise : l'équipe reprend dans l'eau, au sol, jamais en l'air (%s)" % hero.global_position)
	await t._frames(3)
	t.check(hero.global_position.y > 520.0 and back.encounter == PuitsCloisons.ID,
		"Reprise : elle ne tombe pas de plus haut après la reprise (%s)" % hero.global_position)
	await t._cleanup(back)


func _check_old_save() -> void:
	var dir := root.path_join("ancienne")
	var old := _arena(TestArena.ROUTE_HISTORIQUE, dir)
	old._take_gate(old.gate_by_id(&"exit_a"))
	var snap := SaveStore.read(SaveStore.recovery_path(dir), "reprise")
	t.check(not snap.is_empty() and StringName(String(snap.get("sector", ""))) == BiomeLayout.ENTRY
		and snap["biome_layout"].get("version", -1) == BiomeLayout.MERCHANT_VERSION and old.recovery_problem(snap) == "",
		"Ancienne sauvegarde : une expédition dans l'ancien biome (plan v%d) reste lisible (%s)" % [BiomeLayout.MERCHANT_VERSION, old.recovery_problem(snap)])
	await t._cleanup(old)
	# Le jeu réel (parcours Cloisons par défaut) reprend l'ancien plan tel quel : aucune perte, aucune migration.
	var back := _arena(TestArena.ROUTE_CLOISONS, dir)
	t.check(back.encounter == BiomeLayout.ENTRY and back.run.get("biome", "") == String(PUITS)
		and not back.run.has(PuitsCloisons.RUN_FIELD) and back.run.get("puits_layout_version", -1) == BiomeLayout.MERCHANT_VERSION
		and back.expedition_live(), "Ancienne sauvegarde : reprise dans l'ancien biome, sans passer par Cloisons (%s)" % back.encounter)
	await t._cleanup(back)


## De bout en bout sur la vraie carte du Refuge : sauter dans le puits charge Cloisons (entrée « chute »).
func _check_bourg_well_fall() -> void:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = true
	arena.refuge_bourg = true
	arena.auto_respawn = false
	arena.quit_after_abandon = false
	arena.cloisons_route = TestArena.ROUTE_CLOISONS
	arena.net_config = {"net_test": true}
	var hero_node: Hero = arena.get_node("Hero")
	hero_node.use_device_input = false
	t.add_child(arena)
	await t._frames(20)
	var h := arena.hero_for_slot(NetSync.HOST_SLOT)
	h.global_position = Vector2(RefugeBourg.WELL_X, 150.0)
	h.velocity = Vector2.ZERO
	for i: int in 180:
		await t._frames(1)
		if arena.encounter == PuitsCloisons.ID:
			break
	t.check(arena.encounter == PuitsCloisons.ID and arena.run.get("biome", "") == String(PUITS),
		"Parcours : sauter dans le puits du Refuge (carte bourg) mène aux Puits Cloisons", {"salle": arena.encounter})
	await t._cleanup(arena)
