extends RefCounted

const Art := preload("res://scripts/visual/organica_membrane_pilot.gd")
const ROOM := OrganicaBlockMount.FLESH_PILOT_ROOM


func run(t: Node) -> void:
	await _living_flesh_everywhere(t)
	# Pilote CB47 mesuré seul, sur l'habillage d'origine (le terrain « chair vivante » généralisé le 18/12 est coupé ici).
	var flesh_all := OrganicaBlockMount.living_flesh_all
	OrganicaBlockMount.living_flesh_all = false
	var model := OrganicaState.begin(51803)
	var mount := OrganicaBlockMount.new()
	t.add_child(mount)
	var mounted := mount.setup(model) and mount.show_room(ROOM)
	t.check(mounted, "CB47 : vraie zone Organica chargée")
	if not mounted:
		mount.queue_free()
		OrganicaBlockMount.living_flesh_all = flesh_all
		return
	var initial := _layout(mount)
	var skin := mount.primary_skin(ROOM)
	var actors := mount.zone_actors(ROOM)
	var before := model.to_dict()
	t.check(skin.solid_layer.visible and skin.get_node_or_null("MembranePilot") == null,
		"CB47 : aucun pilote par défaut, vrais TileMap actifs")
	mount.set_flesh_pilot_enabled(true)
	var visual := skin.get_node_or_null("MembranePilot")
	var affected: Array[int] = []
	for id: int in mount.zone_ids():
		var other := mount.primary_skin(id)
		if other.get_node_or_null("MembranePilot") != null or not other.solid_layer.visible:
			affected.append(id)
	t.check(visual != null and not skin.solid_layer.visible and affected == [ROOM]
		and mount.primary_skin(ROOM) == skin and mount.zone_actors(ROOM) == actors,
		"CB47 : pilote dans la seule salle témoin, mêmes nœuds de terrain et de faune")
	t.check(_layout(mount) == initial and model.to_dict() == before and not initial.is_empty(),
		"CB47 : grille, rectangles réels, formes physiques et modèle inchangés")
	mount.set_flesh_pilot_enabled(false)
	t.check(skin.solid_layer.visible and skin.get_node_or_null("MembranePilot") == null
		and _layout(mount) == initial and model.to_dict() == before,
		"CB47 : l’arrêt restitue exactement l’apparence de base et ses objets")
	mount.queue_free()
	OrganicaBlockMount.living_flesh_all = flesh_all

	var fixture := TerrainGrid.new(12, 9, TerrainGrid.AIR)
	for x: int in range(1, 11):
		fixture.set_cell(x, 6, TerrainGrid.SOLID)
		fixture.set_cell(x, 7, TerrainGrid.SOLID)
	for x: int in range(4, 8):
		fixture.set_cell(x, 2, TerrainGrid.ONE_WAY)
	var edges := Art.contours(fixture)
	var floor_matches := edges.filter(func(edge: Dictionary) -> bool:
		return edge.inward == Vector2.DOWN and edge.start == Vector2(8, 48) and edge.end == Vector2(88, 48))
	t.check(floor_matches.size() == 1, "CB47 : vrai bord de 80 px continu, pas dix cases peintes séparément")
	var tendon := Art.new()
	t.add_child(tendon)
	tendon.setup(fixture, Vector2.ZERO)
	var actual := fixture.one_way_rects()
	var decor: Node = tendon
	t.check(tendon._tendons.size() == 1 and tendon._tendons == actual
		and tendon._tendons[0] == Rect2(32, 16, 32, 8) and not decor is CollisionObject2D,
		"CB47 : tendon aligné sur l’emprise réelle, dessin non collisionnant")
	var fx := GameSettings.effects_mode
	GameSettings.effects_mode = 0
	tendon.set_living_time(0.0)
	var initial_phase := tendon.living_fingerprint()
	tendon.set_living_time(0.5)
	t.check(initial_phase != tendon.living_fingerprint() and tendon.get_child_count() == 3
		and tendon._far.z_index < tendon._middle.z_index and tendon._middle.z_index < tendon.z_index,
		"CB48 : mouvement quantifié et deux plans arrière sous les appuis")
	GameSettings.effects_mode = 2
	tendon.set_living_time(1.0)
	initial_phase = tendon.living_fingerprint()
	tendon.set_living_time(3.0)
	t.check(tendon.living_fingerprint() == initial_phase and tendon._step == 0,
		"CB48 : réglage effets désactivés, animation visuelle neutralisée")
	GameSettings.effects_mode = fx
	tendon.queue_free()


func _layout(m: OrganicaBlockMount) -> Array:
	var result: Array = []
	for skin: TerrainSkin in m._zones[ROOM]["terrain"]:
		result.append([skin.grid.checksum(), skin.grid.merged_rects(TerrainGrid.SOLID), skin.grid.one_way_rects()])
		for child: Node in skin.get_children():
			if child is StaticBody2D:
				for shape: Node in child.get_children():
					if shape is CollisionShape2D and shape.shape is RectangleShape2D:
						result.append([shape.global_transform, shape.shape.size, child.collision_layer,
							child.collision_mask, shape.one_way_collision, shape.one_way_collision_margin, shape.disabled])
	return result


## Décision du joueur (18/12) : le terrain « chair vivante » de GPT de Bobby habille toutes les salles, pas une seule.
func _living_flesh_everywhere(t: Node) -> void:
	var model := OrganicaState.begin(51803)
	var mount := OrganicaBlockMount.new()
	t.add_child(mount)
	var shown := 0
	var dressed := true
	var collisions_kept := true
	if mount.setup(model):
		for id: int in range(mount.layout.get("rooms", []).size()):
			if not mount.show_room(id):
				continue
			shown += 1
			for skin: TerrainSkin in mount._zones[id]["terrain"]:
				dressed = dressed and skin.get_node_or_null("SpriteViscera") != null and not skin.solid_layer.visible
				var solid: bool = not skin.grid.merged_rects(TerrainGrid.SOLID).is_empty()
				var bodies: bool = skin.get_children().any(func(n: Node) -> bool: return n is CollisionObject2D)
				collisions_kept = collisions_kept and (bodies or not solid)
	t.check(OrganicaBlockMount.living_flesh_all and shown > 1 and dressed,
		"Organica : chair vivante sur toutes les salles affichées (%d salles)" % shown)
	t.check(collisions_kept, "Organica : chair vivante visuelle, collisions du terrain conservées")
	mount.queue_free()
	await t.get_tree().process_frame
