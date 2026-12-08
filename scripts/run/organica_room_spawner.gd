class_name OrganicaRoomSpawner
extends RefCounted
## Fait apparaître les monstres d'une salle d'Organica (récit H-4).
## Les monstres viennent du registre de l'expédition (OrganicaState.bestiary) :
## même espèce, même stade, et un monstre tué reste mort quand on revient.
## Ce que fait un monstre (signal « acted ») et sa mort sont renvoyés au registre.
## Le stade ne change pas en plein combat : une mutation gagnée se voit à la visite suivante.

## Distance minimale entre un monstre et une entrée de la salle (le héros arrive par là).
const ENTRY_GAP: float = 96.0
## Distance minimale entre deux monstres.
const SPREAD: float = 24.0


## Crée les monstres vivants de la salle dans `parent`. Renvoie les monstres créés.
static func spawn_room(state: OrganicaState, room_id: int, parent: Node) -> Array[OrganicaBeast]:
	var created: Array[OrganicaBeast] = []
	if state == null or parent == null:
		return created
	var alive: Array[int] = []
	for id: int in state.monsters_in(room_id):
		if state.bestiary.fate(id) == OrganicaBestiary.ALIVE and not _present(state, id):
			alive.append(id)
	if alive.is_empty():
		return created
	var spots: Array[Vector2] = standing_spots(state.room_definition(room_id), alive.size())
	if spots.size() < alive.size():
		# On place quand même ceux qui ont une place, plutôt que de vider la salle.
		push_warning("Organica : %d places pour %d monstres dans la salle %d" % [spots.size(), alive.size(), room_id])
	var level: StringName = state.hostility()
	for index: int in range(mini(alive.size(), spots.size())):
		var id: int = alive[index]
		var beast: OrganicaBeast = OrganicaPopulation.create(state.bestiary.species(id), state.bestiary.stage(id), level, id)
		if beast == null:
			continue
		beast.position = spots[index]
		beast.registry = state.bestiary
		beast.acted.connect(func(monster: int, amount: int) -> void:
			state.bestiary.record(monster, amount, state.hostility()))
		beast.defeated.connect(func(_enemy: Enemy) -> void:
			state.bestiary.kill(id))
		parent.add_child(beast)
		state.live[id] = weakref(beast)
		created.append(beast)
	return created


## Vrai si ce monstre est déjà en jeu (son nœud existe encore et n'est pas en train de partir).
static func _present(state: OrganicaState, id: int) -> bool:
	var ref: Variant = state.live.get(id)
	if ref == null:
		return false
	var node: Object = (ref as WeakRef).get_ref()
	if node == null or not is_instance_valid(node) or (node as Node).is_queued_for_deletion():
		state.live.erase(id)
		return false
	return true


## Places debout de la salle, loin des entrées et écartées les unes des autres,
## réparties de gauche à droite. Renvoie moins de `count` places si la salle est trop petite.
static func standing_spots(room: Dictionary, count: int) -> Array[Vector2]:
	var chosen: Array[Vector2] = []
	var sims: Array = room.get("reach", [])
	if sims.is_empty() or count <= 0:
		return chosen
	var entries: Array = room.get("entries", {}).values()
	var candidates: Array[Vector2] = []
	for spot: Variant in (sims[0] as ReachSim).spots.values():
		var feet: Vector2 = spot
		var near_entry: bool = false
		for entry: Variant in entries:
			if (entry as Vector2).distance_to(feet) < ENTRY_GAP:
				near_entry = true
				break
		if not near_entry:
			candidates.append(feet)
	candidates.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
	if candidates.is_empty():
		return chosen
	# Prend des places régulièrement espacées dans la liste triée, en sautant celles trop proches.
	var step: float = float(candidates.size()) / float(count + 1)
	for index: int in range(1, count + 1):
		var start: int = clampi(roundi(step * index), 0, candidates.size() - 1)
		for offset: int in range(candidates.size()):
			var feet: Vector2 = candidates[(start + offset) % candidates.size()]
			var free: bool = true
			for other: Vector2 in chosen:
				if other.distance_to(feet) < SPREAD:
					free = false
					break
			if free:
				chosen.append(feet)
				break
	# Salle trop petite (BUG-09) : chaque monstre vivant doit quand même avoir sa place,
	# sinon il resterait vivant dans le registre sans être dans la salle (porte bloquée).
	# D'abord les places encore libres même trop proches d'un autre monstre, puis on partage.
	for feet: Vector2 in candidates:
		if chosen.size() >= count:
			break
		if not chosen.has(feet):
			chosen.append(feet)
	var placed: int = chosen.size()
	var shared: int = 0
	while chosen.size() < count:
		chosen.append(chosen[shared % placed] + Vector2(8.0 * float(1 + floori(float(shared) / placed)), 0.0))
		shared += 1
	return chosen
