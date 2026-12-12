class_name OrganicaHostRoomBench
extends Node
## Banc local de l'autorité hôte ; une arène réseau ne doit PAS le monter.
## Les jeux en cours, NetSync et SaveStore ne connaissent pas ce banc.
## Chaque SubViewport possède son propre World2D, même avec des coordonnées
## identiques. Les racines, acteurs, seuils et collisions suivent sa durée de vie.

const WORLD_SCOPE_META: StringName = &"organica_bench_target_world"
const HERO_SCENE: PackedScene = preload("res://scenes/heroes/hero.tscn")

class MountedRoom:
	extends RefCounted
	var view: SubViewport
	var context: ArenaRoomContext
	var hero: Hero
	var beast: OrganicaBeast

var _rooms: Dictionary = {}


func install_pair(state: OrganicaState, left: int, right: int, enabled: bool = false) -> bool:
	if not enabled or not is_inside_tree() or not multiplayer.is_server() or not _rooms.is_empty() \
			or (multiplayer.multiplayer_peer != null and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer) \
			or state == null or left == right or state.room_definition(left).is_empty() or state.room_definition(right).is_empty():
		return false
	var a := _mount(state, left, NetSync.HOST_SLOT)
	var b := _mount(state, right, NetSync.GUEST_SLOT)
	if a == null or b == null:
		for room: MountedRoom in [a, b]:
			if room != null:
				room.view.queue_free()
		return false
	_rooms[left] = a
	_rooms[right] = b
	return true


func room_at(id: int) -> MountedRoom:
	return _rooms.get(id) as MountedRoom


func unmount(id: int) -> bool:
	var room := room_at(id)
	if room == null:
		return false
	_rooms.erase(id)
	# Retirer juste ce monde de la simulation, puis libérer sa propre branche.
	remove_child(room.view)
	room.view.queue_free()
	return true


func _mount(state: OrganicaState, room_id: int, slot: int) -> MountedRoom:
	var def := state.room_definition(room_id)
	var entry: Variant = def.get("entries", {}).get("arrival")
	if not entry is Vector2:
		return null
	var created := MountedRoom.new()
	var viewport := SubViewport.new()
	viewport.world_2d = World2D.new()
	viewport.size = Vector2i(512, 320)
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	viewport.set_meta(WORLD_SCOPE_META, true)
	var context := ArenaRoomContext.new()
	context.sector = StringName("organica_%d" % room_id)
	context.entry = "arrival"
	context.visit = 1  # numéro local au banc, jamais envoyé
	context.definition = def.duplicate(true)
	context.generation = state.room_pin(room_id)
	context.level = Node2D.new()
	context.actors = Node2D.new()
	viewport.add_child(context.level)
	viewport.add_child(context.actors)
	for rect: Rect2 in def["solid"]:
		add_test_solid(context.level, rect, false)
	for rect: Rect2 in def["platforms"]:
		add_test_solid(context.level, rect, true)
	for config: Dictionary in def["gates"]:
		var gate := SectorGate.new()
		gate.setup(config.duplicate(true))
		context.gates.append(gate)
		context.level.add_child(gate)

	# Acteurs réels, placés par la recette. Pas de registre, de gains ou
	# d'activation des cœurs : aucune mutation de l'expédition du joueur.
	var hero := HERO_SCENE.instantiate() as Hero
	hero.player_slot = slot
	hero.use_device_input = false
	hero.position = entry
	context.actors.add_child(hero)
	var beast := OrganicaPopulation.create(&"anticorps", OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE, room_id)
	if beast == null:
		viewport.free()
		return null
	var spots := OrganicaRoomSpawner.standing_spots(def, 1)
	beast.position = spots[0] if not spots.is_empty() else entry + Vector2(-32, 0)
	context.actors.add_child(beast)
	add_child(viewport)
	created.view = viewport
	created.context = context
	created.hero = hero
	created.beast = beast
	return created


## La recette ajoute aussi un témoin dans un seul espace, aux mêmes
## coordonnées virtuelles que la requête exécutée dans l'autre espace.
static func add_test_solid(parent: Node2D, rect: Rect2, one_way: bool) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.collision_layer = Combat.PLATFORM_MASK if one_way else Combat.WORLD_MASK
	body.collision_mask = 0
	body.position = rect.get_center()
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	var collision := CollisionShape2D.new()
	collision.shape = shape
	collision.one_way_collision = one_way
	body.add_child(collision)
	parent.add_child(body)
	return body
