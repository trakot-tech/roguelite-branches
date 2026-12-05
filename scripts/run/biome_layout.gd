class_name BiomeLayout
extends RefCounted
## Plan logique et définitions chargeables des salles du biome.

const PUITS: StringName = &"biome_puits"
const ENTRY: StringName = &"puits_entree"
const CACHOT: StringName = &"puits_cachot"
const DESCENTE: StringName = &"puits_descente"
const BOSS: StringName = &"puits_antre"
const EXIT: StringName = &"puits_sortie"

const _FIXED_ROOMS: Dictionary = {ENTRY: &"entry", BOSS: &"boss", EXIT: &"exit"}


## Chaque connexion relie deux salles dans les deux sens.
static func build_puits() -> Dictionary:
	return {
		"biome_id": PUITS,
		"rooms": {
			ENTRY: &"entry",
			CACHOT: &"cachot",
			DESCENTE: &"puits_vertical",
			BOSS: &"boss",
			EXIT: &"exit",
		},
		"connections": [
			[ENTRY, CACHOT],
			[CACHOT, DESCENTE],
			[DESCENTE, BOSS],
			[BOSS, EXIT],
		],
	}


## Terrains préexistants pour l'essai de chargement. Les raccords et la reprise
## seront définis avec leurs propres points d'arrivée et identités.
static func room_def(id: StringName) -> Dictionary:
	var def: Dictionary
	match id:
		CACHOT:
			def = SiteDug.def(SectorDefs.LAIR)
			def["title"] = "Les Puits — Cachot"
			def["entries"] = {"arrival": def["entries"]["from_carrefour"]}
			def["boss"] = null
			def.erase("tier_boss")
		DESCENTE:
			def = MapPool.load_def(&"a1", 0)
			if def.is_empty():
				return {}
			def["title"] = "Les Puits — Descente"
			def["entries"] = {"arrival": def["entries"]["from_refuge"]}
		_:
			return {}
	def["kind"] = "room"
	def["route"] = ""
	def["gates"] = []
	def["trouvailles"] = []
	def["sources"] = []
	for key: String in ["generated", "gen", "phenomena"]:
		def.erase(key)
	return def


static func validate(plan: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	if plan.get("biome_id") != PUITS or not plan.get("rooms") is Dictionary \
			or not plan.get("connections") is Array:
		errors.append("Structure du plan des Puits invalide")
		return errors

	var rooms: Dictionary = plan["rooms"]
	for fixed_id: StringName in _FIXED_ROOMS:
		if rooms.get(fixed_id) != _FIXED_ROOMS[fixed_id]:
			errors.append("Salle fixe absente ou invalide : %s" % fixed_id)

	var neighbors: Dictionary = {}
	var ids: Array[StringName] = []
	for room_id: Variant in rooms:
		if room_id is not StringName or not String(room_id).begins_with("puits_"):
			errors.append("Identifiant de salle invalide")
			continue
		ids.append(room_id)
		neighbors[room_id] = []
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	for id: StringName in ids:
		if not _FIXED_ROOMS.has(id) and rooms[id] not in [&"cachot", &"puits_vertical"]:
			errors.append("Type de salle invalide : %s" % id)
	if not errors.is_empty():
		return errors

	var connections: Array = plan["connections"]
	for index: int in range(connections.size()):
		var pair: Variant = connections[index]
		if not pair is Array or pair.size() != 2:
			errors.append("Connexion invalide à l'indice %d" % index)
			continue
		var from: Variant = pair[0]
		var to: Variant = pair[1]
		if not from is StringName or not to is StringName or from == to \
				or not neighbors.has(from) or not neighbors.has(to):
			errors.append("Connexion invalide à l'indice %d" % index)
			continue
		if to in neighbors[from]:
			errors.append("Connexion en double à l'indice %d" % index)
			continue
		neighbors[from].append(to)
		neighbors[to].append(from)

	if neighbors[EXIT] != [BOSS]:
		errors.append("La sortie doit être reliée uniquement à l'antre")

	var visited: Dictionary = {ENTRY: true}
	var pending: Array[StringName] = [ENTRY]
	while not pending.is_empty():
		var current: StringName = pending.pop_back()
		for neighbor: StringName in neighbors[current]:
			if not visited.has(neighbor):
				visited[neighbor] = true
				pending.append(neighbor)
	for id: StringName in ids:
		if not visited.has(id):
			errors.append("Salle inaccessible depuis l'entrée : %s" % id)
	return errors
