class_name RefugePlan
extends RefCounted
## Plan logique du sanctuaire V4, sans scènes ni état de jeu.

const ENTRANCE: StringName = &"accueil"
const EXIT_ROOM: StringName = &"departs"

# [D] Répartition des activités et noms de travail. Les salles sans seuil
# précisé sont ouvertes dès l'arrivée. Le seuil du Boss Rush est proposé.
const _ROOMS: Array[Dictionary] = [
	{"id": ENTRANCE, "name": "Accueil", "role": &"preparation",
		"activities": ["Choisir son personnage et son ultime", "Consulter les arbres de progression"],
		"unlock": &"open"},
	{"id": &"entrainement", "name": "Salle d'entraînement", "role": &"training",
		"activities": ["S'entraîner sur des mannequins", "Lire les dégâts et les statistiques"],
		"unlock": &"open"},
	{"id": &"collection", "name": "Salle des collections", "role": &"collection",
		"activities": ["Consulter les armes, monstres et reliques découverts", "Voir les trophées de boss"],
		"unlock": &"open"},
	{"id": &"boss_rush", "name": "Salle du Boss Rush", "role": &"boss_rush",
		"activities": ["Lancer le mode Boss Rush"],
		"unlock": &"first_starting_boss"},
	{"id": EXIT_ROOM, "name": "Salle des départs", "role": &"departures",
		"activities": ["Partir vers l'un des trois biomes par un passage physique"],
		"unlock": &"open"},
]

# [D] Chaque liaison est déclarée une seule fois et se parcourt dans les deux sens.
const _LINKS: Array[Array] = [
	[ENTRANCE, &"entrainement"],
	[ENTRANCE, &"collection"],
	[ENTRANCE, EXIT_ROOM],
	[&"entrainement", &"boss_rush"],
]

# [D] Esquisses des passages, selon l'architecture propre à chaque biome.
const _BIOME_EXITS: Dictionary = {
	&"biome_puits": "Escalier de pierre qui descend vers les cachots",
	&"biome_cretes": "Percée dans la roche vers un chemin de montagne",
	&"biome_foret": "Passage sous les racines vers les terres inondées",
}


static func rooms() -> Array[Dictionary]:
	return _ROOMS.duplicate(true)


## Destinations et descriptions des passages, toutes depuis EXIT_ROOM.
static func biome_exits() -> Dictionary:
	return _BIOME_EXITS.duplicate()


static func neighbors(id: StringName) -> Array[StringName]:
	var adjacent: Array[StringName] = []
	for link: Array in _LINKS:
		if link[0] == id:
			adjacent.append(link[1])
		elif link[1] == id:
			adjacent.append(link[0])
	return adjacent


## Plus court trajet topologique, bornes incluses. Les verrous sont indépendants.
static func path(from: StringName, to: StringName) -> Array[StringName]:
	var result: Array[StringName] = []
	var ids: Array[StringName] = []
	for room: Dictionary in _ROOMS:
		ids.append(room["id"])
	if not ids.has(from) or not ids.has(to):
		return result

	var queue: Array[StringName] = [from]
	var previous: Dictionary = {from: from}
	while not queue.is_empty():
		var current: StringName = queue.pop_front()
		if current == to:
			while current != from:
				result.append(current)
				current = previous[current]
			result.append(from)
			result.reverse()
			return result
		for next: StringName in neighbors(current):
			if ids.has(next) and not previous.has(next):
				previous[next] = current
				queue.append(next)
	return result


## progress peut contenir defeated_bosses, un tableau facultatif d'identifiants.
## Les valeurs mal formées et les identifiants inconnus ne débloquent rien.
static func unlocked_rooms(progress: Dictionary) -> Array[StringName]:
	var defeated: Variant = progress.get("defeated_bosses", [])
	var won_starting_boss: bool = false
	if defeated is Array:
		for biome_id: StringName in WorldGraph.starts():
			var boss_id: StringName = WorldGraph.biome(biome_id)["boss_id"]
			for value: Variant in defeated:
				if (value is String or value is StringName) and StringName(value) == boss_id:
					won_starting_boss = true
					break

	var unlocked: Array[StringName] = []
	for room: Dictionary in _ROOMS:
		if room["unlock"] == &"open" or (room["unlock"] == &"first_starting_boss" and won_starting_boss):
			unlocked.append(room["id"])
	return unlocked


static func validate() -> Array[String]:
	var errors: Array[String] = []
	var ids: Dictionary = {}
	for room: Dictionary in _ROOMS:
		var id: StringName = room["id"]
		if id == &"" or ids.has(id):
			errors.append("Identifiant de salle vide ou en double : %s" % id)
		ids[id] = true

	var open_rooms: Array[StringName] = unlocked_rooms({})
	if not open_rooms.has(ENTRANCE) or not open_rooms.has(EXIT_ROOM):
		errors.append("L'accueil et la salle des départs doivent exister et être ouverts")

	for link: Array in _LINKS:
		if not ids.has(link[0]) or not ids.has(link[1]):
			errors.append("Liaison vers une salle inconnue : %s ↔ %s" % [link[0], link[1]])

	for id: StringName in ids:
		if path(ENTRANCE, id).is_empty():
			errors.append("Salle inaccessible depuis l'accueil : %s" % id)

	var starts: Array[StringName] = WorldGraph.starts()
	if _BIOME_EXITS.size() != 3 or starts.size() != 3:
		errors.append("Le refuge doit avoir trois sorties de départ")
	for biome_id: StringName in starts:
		if _BIOME_EXITS.get(biome_id, "") == "":
			errors.append("Sortie manquante vers %s" % biome_id)
	return errors
