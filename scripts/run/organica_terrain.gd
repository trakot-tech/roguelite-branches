class_name OrganicaTerrain
extends RefCounted
## Essai autonome. L'appelant fait entendre ou affiche l'annonce, puis fournit
## les dernières positions autoritaires avant de tenter le remplacement.

const HEROES: Array[HeroData] = [
	preload("res://data/heroes/sabreur.tres"),
	preload("res://data/heroes/mage.tres"),
	preload("res://data/heroes/faucheuse.tres"),
]
const ENTRY_FEET := Vector2(412, 160)
const EXIT_FEET := Vector2(444, 160)

var state: Dictionary = {}
var pending_room: int = -1
var _pending_tail: Array[int] = []
var _validated: Dictionary = {}


func build(run_seed: int) -> bool:
	var plan := OrganicaLayout.generate(run_seed)
	if not OrganicaLayout.validate(plan).is_empty():
		return false
	var variants: Array[int] = []
	for room_id: int in range(plan["rooms"].size()):
		variants.append(base_variant(run_seed, room_id))
	return restore(plan, variants, {}, -1)


static func base_variant(run_seed: int, room_id: int) -> int:
	return posmod(posmod(run_seed, 2) + room_id, 2)


## Reconstruit les collisions depuis un plan et des variantes déjà contrôlés.
func restore(plan: Dictionary, variants: Array[int], destroyed: Dictionary, waiting_room: int,
		waiting_tail: Array = []) -> bool:
	if waiting_room == -1 and not waiting_tail.is_empty():
		return false
	var rooms: Array[Dictionary] = []
	for room_id: int in range(variants.size()):
		var variant_id := variants[room_id]
		var room := _room_def(room_id, plan, _carve(variant_id), variant_id)
		if room.is_empty():
			return false
		rooms.append(room)
	state = {"plan": plan, "rooms": rooms, "destroyed": destroyed}
	pending_room = waiting_room
	_pending_tail.assign(waiting_tail)
	return true


## À la destruction, l'identité du cœur reste dans le plan et son état dans destroyed.
## Un report conserve la destruction et l'annonce, et permet une nouvelle tentative.
func announce_contraction(room_id: int) -> String:
	if state.is_empty():
		return ""
	var plan: Dictionary = state["plan"]
	var rooms: Array = plan["rooms"]
	var destroyed: Dictionary = state["destroyed"]
	if room_id < 0 or room_id >= rooms.size() or destroyed.has(room_id):
		return ""
	var heart: StringName = rooms[room_id].get("heart", &"")
	if heart == &"":
		return ""
	destroyed[room_id] = heart
	if pending_room == -1:
		pending_room = room_id
	else:
		_pending_tail.append(room_id)
	return "Organica se contracte. Une valve va s’inverser et la salle du cœur va changer."


## occupants : [{room: int, feet: Vector2}]. Chaque position est éprouvée avec
## les trois profils, quels que soient les héros ou les voies de l'équipe.
## L'éditeur de grille facultatif sert à injecter un défaut dans l'essai.
func apply_contraction(occupants: Array, edit_candidate: Callable = Callable()) -> bool:
	if pending_room < 0:
		return false
	var plan: Dictionary = (state["plan"] as Dictionary).duplicate(true)
	var affected: Array[int] = [pending_room]
	var valve := reverse_valve(plan)
	for room_id: int in [valve.get("from", pending_room), valve.get("to", pending_room)]:
		if room_id not in affected:
			affected.append(room_id)
	if not OrganicaLayout.validate(plan).is_empty():
		return false

	var old_rooms: Array = state["rooms"]
	var old_variant: int = old_rooms[pending_room]["room_terrain"]["passage"]
	var alternate := 1 - old_variant
	for variant_id: int in [2 + alternate, alternate]:
		var grid := _carve(variant_id)
		if edit_candidate.is_valid():
			edit_candidate.call(variant_id, grid)
		var old_grid: TerrainGrid = old_rooms[pending_room]["terrain"]
		if grid.cells == old_grid.cells:
			continue
		var candidate_rooms: Array = old_rooms.duplicate()
		for room_id: int in affected:
			if room_id == pending_room:
				candidate_rooms[room_id] = _room_def(room_id, plan, grid, variant_id)
			else:
				var previous: Dictionary = old_rooms[room_id]
				candidate_rooms[room_id] = _room_def(room_id, plan, previous["terrain"], previous["room_terrain"]["passage"])
			if candidate_rooms[room_id].is_empty():
				break
		if _safe_for_occupants(old_rooms, candidate_rooms, occupants):
			var next_state := state.duplicate()
			next_state["plan"] = plan
			next_state["rooms"] = candidate_rooms
			state = next_state
			pending_room = -1 if _pending_tail.is_empty() else int(_pending_tail.pop_front())
			return true
	return false


## Copie de la file : tête comprise, sans alias mutable.
func pending_rooms() -> Array[int]:
	var result: Array[int] = []
	if pending_room >= 0:
		result.append(pending_room)
	result.append_array(_pending_tail)
	return result


## Rétablir la géométrie précédente sans perdre une mort signalée entre-temps.
## L'appelant a vérifié le numéro de transaction et le reçu appliqué.
func rollback_contraction(previous: Dictionary, room: int) -> void:
	var waiting := pending_rooms()
	var destroyed: Dictionary = state["destroyed"]
	state = previous.duplicate()
	state["destroyed"] = destroyed
	pending_room = room
	_pending_tail = waiting


static func reverse_valve(plan: Dictionary) -> Dictionary:
	for link: Dictionary in plan["links"]:
		if link["kind"] == &"valve":
			var source: int = link["from"]
			link["from"] = link["to"]
			link["to"] = source
			return link
	return {}


static func can_exit(room: Dictionary, feet: Vector2) -> bool:
	var sims: Array = room.get("reach", [])
	if sims.size() != HEROES.size():
		return false
	for sim: ReachSim in sims:
		var start := sim.grounded_spot(feet)
		if start.x < 0:
			return false
		var accessible := sim.human_runs(start)
		for exit_feet: Vector2 in room["exits"]:
			var goal := sim.grounded_spot(exit_feet)
			if goal.x < 0 or not accessible.has(sim.runs[goal]):
				return false
	return true


static func _safe_for_occupants(old_rooms: Array, candidate_rooms: Array, occupants: Array) -> bool:
	for room: Dictionary in candidate_rooms:
		if room.is_empty():
			return false
	for occupant: Dictionary in occupants:
		var room_id: int = occupant.get("room", -1)
		var feet: Vector2 = occupant.get("feet", Vector2.INF)
		if room_id < 0 or room_id >= candidate_rooms.size():
			return false
		if not can_exit(old_rooms[room_id], feet) or not can_exit(candidate_rooms[room_id], feet):
			return false
	return true


func _room_def(room_id: int, plan: Dictionary, grid: TerrainGrid, variant_id: int) -> Dictionary:
	# Les salles partagent quelques profils. Réutiliser les preuves pour une grille identique.
	var key := "%s:%s" % [grid.checksum(), grid.origin]
	if not _validated.has(key):
		var validator := SectorValidator.new(grid, {"entry": ENTRY_FEET, "exit": EXIT_FEET})
		validator.solid_masses_only = true
		var report := validator.run()
		if not report["errors"].is_empty():
			return {}
		var sims: Array[ReachSim] = []
		for data: HeroData in HEROES:
			var sim := ReachSim.new(grid, data)
			sim.build()
			sims.append(sim)
		_validated[key] = sims
	var def := BiomeLayout.organica_room_def(room_id, plan, grid, variant_id)
	def["reach"] = _validated[key]
	for feet: Vector2 in def["entries"].values():
		if not can_exit(def, feet):
			return {}
	return def


## Deux voûtes, avec ou sans avancée de la paroi gauche. Le sol reste à y = 160.
static func _carve(variant_id: int) -> TerrainGrid:
	var grid := TerrainGrid.new(64, 26, TerrainGrid.SOLID)
	grid.style = &"puits"
	var left := 6 if variant_id >= 2 else 2
	for x: int in range(left, 62):
		var ceiling := 4
		if (x < 24 and variant_id % 2 == 0) or (x >= 40 and variant_id % 2 == 1):
			ceiling = 8
		for y: int in range(ceiling, 20):
			grid.set_cell(x, y, TerrainGrid.AIR)
	return grid
