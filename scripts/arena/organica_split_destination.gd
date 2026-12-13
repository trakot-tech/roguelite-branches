class_name OrganicaSplitDestination
extends CanvasLayer
## Salle séparée simulée par l’hôte. L’invité a la sienne sans affichage
## local chez l’hôte ; aucune reprise n’est prise ici.

var context: ArenaRoomContext
var retained: ArenaRoomContext
var return_gate: SectorGate
var view: SubViewport
var _camera: Camera2D
var _traveller: Hero
var _art_model: OrganicaState
var _art: OrganicaAmbience


func mount(stage: OrganicaSplitStaging, state: OrganicaState, traveller: Hero, visible_here: bool = true) -> bool:
	if not is_inside_tree() or stage == null or state == null or not is_instance_valid(traveller) or context != null:
		return false
	var room_id: int = stage.mover_anchor.get("room", -1)
	if room_id < 0:
		return false
	var room := state.room_definition(room_id)
	var position: Variant = stage.mover_anchor.get("feet")
	var entry: Variant = room.get("entries", {}).get(stage.destination.entry)
	# Pas de permutation de la topologie dans ce lot. Si la projection a
	# muté la cible, la prochaine tranche arbitrera cette transaction.
	# Une valve à sens unique ne déclenche pas l'essai : le trajet normal
	# à deux reste possible, mais un départ seul doit avoir un vrai retour.
	var reciprocal: Dictionary = {}
	for config: Dictionary in room.get("gates", []):
		if config.get("to") == stage.retained.sector and not config.get("requires_clear", false):
			reciprocal = config
			break
	if reciprocal.is_empty() or room.is_empty() or not position is Vector2 or position != entry \
			or state.room_pin(room_id) != stage.destination.generation \
			or not state.set_safe_position(stage.mover_slot, room_id, position):
		return false
	view = SubViewport.new()
	view.world_2d = World2D.new()
	view.size = Vector2i(640, 360)
	view.set_meta(&"organica_bench_target_world", true)
	if visible_here:
		layer = 1  # seule la salle du voyageur local passe devant son HUD
		var container := SubViewportContainer.new()
		container.mouse_filter = Control.MOUSE_FILTER_IGNORE
		container.stretch = true
		add_child(container)
		container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		container.add_child(view)
	else:
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(view)  # pas de texture ni de caméra dans le rendu local
	context = stage.destination
	retained = stage.retained
	context.visit = stage.retained.visit + 1
	context.level = Node2D.new()
	context.actors = Node2D.new()
	view.add_child(context.level)
	view.add_child(context.actors)
	context.terrain_skin = TerrainSkin.new()
	context.level.add_child(context.terrain_skin)
	context.terrain_skin.build(room["terrain"], true)
	for rect: Rect2 in room["solid"]:
		OrganicaHostRoomBench.add_test_solid(context.level, rect, false)
	for rect: Rect2 in room["platforms"]:
		OrganicaHostRoomBench.add_test_solid(context.level, rect, true)
	for config: Dictionary in room["gates"]:
		var gate := SectorGate.new()
		gate.setup(config.duplicate(true))
		gate.is_open = config == reciprocal  # pas de deuxième départ depuis la salle séparée
		if gate.is_open:
			return_gate = gate
			gate.data["label"] = "Retour au seuil commun"
		context.gates.append(gate)
		context.level.add_child(gate)
	_traveller = traveller
	traveller.reparent(context.actors, false)
	traveller.enter_biome_room(position)
	if visible_here:
		_camera = Camera2D.new()
		context.level.add_child(_camera)
		_camera.make_current()
		_camera.position = position + Vector2(0, -40)
		_camera.reset_smoothing()
		_art_model = state
		_art = OrganicaAmbience.mount_art(context.level, _camera)
	OrganicaRoomSpawner.spawn_room(state, room_id, context.actors)
	return true


func contains_return(traveller: Hero) -> bool:
	return is_instance_valid(traveller) and traveller == _traveller and not traveller.is_dead() and not traveller.absent \
		and is_instance_valid(return_gate) and return_gate.visible and return_gate.is_open \
		and traveller.get_world_2d() == view.world_2d and return_gate.contains(traveller)


## Appelé en différé, hors du pas physique. Le héros survit au démontage ;
## L’arène libère ensuite la salle, hors de cet appel sur son nœud.
func release_traveller(host: Hero, parent: Node2D, foot: Vector2) -> void:
	host.reparent(parent, false)
	host.enter_biome_room(foot)
	_traveller = null


func _process(_delta: float) -> void:
	if is_instance_valid(_art) and _art_model != null:
		_art.show_rank(OrganicaHostility.rank(_art_model.hostility()))
	if is_instance_valid(_traveller) and is_instance_valid(_camera):
		_camera.global_position = _traveller.global_position + _traveller.visual_offset + Vector2(0, -40)
