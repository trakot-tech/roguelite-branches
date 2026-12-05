class_name BiomeLayout
extends RefCounted
## Plan logique et définitions chargeables des salles du biome.

const LEGACY_VERSION: int = 1
const VERSION: int = 2

const PUITS: StringName = &"biome_puits"
const ENTRY: StringName = &"puits_entree"
const CACHOT: StringName = &"puits_cachot"
const DESCENTE: StringName = &"puits_descente"
const BOSS: StringName = &"puits_antre"
const EXIT: StringName = &"puits_sortie"

const _FIXED_ROOMS: Dictionary = {ENTRY: &"entry", BOSS: &"boss", EXIT: &"exit"}


## Chaque connexion relie deux salles dans les deux sens.
static func build_puits(descent: Dictionary = {}) -> Dictionary:
	var plan: Dictionary = {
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

	if not descent.is_empty():
		plan["version"] = VERSION
		plan["descent"] = descent.duplicate()
	return plan


## Empreinte indépendante de l'ordre des salles et des connexions bidirectionnelles.
static func fingerprint(plan: Dictionary) -> String:
	var rooms: Array[String] = []
	for id: Variant in plan["rooms"]:
		rooms.append("%s:%s" % [id, plan["rooms"][id]])
	rooms.sort()
	var links: Array[String] = []
	for pair: Array in plan["connections"]:
		var ends: Array[String] = [String(pair[0]), String(pair[1])]
		ends.sort()
		links.append(">".join(ends))
	links.sort()
	var parts: Array = [String(plan["biome_id"]), rooms, links]
	if plan.has("descent"):
		var terrain: Dictionary = plan["descent"]
		var keys: Array[String] = []
		for field: Variant in terrain:
			if not field is String:
				return ""
			keys.append(field)
		keys.sort()
		parts.append(plan["version"])
		for key: String in keys:
			parts.append([key, terrain[key]])
	return var_to_str(parts).sha256_text()


## Identité du plan et de l'arrivée. Une épingle V1 désigne la carte d'indice 0.
static func checkpoint(seed: int, id: StringName, entry: String, def: Dictionary, descent: Dictionary) -> Dictionary:
	var plan := build_puits(descent)
	return {"version": plan.get("version", LEGACY_VERSION), "seed": seed, "fingerprint": fingerprint(plan),
		"room": String(id), "entry": entry, "terrain": def["room_terrain"],
		"arrival": def["entries"][entry]}


## Recharge exactement le terrain choisi. Le repli ne s'applique qu'au tirage initial.
static func descent_def(identity: Dictionary) -> Dictionary:
	if identity.is_empty():
		return MapPool.load_def(&"a1", 0)
	if identity.get("p") == "site:puits_descente":
		var fixed := SectorBuilder.puits_descent_fallback()
		return fixed if fixed["gen"] == identity else {}
	if identity.get("sector") != "a1" or not identity.get("index") is int \
			or not identity.get("version") is int or not identity.get("fp") is String:
		return {}
	var def := MapPool.load_identity(identity)
	return def if MapPool.identity(def) == identity else {}


## Terrains prévalidés, réemployés avec des arrivées et des portes propres aux salles.
static func room_def(id: StringName, descent: Dictionary = {}) -> Dictionary:
	var def: Dictionary
	if id == DESCENTE:
		def = descent_def(descent)
		if def.is_empty():
			return {}
		def["entries"] = {"arrival": def["entries"]["from_refuge"]}
	else:
		if id not in [ENTRY, CACHOT, BOSS, EXIT]:
			return {}
		def = SiteDug.def(SectorDefs.LAIR)
		var arrival: Vector2 = Vector2(548, 264) if id == EXIT else def["entries"]["from_carrefour"]
		def["entries"] = {"arrival": arrival}
		if id != BOSS:
			def["boss"] = null
			def.erase("tier_boss")
		if id in [ENTRY, EXIT]:
			def["fragile"] = []
			def.erase("nav_terrain")
	var rect: Rect2 = def["gates"][0]["rect"]
	var destination: StringName = SectorDefs.START
	for link: Array in build_puits()["connections"]:
		if link[0] == id:
			destination = link[1]
			break
	match id:
		ENTRY:
			def["title"] = "Les Puits — Entrée"
			rect = Rect2(110, 260, 40, 60)
		CACHOT:
			def["title"] = "Les Puits — Cachot"
		DESCENTE:
			def["title"] = "Les Puits — Descente"
		BOSS:
			def["title"] = "Les Puits — Antre du Geôlier"
		EXIT:
			def["title"] = "Les Puits — Sortie"
	var gen: Dictionary = def["gen"]
	def["room_terrain"] = MapPool.identity(gen) if gen.has("pool") else gen.duplicate()
	def["kind"] = "lair" if id == BOSS else ("route" if id == DESCENTE else "room")
	def["route"] = ""
	def["gates"] = [{
		"id": &"puits_passage", "rect": rect, "to": destination,
		"entry": "home" if id == EXIT else "arrival",
		"label": _arrival_label(destination), "requires_clear": id in [DESCENTE, BOSS],
		"closed_label": "Vaincre le Geôlier" if id == BOSS else "Dégager la descente",
	}]
	def["trouvailles"] = []
	def["sources"] = []
	for key: String in ["generated", "gen", "phenomena"]:
		def.erase(key)
	return def


static func _arrival_label(destination: StringName) -> String:
	match destination:
		CACHOT: return "Cachot →"
		DESCENTE: return "Descente ↓"
		BOSS: return "Antre du Geôlier →"
		EXIT: return "Sortie des Puits →"
	return "Refuge →"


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
