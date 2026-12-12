class_name OrganicaSplitDestination
extends CanvasLayer
## Un seul seuil, une seule nouvelle salle, dans le processus hôte.
## Le contexte d'origine reste celui de l'invité. Ni sortie ni reprise de cette
## salle ne sont raccordées à la première preuve de passage.

var context: ArenaRoomContext
var view: SubViewport
var _camera: Camera2D
var _traveller: Hero


func mount(stage: OrganicaSplitStaging, state: OrganicaState, host: Hero) -> bool:
	if not is_inside_tree() or stage == null or state == null or not is_instance_valid(host) or context != null:
		return false
	var room_id: int = stage.mover_anchor.get("room", -1)
	if room_id < 0:
		return false
	var room := state.room_definition(room_id)
	var position: Variant = stage.mover_anchor.get("feet")
	var entry: Variant = room.get("entries", {}).get(stage.destination.entry)
	# Pas de permutation de la topologie dans ce lot. Si la projection a
	# muté la cible, la prochaine tranche arbitrera cette transaction.
	if room.is_empty() or not position is Vector2 or position != entry \
			or state.room_pin(room_id) != stage.destination.generation \
			or not state.set_safe_position(stage.mover_slot, room_id, position):
		return false
	layer = 1  # au-dessus du monde parent, le HUD hôte passe à deux
	var container := SubViewportContainer.new()
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.stretch = true
	add_child(container)
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	view = SubViewport.new()
	view.world_2d = World2D.new()
	view.size = Vector2i(640, 360)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.set_meta(&"organica_bench_target_world", true)
	container.add_child(view)
	context = stage.destination
	context.visit = stage.retained.visit + 1
	context.level = Node2D.new()
	context.actors = Node2D.new()
	view.add_child(context.level)
	view.add_child(context.actors)
	context.terrain_skin = TerrainSkin.new()
	context.level.add_child(context.terrain_skin)
	context.terrain_skin.build(room["terrain"])
	for rect: Rect2 in room["solid"]:
		OrganicaHostRoomBench.add_test_solid(context.level, rect, false)
	for rect: Rect2 in room["platforms"]:
		OrganicaHostRoomBench.add_test_solid(context.level, rect, true)
	for config: Dictionary in room["gates"]:
		var gate := SectorGate.new()
		gate.setup(config.duplicate(true))
		gate.is_open = false  # aucun second passage dans ce lot
		context.gates.append(gate)
		context.level.add_child(gate)
	_camera = Camera2D.new()
	context.level.add_child(_camera)
	_camera.make_current()
	_traveller = host
	host.reparent(context.actors, false)
	host.enter_biome_room(position)
	_camera.position = position + Vector2(0, -40)
	_camera.reset_smoothing()
	OrganicaRoomSpawner.spawn_room(state, room_id, context.actors)
	return true


func _process(_delta: float) -> void:
	if is_instance_valid(_traveller) and is_instance_valid(_camera):
		_camera.global_position = _traveller.global_position + _traveller.visual_offset + Vector2(0, -40)
