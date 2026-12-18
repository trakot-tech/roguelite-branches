extends RefCounted
## Mise en place privée, puis vrais nœuds/phases : pas d’illustration ni de dégâts simulés.
const HEART_ROOM := 11


func run(stage: Node) -> bool:
	var a: TestArena = stage.arena
	if not stage.closeup_room(HEART_ROOM):
		return _fail("salle du cœur absente")
	var m: OrganicaBlockMount = a.organica_block_mount
	var h := a.local_hero()
	var actor: OrganicaHeart
	for child: Node in m.zone_actors(HEART_ROOM).get_children():
		if child is OrganicaHeart and child.is_alive():
			actor = child
			break
	if not is_instance_valid(actor) or h == null:
		return _fail("cœur vivant ou héros absent")
	h.use_device_input = false
	h.health.grant_invulnerability(10.0)
	var feet := Vector2.INF
	for dx: float in [-72.0, 72.0, -104.0, 104.0]:
		var place := m.recovery_foot(HEART_ROOM, actor.global_position + Vector2(dx, 0))
		if place.is_finite() and absf(place.y - actor.global_position.y) < 16.0 and absf(place.x - actor.global_position.x) >= 48.0:
			feet = place
			break
	if not feet.is_finite():
		return _fail("aucun appui du vrai niveau près du cœur")
	h.enter_biome_room(feet)
	await stage.frames(14)
	if not h.is_on_floor():
		return _fail("héros sans appui après mise en place")
	actor.set_physics_process(false)
	var effects_y := actor.global_position
	var side := signf(h.global_position.x - effects_y.x)
	var acid_position := Vector2((h.global_position.x + effects_y.x) * 0.5 - 10.0, h.global_position.y - OrganicaHeart.ACID_HEIGHT)
	if not actor.configure(&"corrosif", OrganicaHostility.DORMANCE):
		return _fail("configuration corrosive")
	var acid_rect := Rect2(acid_position, Vector2(20, OrganicaHeart.ACID_HEIGHT))
	var puddle := actor.lay_acid(acid_rect)
	if not is_instance_valid(puddle) or puddle.is_armed() or puddle.rect != acid_rect:
		return _fail("flaque non créée ou déjà active")
	if not await stage.capture("01_acide_avant.png", "Vraie flaque du Cœur corrosif, avant son armement."):
		return _fail("capture flaque en attente")
	for _index: int in 70:
		if not is_instance_valid(puddle) or puddle.is_armed():
			break
		await stage.frames(1)
	if not is_instance_valid(puddle) or not puddle.is_armed() or puddle.rect != acid_rect:
		return _fail("pas d’armement réel dans le même rectangle")
	if not await stage.capture("02_acide_active.png", "La même flaque, armée par son compteur de jeu."):
		return _fail("capture flaque active")
	puddle.queue_free()
	await stage.frames(1)
	if not actor.configure(&"nerveux", OrganicaHostility.DORMANCE):
		return _fail("configuration nerveuse")
	actor.target = h
	actor.start_attack(actor.shoots)
	var announced: Array[Rect2] = actor.telegraph_rects().duplicate()
	if actor.phase != Enemy.Phase.WINDUP or announced.is_empty():
		return _fail("aucune zone électrique annoncée en jeu")
	if not await stage.capture("03_nerveux_annonce.png", "Cœur nerveux : télégraphe du vrai coup, avant les colonnes actives."):
		return _fail("capture annonce électrique")
	actor.set_physics_process(true)
	for _index: int in 130:
		await stage.frames(1)
		if actor.phase != Enemy.Phase.WINDUP:
			break
	if actor.phase != Enemy.Phase.ACTIVE or actor.telegraph_rects() != announced:
		return _fail("le vrai coup ne s’est pas activé dans les mêmes zones")
	if not await stage.capture("04_nerveux_actif.png", "Même attaque : colonnes actives, dans les rectangles annoncés."):
		return _fail("capture colonne active")
	actor.set_physics_process(false)
	actor.hide()
	var world := Node2D.new()
	a.add_child(world)
	var registry := OrganicaBestiary.new()
	var id := registry.spawn(&"parasite", 0)
	var mutation := registry.record(id, OrganicaBestiary.ABOMINATION_AT, OrganicaHostility.AGRESSION)
	var beast := OrganicaPopulation.create(&"parasite", mutation, OrganicaHostility.AGRESSION, id)
	var desired := m.recovery_foot(HEART_ROOM, h.global_position - Vector2(side * 56.0, 0))
	if not desired.is_finite() or desired.distance_to(h.global_position) > 160.0:
		return _fail("appui pour la dépouille hors cadre")
	beast.position = world.to_local(desired)
	beast.registry = registry
	var species: StringName = beast.species
	world.add_child(beast)
	beast.set_physics_process(false)
	beast.defeated.connect(func(enemy: Enemy) -> void:
		registry.kill(id)
		Servant.register_corpse(enemy))
	beast._die()
	await stage.frames(2)
	var corpse: OrganicaCorpse
	for child: Node in world.get_children():
		if child is OrganicaCorpse:
			corpse = child
			break
	if species not in [&"rampant", &"parasite"] or corpse == null or corpse.species != species or corpse.stage != mutation:
		return _fail("dépouille de même espèce et stade absente")
	corpse.set_process(false)
	if not await stage.capture("05_depouille.png", "Dépouille du Parasite abomination, signalée par une vraie mort."):
		return _fail("capture dépouille")
	var mark := Servant.take_corpse(corpse.global_position, 10.0)
	if mark.is_empty() or registry.fate(id) != OrganicaBestiary.SERVANT:
		return _fail("pas de relève du même identifiant")
	var servant := Servant.new()
	servant.configure(mark, 1)
	servant.position = world.to_local(mark.pos)
	world.add_child(servant)
	servant.set_physics_process(false)
	await stage.frames(2)
	if servant.species != species or servant.organica_stage != mutation or is_instance_valid(corpse):
		return _fail("la marque n’a pas été consommée ou l’identité est perdue")
	return await stage.capture("06_serviteur.png", "Cette même dépouille relevée par la mécanique de serviteur, même mutation.")


func _fail(message: String) -> bool:
	printerr("CB45 FX ", message)
	return false
