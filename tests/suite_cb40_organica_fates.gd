extends RefCounted

const FAUCHEUSE := preload("res://data/heroes/faucheuse.tres")
const ALIVE := OrganicaBestiary.ALIVE
const DEAD := OrganicaBestiary.DEAD
const EATEN := OrganicaBestiary.EATEN
const SERVANT := OrganicaBestiary.SERVANT


func run(t: Node) -> void:
	_model_events(t)
	await _real_corpse_paths(t)


func _model_events(t: Node) -> void:
	var book := OrganicaBestiary.new()
	var eater := book.spawn(&"devoreur", 1)
	var meal := book.spawn(&"parasite", 1)
	var eaten := book.spawn(&"oeil", 1)
	var raised := book.spawn(&"gardien", 1)
	var events: Array[Array] = []
	var deaths: Array[int] = []
	var observe := func(id: int, old: StringName, next: StringName) -> void:
		events.append([id, old, next, book.fate(id), book.events(eater)])
	book.monster_fate_changed.connect(observe)
	book.monster_defeated.connect(func(id: int) -> void: deaths.append(id))
	var refuses: bool = not book.devour(eater, meal, OrganicaHostility.DORMANCE) and not book.mark_eaten(eaten) \
		and book.raise_servant(raised) == -1 and not book.kill(-999)
	var success: bool = book.kill(meal) and book.kill(eaten) and book.kill(raised) \
		and book.devour(eater, meal, OrganicaHostility.DORMANCE) and book.mark_eaten(eaten) and book.raise_servant(raised) == 0
	refuses = refuses and not book.devour(eater, meal, OrganicaHostility.DORMANCE) and not book.mark_eaten(meal) \
		and not book.mark_eaten(raised) and book.raise_servant(eaten) == -1 and not book.kill(eaten) and not book.kill(raised)
	t.check(refuses and success and deaths == [meal, eaten, raised]
		and events == [[meal, ALIVE, DEAD, DEAD, 0], [eaten, ALIVE, DEAD, DEAD, 0], [raised, ALIVE, DEAD, DEAD, 0],
			[meal, DEAD, EATEN, EATEN, 1], [eaten, DEAD, EATEN, EATEN, 1], [raised, DEAD, SERVANT, SERVANT, 1]],
		"CB40 devenirs : émission après mutation, chaque transition réussie une seule fois, décès seuls dans le signal historique")
	var raw := book.to_dict()
	var reloaded := OrganicaBestiary.from_dict(raw, 2)
	t.check(reloaded != null and reloaded.to_dict() == raw and reloaded.fate(meal) == EATEN and reloaded.fate(raised) == SERVANT,
		"CB40 devenirs : même format de bestiaire et relecture fidèle")
	book.monster_fate_changed.disconnect(observe)


func _real_corpse_paths(t: Node) -> void:
	Servant.clear_corpses()
	var model := OrganicaState.begin(51803)
	var room := -1
	for id: int in model.bestiary.ids():
		if model.bestiary.species(id) == &"devoreur" and model.monsters_in(model.bestiary.room(id)).size() >= 3:
			room = model.bestiary.room(id)
			break
	t.check(room >= 0, "CB40 devenirs : salle réelle avec Dévoreur et deux corps possibles")
	if room < 0:
		return
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, FAUCHEUSE, 200.0)
	var spawned := OrganicaRoomSpawner.spawn_room(model, room, world)
	var eater: OrganicaDevourer
	var victims: Array[OrganicaBeast] = []
	for actor: OrganicaBeast in spawned:
		actor.set_physics_process(false)
		if actor is OrganicaDevourer:
			eater = actor as OrganicaDevourer
		elif actor.leaves_corpse():
			victims.append(actor)
	if eater == null or victims.size() < 2:
		t.check(false, "CB40 devenirs : les nœuds du bestiaire ont bien été instanciés")
		await t._cleanup(world)
		return
	var raised := victims[0]
	var meal := victims[1]
	var raised_id := raised.monster_id
	var meal_id := meal.monster_id
	eater.global_position = Vector2(640.0, t.FLOOR_Y)
	raised.global_position = Vector2(214.0, t.FLOOR_Y)
	meal.global_position = Vector2(650.0, t.FLOOR_Y)
	await t._frames(3)
	var seen: Array[Array] = []
	var deaths: Array[int] = []
	model.bestiary.monster_fate_changed.connect(func(id: int, old: StringName, next: StringName) -> void: seen.append([id, old, next]))
	model.bestiary.monster_defeated.connect(func(id: int) -> void: deaths.append(id))
	var landed := true
	for victim: OrganicaBeast in [raised, meal]:
		landed = victim.receive_hit(DamageInfo.from_player(hero.player_slot, 100000, &"coup"), hero) and landed
	await t._frames(3)
	var old_eater_events := model.bestiary.events(eater.monster_id)
	hero.intent.zone_pressed = true
	await t._frames(3)
	var servants := Servant.of_slot(t.get_tree(), hero.player_slot)
	var has_servant := servants.any(func(s: Servant) -> bool: return s.get_parent() == world)
	var fed := eater.eat_nearby() >= 0
	var no_replay := eater.eat_nearby() == -1 and not model.bestiary.mark_eaten(meal_id) and model.bestiary.raise_servant(raised_id) < 0
	t.check(landed and has_servant and fed and no_replay and model.bestiary.fate(raised_id) == SERVANT
		and model.bestiary.fate(meal_id) == EATEN and model.bestiary.events(eater.monster_id) == old_eater_events + 1
		and deaths == [raised_id, meal_id] and seen == [[raised_id, ALIVE, DEAD], [meal_id, ALIVE, DEAD],
			[raised_id, DEAD, SERVANT], [meal_id, DEAD, EATEN]],
		"CB40 devenirs : dégâts reçus, zone réelle de la Faucheuse et Dévoreur envoient les quatre événements exacts")
	Servant.clear_corpses()
	await t._cleanup(world)
