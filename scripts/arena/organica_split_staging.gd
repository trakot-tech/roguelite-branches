class_name OrganicaSplitStaging
extends RefCounted
## Préparation locale de l'hôte. Aucun nœud n'est déplacé, aucune visite n'est
## annoncée, et rien n'est écrit. Le modèle projeté ne doit pas remplacer le
## modèle vivant : le combat peut évoluer pendant la préparation.

var retained: ArenaRoomContext
var destination: ArenaRoomContext
var mover_slot: int
var stationary_slot: int
var stationary_anchor: Dictionary
var mover_anchor: Dictionary
var contraction_deferred: bool
var _source_visit: int
var _source_sector: StringName
var _source_generation: Dictionary
var _seed: int


static func build(source: ArenaRoomContext, state: OrganicaState, source_room: int,
		destination_room: int, entry: String, moving_slot: int) -> OrganicaSplitStaging:
	if source == null or state == null or not is_instance_valid(source.level) 			or not source.level.is_inside_tree() or not is_instance_valid(source.actors):
		return null
	if moving_slot not in [OrganicaState.MAP_HOST_SLOT, OrganicaState.MAP_GUEST_SLOT] 			or source_room < 0 or destination_room < 0 or source_room == destination_room 			or source.sector != StringName("organica_%d" % source_room) 			or source_room == state.final_room() or destination_room == state.final_room():
		return null
	var staying: int = OrganicaState.MAP_GUEST_SLOT if moving_slot == OrganicaState.MAP_HOST_SLOT else OrganicaState.MAP_HOST_SLOT
	var anchor := state.safe_position(staying)
	if anchor.get("room", -1) != source_room:
		return null  # pas de salle conservée sans appui livré pour cette place
	var fork := OrganicaState.from_dict(state.to_dict())
	if fork == null:
		return null
	var def := fork.room_definition(destination_room)
	var foot: Variant = def.get("entries", {}).get(entry)
	if not foot is Vector2 or not BiomeLayout.coop_travel_foot_valid(def, foot):
		return null

	# Le siège immobile reste dans le modèle projeté : stage_duo_contraction
	# différera toute mutation qui changerait son terrain ou une de ses portes.
	var pin := {"room": destination_room, "feet": foot}
	fork.stage_duo_contraction({moving_slot: pin})
	def = fork.room_definition(destination_room)
	foot = def.get("entries", {}).get(entry)
	if not foot is Vector2 or not BiomeLayout.coop_travel_foot_valid(def, foot) 			or not fork.set_safe_position(moving_slot, destination_room, foot):
		return null
	var live_def := state.room_definition(source_room)
	var kept_def := fork.room_definition(source_room)
	if MapPool.fingerprint(BiomeLayout.coop_geometry(live_def)) != MapPool.fingerprint(BiomeLayout.coop_geometry(kept_def)) 			or BiomeLayout.coop_thresholds(live_def) != BiomeLayout.coop_thresholds(kept_def) 			or fork.safe_position(staying) != anchor:
		return null

	var request := OrganicaSplitStaging.new()
	request.retained = source
	request._source_visit = source.visit
	request._source_sector = source.sector
	request._source_generation = source.generation.duplicate(true)
	request._seed = state.run_seed()
	request.mover_slot = moving_slot
	request.stationary_slot = staying
	request.stationary_anchor = anchor
	request.mover_anchor = fork.safe_position(moving_slot)
	request.contraction_deferred = fork.pending_contraction() >= 0
	request.destination = ArenaRoomContext.new()
	request.destination.sector = StringName("organica_%d" % destination_room)
	request.destination.entry = entry
	request.destination.definition = def.duplicate(true)
	# Identité locale de terrain seulement, jamais une méta réseau de visite.
	request.destination.generation = fork.room_pin(destination_room).duplicate(true)
	return request


## Garde d'usage du candidat. Un futur installateur devra aussi refaire la
## préparation si l'état du combat ou des seuils a changé avant son commit.
func retains_current_source(source: ArenaRoomContext, state: OrganicaState) -> bool:
	return state != null and source == retained and source.visit == _source_visit 		and source.sector == _source_sector and source.generation == _source_generation 		and state.run_seed() == _seed and state.safe_position(stationary_slot) == stationary_anchor 		and is_instance_valid(source.level) and source.level.is_inside_tree() 		and is_instance_valid(source.actors)
