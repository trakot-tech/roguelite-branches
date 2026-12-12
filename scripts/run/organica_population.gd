class_name OrganicaPopulation
extends RefCounted
## Où vivent les monstres d'Organica (lot 9). Le tirage dépend de la graine de
## l'expédition, sans toucher au tirage du plan des salles.
## Règles : la salle d'entrée reste vide ; une salle à cœur a 2 monstres (le cœur
## suffit à la rendre dure) ; les autres en ont 2 à 4. Au plus une Génitrice, un
## Tisseur et un Dévoreur par salle : ainsi ils ne sont jamais seuls. Chacune des
## 10 espèces apparaît au moins une fois par expédition.

const SALT: int = 0x0A6A
const HEART_ROOM: int = 2
const ROOM_MIN: int = 2
const ROOM_MAX: int = 4
const ONE_PER_ROOM: Array[StringName] = [&"genitrice", &"tisseur", &"devoreur"]


## Renvoie, pour chaque salle, la liste des espèces qui y vivent.
static func plan(run_seed: int, rooms: Array, entry: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed ^ SALT
	var sizes: Array[int] = []
	var result: Array = []
	for room_id: int in range(rooms.size()):
		var size: int = 0
		if room_id != entry:
			var has_heart: bool = rooms[room_id].get("heart", &"") != &""
			size = HEART_ROOM if has_heart else rng.randi_range(ROOM_MIN, ROOM_MAX)
		sizes.append(size)
		var empty: Array[StringName] = []
		result.append(empty)
	# 1. Chaque espèce une fois, dans des salles tirées au hasard.
	var species: Array[StringName] = []
	for key: StringName in OrganicaBestiary.SPECIES:
		species.append(key)
	_shuffle(species, rng)
	for kind: StringName in species:
		var open: Array[int] = []
		for room_id: int in range(result.size()):
			if result[room_id].size() < sizes[room_id] and _allowed(result[room_id], kind):
				open.append(room_id)
		if open.is_empty():
			continue
		result[open[rng.randi_range(0, open.size() - 1)]].append(kind)
	# 2. Les places restantes, au hasard parmi les espèces permises.
	for room_id: int in range(result.size()):
		while result[room_id].size() < sizes[room_id]:
			var choices: Array[StringName] = []
			for kind: StringName in species:
				if _allowed(result[room_id], kind):
					choices.append(kind)
			result[room_id].append(choices[rng.randi_range(0, choices.size() - 1)])
	return result


## Renvoie une liste vide si la répartition respecte toutes les règles.
static func validate(population: Array, rooms: Array, entry: int) -> PackedStringArray:
	var problems := PackedStringArray()
	if population.size() != rooms.size():
		problems.append("nombre de salles")
		return problems
	var seen: Dictionary = {}
	for room_id: int in range(population.size()):
		var here: Array = population[room_id]
		var has_heart: bool = rooms[room_id].get("heart", &"") != &""
		if room_id == entry and not here.is_empty():
			problems.append("salle d'entrée occupée")
		elif room_id != entry and has_heart and here.size() != HEART_ROOM:
			problems.append("salle à cœur %d : %d monstres" % [room_id, here.size()])
		elif room_id != entry and not has_heart and (here.size() < ROOM_MIN or here.size() > ROOM_MAX):
			problems.append("salle %d : %d monstres" % [room_id, here.size()])
		for kind: Variant in here:
			if not OrganicaBestiary.SPECIES.has(kind):
				problems.append("espèce inconnue en salle %d" % room_id)
				continue
			seen[kind] = true
			if ONE_PER_ROOM.has(kind) and here.count(kind) > 1:
				problems.append("%s en double en salle %d" % [kind, room_id])
	if seen.size() != OrganicaBestiary.SPECIES.size():
		problems.append("%d espèces sur %d" % [seen.size(), OrganicaBestiary.SPECIES.size()])
	return problems


## Crée le monstre d'une espèce, réglé sur son stade et l'hostilité. null si l'espèce est inconnue.
static func create(kind: StringName, stage: int, hostility: StringName, id: int = -1) -> OrganicaBeast:
	var beast: OrganicaBeast = null
	if kind == &"parasite":
		beast = OrganicaCrawler.new()
	elif kind == &"oeil":
		beast = OrganicaEye.new()
	elif kind == &"gardien":
		beast = OrganicaGuardian.new()
	elif kind == &"sangsue":
		beast = OrganicaLeech.new()
	elif kind == &"anticorps":
		beast = OrganicaAntibody.new()
	elif kind == &"gueule":
		beast = OrganicaMaw.new()
	elif kind == &"assimile":
		beast = OrganicaAssimilated.new()
	elif kind == &"genitrice":
		beast = OrganicaBrooder.new()
	elif kind == &"tisseur":
		beast = OrganicaWeaver.new()
	elif kind == &"devoreur":
		beast = OrganicaDevourer.new()
	if beast == null:
		return null
	if not beast.configure(stage, hostility, id):
		beast.free()
		return null
	beast.kind = kind
	return beast


static func _allowed(here: Array, kind: StringName) -> bool:
	return not (ONE_PER_ROOM.has(kind) and here.has(kind))


static func _shuffle(values: Array[StringName], rng: RandomNumberGenerator) -> void:
	for index: int in range(values.size() - 1, 0, -1):
		var other: int = rng.randi_range(0, index)
		var kept: StringName = values[index]
		values[index] = values[other]
		values[other] = kept
