class_name OrganicaLayout
extends RefCounted
## Plan logique d'Organica. Les indices de rooms servent d'identifiants de salles.
## Chaque lien décrit un passage dans les deux sens, sauf une valve (from -> to).

const HEARTS: Array[StringName] = [
	&"musculaire", &"immunitaire", &"nerveux", &"corrosif",
	&"blinde", &"symbiotique", &"mutant",
]
const ROOM_COUNTS: Array[Vector2i] = [Vector2i(10, 12), Vector2i(12, 15), Vector2i(15, 18)]
const LINK_KINDS: Array[StringName] = [&"artery", &"detour", &"shortcut", &"valve"]


static func generate(run_seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed
	var roll := rng.randi_range(0, 99)
	var heart_count := 4
	if roll < 30:
		heart_count = 3
	elif roll >= 70:
		heart_count = 5
	var bounds := ROOM_COUNTS[heart_count - 3]
	var room_count := rng.randi_range(bounds.x, bounds.y)
	var exit_room := room_count - 1
	var rooms: Array[Dictionary] = []
	var interior: Array[int] = []
	for room_id: int in range(room_count):
		rooms.append({"heart": &""})
		if room_id > 0 and room_id < exit_room:
			interior.append(room_id)
	_shuffle(interior, rng)
	var detour: int = interior.pop_back()
	var dead_end: int = interior.pop_back()
	var backbone: Array[int] = [0]
	backbone.append_array(interior)
	backbone.append(exit_room)

	var varieties: Array[int] = []
	for index: int in range(HEARTS.size()):
		varieties.append(index)
	_shuffle(varieties, rng)
	interior.append(detour)
	_shuffle(interior, rng)
	for index: int in range(heart_count):
		rooms[interior[index]]["heart"] = HEARTS[varieties[index]]

	var links: Array[Dictionary] = []
	for index: int in range(backbone.size() - 1):
		_add_link(links, backbone[index], backbone[index + 1], &"artery")
	var fork := rng.randi_range(0, backbone.size() - 2)
	_add_link(links, backbone[fork], detour, &"detour")
	_add_link(links, detour, backbone[fork + 1], &"detour")
	var parent := rng.randi_range(1, backbone.size() - 2)
	_add_link(links, backbone[parent], dead_end, &"artery")

	var shortcut_start := rng.randi_range(0, backbone.size() - 5)
	var shortcut_end := rng.randi_range(shortcut_start + 3, backbone.size() - 1)
	_add_link(links, backbone[shortcut_start], backbone[shortcut_end], &"shortcut")
	var valve_start := rng.randi_range(shortcut_start + 1, backbone.size() - 3)
	var valve_end := rng.randi_range(valve_start + 2, backbone.size() - 1)
	if rng.randi_range(0, 1) == 1:
		_add_link(links, backbone[valve_start], backbone[valve_end], &"valve")
	else:
		_add_link(links, backbone[valve_end], backbone[valve_start], &"valve")

	return {"rooms": rooms, "links": links, "entry": 0, "exit": exit_room}


## Renvoie une liste vide si le plan est sûr. Un cœur détruit peut être effacé
## de sa salle (heart vide) sans changer l'identifiant de la salle.
static func validate(layout: Dictionary) -> PackedStringArray:
	var rooms: Variant = layout.get("rooms", [])
	var links: Variant = layout.get("links", [])
	if not (rooms is Array and links is Array):
		return PackedStringArray(["Salles ou liens invalides."])
	var room_count: int = rooms.size()
	var entry: Variant = layout.get("entry", -1)
	var exit_room: Variant = layout.get("exit", -1)
	if not _is_room(entry, room_count) or not _is_room(exit_room, room_count) or entry == exit_room:
		return PackedStringArray(["Entrée ou sortie invalide."])

	var hearts: Dictionary = {}
	for room_id: int in range(room_count):
		var room: Variant = rooms[room_id]
		if not room is Dictionary:
			return PackedStringArray(["Salle invalide : %d." % room_id])
		var heart: Variant = room.get("heart", &"")
		if not (heart is StringName or heart is String):
			return PackedStringArray(["Cœur invalide dans la salle %d." % room_id])
		var heart_id := StringName(heart)
		if heart_id == &"":
			continue
		if not HEARTS.has(heart_id) or hearts.has(heart_id):
			return PackedStringArray(["Cœur inconnu ou répété : %s." % heart_id])
		hearts[heart_id] = true

	var neighbors: Array[Array] = []
	for room_id: int in range(room_count):
		var adjacent: Array[int] = []
		neighbors.append(adjacent)
	var passages: Dictionary = {}
	for link: Variant in links:
		if not link is Dictionary:
			return PackedStringArray(["Lien invalide."])
		var from_room: Variant = link.get("from", -1)
		var to_room: Variant = link.get("to", -1)
		var kind: Variant = link.get("kind", &"")
		if not _is_room(from_room, room_count) or not _is_room(to_room, room_count) or from_room == to_room:
			return PackedStringArray(["Extrémités de lien invalides."])
		if not (kind is StringName or kind is String) or not LINK_KINDS.has(StringName(kind)):
			return PackedStringArray(["Type de lien inconnu."])
		var pair := Vector2i(mini(from_room, to_room), maxi(from_room, to_room))
		if passages.has(pair):
			return PackedStringArray(["Passage répété entre %d et %d." % [pair.x, pair.y]])
		passages[pair] = true
		if StringName(kind) != &"valve":
			neighbors[from_room].append(to_room)
			neighbors[to_room].append(from_room)

	# Avec toutes les valves fermées, les liens restants sont réversibles.
	# Atteindre chaque salle depuis la sortie prouve les trajets dans les deux sens.
	var seen := PackedByteArray()
	seen.resize(room_count)
	seen[exit_room] = 1
	var pending: Array[int] = []
	pending.append(exit_room)
	while not pending.is_empty():
		var current: int = pending.pop_back()
		for neighbor: int in neighbors[current]:
			if seen[neighbor] == 0:
				seen[neighbor] = 1
				pending.append(neighbor)
	for room_id: int in range(room_count):
		if seen[room_id] == 0:
			return PackedStringArray(["Pas de trajet sûr entre la salle %d et la sortie sans les valves." % room_id])
	return PackedStringArray()


static func _add_link(links: Array[Dictionary], from_room: int, to_room: int, kind: StringName) -> void:
	links.append({"from": from_room, "to": to_room, "kind": kind})


static func _is_room(value: Variant, room_count: int) -> bool:
	return value is int and value >= 0 and value < room_count


static func _shuffle(values: Array[int], rng: RandomNumberGenerator) -> void:
	for index: int in range(values.size() - 1, 0, -1):
		var other := rng.randi_range(0, index)
		var saved := values[index]
		values[index] = values[other]
		values[other] = saved
