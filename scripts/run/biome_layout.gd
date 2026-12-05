class_name BiomeLayout
extends RefCounted
## Plan logique et définitions chargeables des salles du biome.

const LEGACY_VERSION: int = 1
const VERSION: int = 2
const RETURN_VERSION: int = 3
const SECRET_VERSION: int = 4

const PUITS: StringName = &"biome_puits"
const ENTRY: StringName = &"puits_entree"
const CACHOT: StringName = &"puits_cachot"
const RESERVE: StringName = &"puits_reserve"
const SECRET: StringName = &"puits_cachot_secret"
const SECRET_GATE: StringName = &"puits_secret"
const SECRET_WALL := Rect2(32, 64, 16, 152)
const SECRET_HINT_POINT := Vector2(40, 190)
const SECRET_HINT_RADIUS: float = 64.0
const SECRET_POST := Vector2(365, 320)
const DESCENTE: StringName = &"puits_descente"
const BOSS: StringName = &"puits_antre"
const EXIT: StringName = &"puits_sortie"

const SHORTCUT: StringName = &"puits_raccourci"
const SHORTCUT_FROM: StringName = BOSS
const SHORTCUT_TO: StringName = RESERVE

const _FIXED_ROOMS: Dictionary = {ENTRY: &"entry", BOSS: &"boss", EXIT: &"exit"}


static func has_secret(seed: int) -> bool:
	return posmod(seed, 2) == 0


## Chaque connexion relie deux salles dans les deux sens.
static func build_puits(descent: Dictionary = {}, returns: bool = false, secret: bool = false,
		version: int = 0) -> Dictionary:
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
		plan["version"] = RETURN_VERSION if returns else VERSION
		plan["descent"] = descent.duplicate()
	if returns:
		plan["version"] = RETURN_VERSION
		plan["rooms"][RESERVE] = &"reserve"
		plan["connections"].append_array([[CACHOT, RESERVE], [SHORTCUT_FROM, SHORTCUT_TO]])
		plan["shortcut"] = [String(SHORTCUT_FROM), String(SHORTCUT_TO)]
	if version == SECRET_VERSION:
		plan["version"] = SECRET_VERSION
		if secret:
			plan["rooms"][SECRET] = &"secret"
			plan["connections"].append([CACHOT, SECRET])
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
	if plan.has("shortcut"):
		parts.append(plan["shortcut"])
	return var_to_str(parts).sha256_text()


## Identité du plan et de l'arrivée. Une épingle V1 désigne la carte d'indice 0.
static func checkpoint(seed: int, id: StringName, entry: String, def: Dictionary, descent: Dictionary,
		returns: bool = false, secret: bool = false,
		version: int = 0) -> Dictionary:
	var plan := build_puits(descent, returns, secret, version)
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
static func room_def(id: StringName, descent: Dictionary = {}, returns: bool = false, secret: bool = false) -> Dictionary:
	var def: Dictionary
	if id == DESCENTE:
		def = descent_def(descent)
		if def.is_empty():
			return {}
		def["entries"] = {"arrival": def["entries"]["from_refuge"]}
	else:
		if id not in [ENTRY, CACHOT, BOSS, EXIT] and not (id == RESERVE and returns) \
				and not (id == SECRET and secret):
			return {}
		def = SiteDug.def(SectorDefs.LAIR)
		var arrival: Vector2 = Vector2(548, 264) if id == EXIT else def["entries"]["from_carrefour"]
		def["entries"] = {"arrival": arrival}
		if id != BOSS:
			def["boss"] = null
			def.erase("tier_boss")
		if id in [ENTRY, EXIT, RESERVE, SECRET]:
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
		RESERVE:
			def["title"] = "Les Puits — Réserve"
		SECRET:
			def["title"] = "Les Puits — Cachot secret"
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
	if returns:
		_add_return_passages(id, def)
	if secret and id == CACHOT:
		def["entries"]["from_secret"] = Vector2(58, 264)
		def["gates"].append(_passage(SECRET_GATE, Vector2(16, 216), SECRET, "arrival", false, 24.0))
		def["fragile"].append({"rect": SECRET_WALL, "res": 1})
	elif id == SECRET:
		def["gates"] = [_passage(&"puits_retour", Vector2(130, 320), CACHOT, "from_secret")]
	def["trouvailles"] = []
	def["sources"] = []
	for key: String in ["generated", "gen", "phenomena"]:
		def.erase(key)
	return def


## Les arrivées sont hors du seuil des portes, sur des appuis pleins.
## Les cartes a1 ont 24 px d'appui continu après l'entrée et avant la sortie.
static func _add_return_passages(id: StringName, def: Dictionary) -> void:
	var gates: Array = def["gates"]
	var entries: Dictionary = def["entries"]
	var west := Vector2(130, 320)
	var east_arrival := Vector2(548, 264)
	match id:
		ENTRY:
			entries["from_cachot"] = Vector2(180, 320)
		CACHOT:
			entries["from_descente"] = east_arrival
			entries["from_reserve"] = Vector2(395, 320)
			gates.append(_passage(&"puits_retour", west, ENTRY, "from_cachot"))
			gates.append(_passage(&"puits_detour", Vector2(365, 320), RESERVE, "arrival"))
		RESERVE:
			gates.clear()
			entries["from_antre"] = east_arrival
			gates.append(_passage(&"puits_retour", west, CACHOT, "from_reserve"))
			gates.append(_passage(SHORTCUT, Vector2(610, 216), BOSS, "from_reserve", true))
			def["chest"] = Vector2(470, 320)
		DESCENTE:
			var start: Vector2 = entries["arrival"]
			var finish := RunGraph.gate_foot(gates[0])
			var fallback: bool = def["room_terrain"].get("p") == "site:puits_descente"
			entries["from_antre"] = finish + (Vector2(18, 0) if fallback else Vector2(-24, 0))
			if fallback:
				gates[0]["rect"] = Rect2(finish - Vector2(14, 60), Vector2(28, 60))
			gates.append(_passage(&"puits_retour", start + Vector2(24, 0), CACHOT, "from_descente", false, 20.0))
		BOSS:
			entries["from_reserve"] = Vector2(395, 320)
			entries["from_sortie"] = east_arrival
			gates.append(_passage(&"puits_retour", Vector2(170, 320), DESCENTE, "from_antre"))
			gates.append(_passage(SHORTCUT, Vector2(365, 320), RESERVE, "from_antre"))
		EXIT:
			gates.append(_passage(&"puits_retour", Vector2(470, 320), BOSS, "from_sortie"))


static func _passage(id: StringName, feet: Vector2, to: StringName, entry: String,
		locked: bool = false, width: float = 40.0) -> Dictionary:
	return {"id": id, "rect": Rect2(feet - Vector2(width / 2.0, 60), Vector2(width, 60)),
		"to": to, "entry": entry, "label": "Raccourci · " + _arrival_label(to) if id == SHORTCUT else _arrival_label(to),
		"requires_clear": false, "shortcut_locked": locked, "closed_label": "Barre de l’autre côté"}


static func _arrival_label(destination: StringName) -> String:
	match destination:
		ENTRY: return "Entrée des Puits ←"
		RESERVE: return "Réserve"
		CACHOT: return "Cachot →"
		SECRET: return "Cachot secret"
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
		if not _FIXED_ROOMS.has(id) and rooms[id] not in [&"cachot", &"puits_vertical", &"reserve", &"secret"]:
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

	if rooms.has(SECRET) and (rooms[SECRET] != &"secret" or neighbors[SECRET] != [CACHOT]):
		errors.append("Le cachot secret doit être un détour du cachot")

	var shortcut: Variant = plan.get("shortcut", [])
	if plan.get("version") in [RETURN_VERSION, SECRET_VERSION] and (shortcut != [String(SHORTCUT_FROM), String(SHORTCUT_TO)]
			or SHORTCUT_TO not in neighbors[SHORTCUT_FROM]):
		errors.append("Raccourci des Puits invalide")
	var visited: Dictionary = {ENTRY: true}
	var pending: Array[StringName] = [ENTRY]
	while not pending.is_empty():
		var current: StringName = pending.pop_back()
		for neighbor: StringName in neighbors[current]:
			if plan.get("version") in [RETURN_VERSION, SECRET_VERSION] and ((current == SHORTCUT_FROM and neighbor == SHORTCUT_TO)
					or (current == SHORTCUT_TO and neighbor == SHORTCUT_FROM)):
				continue
			if not visited.has(neighbor):
				visited[neighbor] = true
				pending.append(neighbor)
	for id: StringName in ids:
		if not visited.has(id):
			errors.append("Salle inaccessible depuis l'entrée : %s" % id)
	return errors
