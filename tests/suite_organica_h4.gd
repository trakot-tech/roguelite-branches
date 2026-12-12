extends RefCounted
## Récit H-4 : les monstres d'une salle d'Organica apparaissent depuis le registre de l'expédition.


func run(t: Node) -> void:
	await _test_spawn(t)
	_test_placement(t)
	await _test_grace(t)


func _test_spawn(t: Node) -> void:
	var expedition := OrganicaState.begin(51803)
	if expedition == null:
		t.check(false, "H-4 · préparation de l'expédition")
		return
	# Une salle avec au moins 3 monstres, pour avoir de quoi tuer et revenir.
	var room_id: int = -1
	for candidate: int in range(expedition.to_dict()["plan"]["rooms"].size()):
		if expedition.monsters_in(candidate).size() >= 3:
			room_id = candidate
			break
	t.check(room_id >= 0, "H-4 · une salle peuplée existe")
	if room_id < 0:
		return
	var room: Dictionary = expedition.room_definition(room_id)
	var world: Node2D = t._make_world()
	var first: Array[OrganicaBeast] = OrganicaRoomSpawner.spawn_room(expedition, room_id, world)
	var expected: int = expedition.monsters_in(room_id).size()
	var same: bool = first.size() == expected
	for beast: OrganicaBeast in first:
		beast.set_physics_process(false)
		same = same and beast.kind == expedition.bestiary.species(beast.monster_id) \
			and beast.stage == expedition.bestiary.stage(beast.monster_id) and beast.hostility == expedition.hostility()
	t.check(same, "H-4 · tous les monstres de la salle apparaissent, avec leur espèce et leur stade (%d sur %d)" % [first.size(), expected])
	var safe: bool = true
	for beast: OrganicaBeast in first:
		for entry: Variant in room["entries"].values():
			safe = safe and (entry as Vector2).distance_to(beast.position) >= OrganicaRoomSpawner.ENTRY_GAP
		for other: OrganicaBeast in first:
			safe = safe and (other == beast or other.position.distance_to(beast.position) >= OrganicaRoomSpawner.SPREAD)
	t.check(safe, "H-4 · aucun monstre près d'une entrée ni collé à un autre")
	# BUG-08 (relecture du 08/12) : recharger la salle pendant que ses monstres sont là n'en crée pas d'autres.
	var duplicate_world: Node2D = t._make_world()
	t.check(OrganicaRoomSpawner.spawn_room(expedition, room_id, duplicate_world).is_empty(),
		"H-4 · BUG-08 · une salle chargée deux fois ne double pas ses monstres")
	await t._cleanup(duplicate_world)
	# BUG-09 : même avec plus de monstres que de places, chacun reçoit une place.
	var crowded: Array[Vector2] = OrganicaRoomSpawner.standing_spots(room, 40)
	t.check(crowded.size() == 40, "H-4 · BUG-09 · chaque monstre a une place même dans une salle trop petite (%d sur 40)" % crowded.size())
	await t._frames(2)
	# Un monstre agit : le registre compte. Un monstre meurt : il reste mort.
	var actor: OrganicaBeast = first[0]
	var before: int = expedition.bestiary.events(actor.monster_id)
	actor.act(2)
	var victim: OrganicaBeast = first[1]
	var victim_id: int = victim.monster_id
	Servant.clear_corpses()
	victim._die()
	var corpse: Array = Servant.corpses.filter(func(c: Dictionary) -> bool: return int(c.get("monster_id", -1)) == victim_id)
	t.check(corpse.size() == 1 and int(corpse[0].get("stage", -1)) == expedition.bestiary.stage(victim_id),
		"H-4 · un monstre tué dans une vraie salle laisse un seul cadavre relevable, avec son stade (%d)" % corpse.size())
	# Relecture GPT de Floz (11/12) : le corps disparaît après 8 s ; la Faucheuse ne peut plus le relever.
	await t._frames(1)
	var body: OrganicaCorpse = null
	for node: Node in t.get_tree().get_nodes_in_group(&"organica_corpses"):
		if node is OrganicaCorpse and (node as OrganicaCorpse).monster_id == victim_id:
			body = node as OrganicaCorpse
	var gone: bool = body != null and not body.age(OrganicaCorpse.LIFE + 0.1)
	var still_listed: bool = Servant.corpses.any(func(c: Dictionary) -> bool: return int(c.get("monster_id", -1)) == victim_id)
	t.check(gone and not still_listed,
		"H-4 · corps disparu après 8 s : plus relevable par la Faucheuse (corps trouvé %s, encore relevable %s)" % [body != null, still_listed])
	Servant.clear_corpses()
	t.check(expedition.bestiary.events(actor.monster_id) == before + 2
		and expedition.bestiary.fate(victim_id) == OrganicaBestiary.DEAD,
		"H-4 · les actions et la mort d'un monstre arrivent au registre")
	await t._cleanup(world)
	# On revient dans la salle : le mort n'est plus là, les autres si.
	var again_world: Node2D = t._make_world()
	var second: Array[OrganicaBeast] = OrganicaRoomSpawner.spawn_room(expedition, room_id, again_world)
	var back: bool = second.size() == expected - 1
	for beast: OrganicaBeast in second:
		beast.set_physics_process(false)
		back = back and beast.monster_id != victim_id
	t.check(back, "H-4 · un monstre tué reste mort quand on revient (%d sur %d)" % [second.size(), expected - 1])
	await t._cleanup(again_world)
	# La salle d'entrée reste vide, et une salle inconnue ne crée rien.
	var empty_world: Node2D = t._make_world()
	var entry_room: int = expedition.to_dict()["plan"]["entry"]
	t.check(OrganicaRoomSpawner.spawn_room(expedition, entry_room, empty_world).is_empty()
		and OrganicaRoomSpawner.spawn_room(expedition, 999, empty_world).is_empty()
		and OrganicaRoomSpawner.spawn_room(null, room_id, empty_world).is_empty(),
		"H-4 · rien dans la salle d'entrée ni dans une salle inconnue")
	await t._cleanup(empty_world)


## BUG-09 (relecture du 08/12) : sur de vraies expéditions, chaque monstre a sa propre place.
func _test_placement(t: Node) -> void:
	# Sur de vraies expéditions, chaque salle a assez de vraies places (sans partager) pour ses monstres.
	var tight: Array[String] = []
	var near_door: Array[String] = []
	var rooms_seen: int = 0
	var very_near: int = 0
	for run_seed: int in range(1, 21):
		var run := OrganicaState.begin(run_seed)
		if run == null:
			tight.append("graine %d illisible" % run_seed)
			continue
		for each_room: int in range(run.to_dict()["plan"]["rooms"].size()):
			var wanted: int = run.monsters_in(each_room).size()
			if wanted == 0:
				continue
			var definition: Dictionary = run.room_definition(each_room)
			var spots: Array[Vector2] = OrganicaRoomSpawner.standing_spots(definition, wanted)
			var crammed: bool = spots.size() != wanted
			for i: int in range(spots.size()):
				for j: int in range(i + 1, spots.size()):
					crammed = crammed or spots[i].distance_to(spots[j]) < OrganicaRoomSpawner.SPREAD
			if crammed:
				tight.append("%d/%d (%d monstres)" % [run_seed, each_room, wanted])
			# Pour information : distance du monstre le plus proche d'une entrée, dans chaque salle.
			var nearest: float = INF
			for feet: Vector2 in spots:
				for entry: Variant in definition["entries"].values():
					nearest = minf(nearest, (entry as Vector2).distance_to(feet))
			if nearest < OrganicaRoomSpawner.ENTRY_GAP:
				near_door.append("%d/%d:%dpx" % [run_seed, each_room, roundi(nearest)])
			rooms_seen += 1
			if nearest < OrganicaRoomSpawner.ENTRY_GAP / 2.0:
				very_near += 1
	t.check(tight.is_empty(), "H-4 · BUG-09 · 20 expéditions : chaque monstre a sa propre place (salles serrées : %s ; près d'une entrée : %d salles, ex. %s)"
		% [tight.slice(0, 5), near_door.size(), near_door.slice(0, 8)])
	print("  info places : %d salles peuplées, %d avec un monstre à moins de %d px d'une entrée, %d à moins de %d px"
		% [rooms_seen, near_door.size(), roundi(OrganicaRoomSpawner.ENTRY_GAP), very_near, roundi(OrganicaRoomSpawner.ENTRY_GAP / 2.0)])


## Répit à l'entrée : 1 s sans bouger ni attaquer ; un coup reçu le réveille.
func _test_grace(t: Node) -> void:
	var world: Node2D = t._make_world()
	var bug := OrganicaCrawler.new()
	bug.configure(OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE)
	bug.position = Vector2(300, 320)
	bug.grace = OrganicaRoomSpawner.ENTRY_GRACE
	world.add_child(bug)
	bug.set_physics_process(false)
	var hero: Hero = t._spawn_hero(world, preload("res://data/heroes/sabreur.tres"), 312.0)
	await t._frames(2)
	var hp_before: int = hero.health.hp
	for i: int in range(30):
		bug.step(1.0 / 60.0)
	var calm: bool = bug.phase == Enemy.Phase.IDLE and hero.health.hp == hp_before and bug.grace > 0.0
	bug.health.invulnerable_time = 0.0
	bug.receive_hit(DamageInfo.make(1, &"test"), null)
	bug.step(1.0 / 60.0)
	t.check(calm and is_zero_approx(bug.grace),
		"H-4 · répit d'entrée : le monstre attend sans attaquer, et se réveille dès qu'on le frappe")
	await t._cleanup(world)
