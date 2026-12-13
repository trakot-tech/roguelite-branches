class_name BiomeLayout
extends RefCounted
## Plan logique et définitions chargeables des salles du biome.

const LEGACY_VERSION: int = 1
const VERSION: int = 2
const RETURN_VERSION: int = 3
const SECRET_VERSION: int = 4
const ALTAR_VERSION: int = 5
const MERCHANT_VERSION: int = 6
const RETURN_VERSIONS: Array[int] = [RETURN_VERSION, SECRET_VERSION, ALTAR_VERSION, MERCHANT_VERSION]
const SECRET_VERSIONS: Array[int] = [SECRET_VERSION, ALTAR_VERSION, MERCHANT_VERSION]
const ALTAR_VERSIONS: Array[int] = [ALTAR_VERSION, MERCHANT_VERSION]

const PUITS: StringName = &"biome_puits"
const ENTRY: StringName = &"puits_entree"
const CACHOT: StringName = &"puits_cachot"
const RESERVE: StringName = &"puits_reserve"
const ALTAR: StringName = &"puits_autel"
const ALTAR_GATE: StringName = &"puits_halte"
const MERCHANT: StringName = &"puits_marchand"
const MERCHANT_GATE: StringName = &"puits_soins"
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


const CRETES_VERSION: int = 1
const CRETES: StringName = &"biome_cretes"
const CRETES_ENTRY: StringName = &"cretes_entree"
const CRETES_RAMPARTS: StringName = &"cretes_remparts"
const CRETES_CAVE: StringName = &"cretes_cave"
const CRETES_PASSAGE: StringName = &"cretes_passage"
const CRETES_BOSS: StringName = &"cretes_bastion"
const CRETES_EXIT: StringName = &"cretes_sortie"

const _CRETES_ROOMS: Dictionary = {
	CRETES_ENTRY: &"entry", CRETES_RAMPARTS: &"remparts", CRETES_CAVE: &"cave",
	CRETES_PASSAGE: &"passage_ancre", CRETES_BOSS: &"boss", CRETES_EXIT: &"exit",
}
const _CRETES_CONNECTIONS: Array = [
	[CRETES_ENTRY, CRETES_RAMPARTS], [CRETES_RAMPARTS, CRETES_CAVE],
	[CRETES_RAMPARTS, CRETES_PASSAGE], [CRETES_PASSAGE, CRETES_BOSS],
	[CRETES_BOSS, CRETES_EXIT],
]
const _CRETES_TITLES: Dictionary = {
	CRETES_ENTRY: "Porte des Crêtes", CRETES_RAMPARTS: "Chemin des remparts",
	CRETES_CAVE: "Cave des remparts", CRETES_PASSAGE: "Passage de la corniche",
	CRETES_BOSS: "Bastion du Souverain", CRETES_EXIT: "Sortie des Crêtes",
}
# Une paire indique l'abscisse du seuil puis celle de l'arrivée depuis la même liaison.
const _CRETES_THRESHOLDS: Dictionary = {
	CRETES_ENTRY: {CRETES_RAMPARTS: Vector2i(528, 480)},
	CRETES_RAMPARTS: {
		CRETES_ENTRY: Vector2i(80, 128), CRETES_CAVE: Vector2i(304, 352),
		CRETES_PASSAGE: Vector2i(560, 512),
	},
	CRETES_CAVE: {CRETES_RAMPARTS: Vector2i(80, 128)},
	CRETES_PASSAGE: {CRETES_RAMPARTS: Vector2i(80, 128), CRETES_BOSS: Vector2i(560, 512)},
	CRETES_BOSS: {CRETES_PASSAGE: Vector2i(132, 180), CRETES_EXIT: Vector2i(604, 552)},
	CRETES_EXIT: {CRETES_BOSS: Vector2i(80, 128)},
}
const CRETES_FALLBACK: int = 0
const _CRETES_PASSAGE_PROFILES: Array = [
	[[0, 40]], # Galerie horizontale de repli.
	[[0, 40], [20, 38], [30, 36], [50, 34]],
	[[0, 40], [20, 38], [35, 36], [50, 38], [60, 40]],
]

const FINAL_BIOME: StringName = &"boss_final"
const FINAL_ROOM: StringName = &"retenue"
const ORGANICA: StringName = &"biome_organica"
const ORGANICA_WAITING: StringName = &"organica_attente"
const ORGANICA_WAITING_VERSION: int = 1
const FINAL_EXIT: StringName = &"retenue_sortie"
const FINAL_VERSION: int = 1

const FORET_VERSION: int = 1
const FORET: StringName = &"biome_foret"
const FORET_ENTRY: StringName = &"foret_entree"
const FORET_ROOTS: StringName = &"foret_racines"
const FORET_GLADE: StringName = &"foret_clairiere"
const FORET_PASSAGE: StringName = &"foret_passage"
const FORET_BOSS: StringName = &"foret_arbre"
const FORET_EXIT: StringName = &"foret_sortie"
const FORET_FALLBACK: int = 0

const _FORET_ROOMS: Dictionary = {
	FORET_ENTRY: &"entry", FORET_ROOTS: &"racines", FORET_GLADE: &"clairiere",
	FORET_PASSAGE: &"passage_racines", FORET_BOSS: &"boss", FORET_EXIT: &"exit",
}
const _FORET_CONNECTIONS: Array = [
	[FORET_ENTRY, FORET_ROOTS], [FORET_ROOTS, FORET_GLADE],
	[FORET_ROOTS, FORET_PASSAGE], [FORET_PASSAGE, FORET_BOSS], [FORET_BOSS, FORET_EXIT],
]
const _FORET_TITLES: Dictionary = {
	FORET_ENTRY: "Lisière des racines", FORET_ROOTS: "Chemin des racines",
	FORET_GLADE: "Clairière du marais", FORET_PASSAGE: "Sous les racines",
	FORET_BOSS: "Pied du grand arbre", FORET_EXIT: "Trouée de la Forêt",
}
const _FORET_THRESHOLDS: Dictionary = {
	FORET_ENTRY: {FORET_ROOTS: Vector2i(528, 480)},
	FORET_ROOTS: {
		FORET_ENTRY: Vector2i(80, 128), FORET_GLADE: Vector2i(304, 352),
		FORET_PASSAGE: Vector2i(560, 512),
	},
	FORET_GLADE: {FORET_ROOTS: Vector2i(80, 128)},
	FORET_PASSAGE: {FORET_ROOTS: Vector2i(80, 128), FORET_BOSS: Vector2i(560, 512)},
	FORET_BOSS: {FORET_PASSAGE: Vector2i(80, 128), FORET_EXIT: Vector2i(560, 512)},
	FORET_EXIT: {FORET_BOSS: Vector2i(80, 128)},
}
const _FORET_PASSAGE_PROFILES: Array = [
	[[0, 40]], # Galerie sèche de repli.
	[[0, 40], [21, 38], [36, 36], [49, 38], [59, 40]],
	[[0, 40], [22, 42], [36, 44], [49, 42], [59, 40]],
]
const _FORET_ROOT_STATIONS: Dictionary = {
	FORET_ENTRY: "Racines jumelles de la lisière",
	FORET_GLADE: "Racine en arche de la clairière",
}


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
	if version in SECRET_VERSIONS:
		plan["version"] = version
		if secret:
			plan["rooms"][SECRET] = &"secret"
			plan["connections"].append([CACHOT, SECRET])
	if version in ALTAR_VERSIONS:
		plan["rooms"][ALTAR] = &"autel"
		plan["connections"].append([CACHOT, ALTAR])
	if version == MERCHANT_VERSION:
		plan["rooms"][MERCHANT] = &"marchand"
		plan["connections"].append([CACHOT, MERCHANT])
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
	if plan.has(P04Troncon.DUO_WIRE):
		parts.append([P04Troncon.DUO_WIRE, plan[P04Troncon.DUO_WIRE]])
	if plan.has("shortcut"):
		parts.append(plan["shortcut"])
	if plan["biome_id"] is StringName and plan["biome_id"] == CRETES:
		parts.append([plan["version"], plan["passage"]])
	if plan["biome_id"] in [FORET, FINAL_BIOME, ORGANICA]:
		parts.append([plan["version"], plan["passage"]])
	return var_to_str(parts).sha256_text()


## Identité du plan et de l'arrivée. Une épingle V1 désigne la carte d'indice 0.
static func checkpoint(seed: int, id: StringName, entry: String, def: Dictionary, descent: Dictionary,
		returns: bool = false, secret: bool = false,
		version: int = 0) -> Dictionary:
	var plan := build_puits(descent, returns, secret, version)
	return room_checkpoint(seed, id, entry, def, plan)


static func room_checkpoint(seed: int, id: StringName, entry: String, def: Dictionary, plan: Dictionary) -> Dictionary:
	return {"version": plan.get("version", LEGACY_VERSION), "seed": seed, "fingerprint": fingerprint(plan),
		"room": String(id), "entry": entry, "terrain": def["room_terrain"],
		"arrival": def["entries"][entry]}


## Recharge exactement le terrain choisi. Le repli ne s'applique qu'au tirage initial.
static func descent_def(identity: Dictionary) -> Dictionary:
	if identity.is_empty():
		return MapPool.load_def(&"a1", 0)
	var site: Variant = identity.get("p")
	if site is String and site == "site:puits_descente":
		if not identity.get("v") is int or not identity.get("c") is String:
			return {}
		var fixed := SectorBuilder.puits_descent_fallback()
		return fixed if fixed["gen"] == identity else {}
	if not identity.get("sector") is String or identity.get("sector") != "a1" or not identity.get("index") is int \
			or not identity.get("version") is int or not identity.get("fp") is String:
		return {}
	var def := MapPool.load_identity(identity)
	return def if MapPool.identity(def) == identity else {}


## Terrains prévalidés, réemployés avec des arrivées et des portes propres aux salles.
static func room_def(id: StringName, descent: Dictionary = {}, returns: bool = false,
		secret: bool = false, altar: bool = false, merchant: bool = false, pilot: bool = false) -> Dictionary:
	var def: Dictionary
	if id == DESCENTE:
		def = descent_def(descent)
		if def.is_empty():
			return {}
		def["entries"] = {"arrival": def["entries"]["from_refuge"]}
	else:
		if id not in [ENTRY, CACHOT, BOSS, EXIT] and not (id == RESERVE and returns) \
				and not (id == SECRET and secret) and not (id == ALTAR and altar) \
				and not (id == MERCHANT and merchant):
			return {}
		def = SiteDug.def(SectorDefs.LAIR)
		var arrival: Vector2 = Vector2(548, 264) if id == EXIT else def["entries"]["from_carrefour"]
		def["entries"] = {"arrival": arrival}
		if id != BOSS:
			def["boss"] = null
			def.erase("tier_boss")
		if id in [ENTRY, EXIT, RESERVE, SECRET, ALTAR, MERCHANT]:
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
		ALTAR:
			def["title"] = "Les Puits — Halte d’autel"
		MERCHANT:
			def["title"] = "Les Puits — Halte de soins"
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
	if altar and id == CACHOT:
		def["entries"]["from_altar"] = Vector2(498, 320)
		def["gates"].append(_passage(ALTAR_GATE, Vector2(470, 320), ALTAR, "arrival"))
	elif id == ALTAR:
		def["gates"] = [_passage(&"puits_retour", Vector2(130, 320), CACHOT, "from_altar")]
		def["altar"] = Vector2(380, 320)
	if merchant and id == CACHOT:
		def["entries"]["from_merchant"] = Vector2(280, 320)
		def["gates"].append(_passage(MERCHANT_GATE, Vector2(250, 320), MERCHANT, "arrival"))
	elif id == MERCHANT:
		def["gates"] = [_passage(&"puits_retour", Vector2(130, 320), CACHOT, "from_merchant")]
		def["merchant"] = Vector2(235, 320)
	def["trouvailles"] = []
	def["sources"] = []
	for key: String in ["generated", "gen", "phenomena"]:
		def.erase(key)
	if pilot and id == DESCENTE:
		return P04Troncon.assemble_descente(def)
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
		ALTAR: return "Halte d’autel"
		MERCHANT: return "Halte de soins"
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
		if not _FIXED_ROOMS.has(id) and rooms[id] not in [&"cachot", &"puits_vertical", &"reserve", &"secret", &"autel", &"marchand"]:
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

	var version: Variant = plan.get("version", LEGACY_VERSION)
	if version is int and version in ALTAR_VERSIONS and (not rooms.has(ALTAR)
			or rooms[ALTAR] != &"autel" or neighbors[ALTAR] != [CACHOT]):
		errors.append("La halte d’autel doit être un détour du cachot")

	if version is int and version == MERCHANT_VERSION and (not rooms.has(MERCHANT)
			or rooms[MERCHANT] != &"marchand" or neighbors[MERCHANT] != [CACHOT]):
		errors.append("La halte de soins doit être un détour du cachot")

	var shortcut: Variant = plan.get("shortcut", [])
	if version in RETURN_VERSIONS and (not shortcut is Array or shortcut != [String(SHORTCUT_FROM), String(SHORTCUT_TO)]
			or SHORTCUT_TO not in neighbors[SHORTCUT_FROM]):
		errors.append("Raccourci des Puits invalide")
	var visited: Dictionary = {ENTRY: true}
	var pending: Array[StringName] = [ENTRY]
	while not pending.is_empty():
		var current: StringName = pending.pop_back()
		for neighbor: StringName in neighbors[current]:
			if version in RETURN_VERSIONS and ((current == SHORTCUT_FROM and neighbor == SHORTCUT_TO)
					or (current == SHORTCUT_TO and neighbor == SHORTCUT_FROM)):
				continue
			if not visited.has(neighbor):
				visited[neighbor] = true
				pending.append(neighbor)
	for id: StringName in ids:
		if not visited.has(id):
			errors.append("Salle inaccessible depuis l'entrée : %s" % id)
	return errors


## Plan des Crêtes. Le choix du passage se fixe à la construction.
static func build_cretes(seed: int, available_passages: Array[int] = [1, 2]) -> Dictionary:
	var first := 1 + posmod(seed, 2)
	var second := 3 - first
	var passage := CRETES_FALLBACK
	for candidate: int in [first, second]:
		if candidate in available_passages:
			passage = candidate
			break
	return {
		"biome_id": CRETES, "version": CRETES_VERSION, "passage": passage,
		"rooms": _CRETES_ROOMS.duplicate(),
		"connections": _CRETES_CONNECTIONS.duplicate(true),
	}


## Le lot fixe le tracé. L'ordre des connexions et leur orientation sont libres.
static func validate_cretes(plan: Dictionary) -> Array[String]:
	var biome_id: Variant = plan.get("biome_id")
	var version: Variant = plan.get("version")
	var passage: Variant = plan.get("passage")
	var rooms: Variant = plan.get("rooms")
	var connections: Variant = plan.get("connections")
	if not biome_id is StringName or biome_id != CRETES or not version is int or version != CRETES_VERSION \
			or not passage is int or passage < 0 or passage >= _CRETES_PASSAGE_PROFILES.size() \
			or not rooms is Dictionary or not connections is Array:
		return ["Structure du plan des Crêtes invalide"]
	if rooms.size() != _CRETES_ROOMS.size():
		return ["Liste des salles des Crêtes invalide"]
	for id: Variant in rooms:
		if not id is StringName or not _CRETES_ROOMS.has(id):
			return ["Identifiant de salle des Crêtes invalide"]
		var kind: Variant = rooms[id]
		if not kind is StringName or kind != _CRETES_ROOMS[id]:
			return ["Type de salle des Crêtes invalide"]

	var missing := _CRETES_CONNECTIONS.duplicate()
	for pair: Variant in connections:
		if not pair is Array or pair.size() != 2 or not pair[0] is StringName or not pair[1] is StringName:
			return ["Connexion des Crêtes invalide"]
		var index := missing.find(pair)
		if index < 0:
			index = missing.find([pair[1], pair[0]])
		if index < 0:
			return ["Connexion des Crêtes inconnue ou en double"]
		missing.remove_at(index)
	if not missing.is_empty():
		return ["Connexion obligatoire des Crêtes absente"]
	return []


## Reconstruit une salle depuis le plan fixé, sans nouveau tirage.
static func cretes_room_def(id: StringName, plan: Dictionary) -> Dictionary:
	if not _CRETES_ROOMS.has(id) or not validate_cretes(plan).is_empty():
		return {}
	var passage: int = plan["passage"] if id == CRETES_PASSAGE else CRETES_FALLBACK
	var def := SiteDug.def(&"chef_cretes") if id == CRETES_BOSS else _cretes_carved_room(id, passage)
	var grid: TerrainGrid = def["terrain"]
	def["title"] = _CRETES_TITLES[id]
	def["entries"] = {}
	def["gates"] = []
	def["sources"] = []
	def["fragile"] = []
	def.erase("nav_terrain")
	def.erase("gen")
	if id == CRETES_ENTRY:
		def["entries"]["arrival"] = _cretes_foot(grid, 96)
	if id == CRETES_RAMPARTS:
		def["miniboss_post"] = _cretes_foot(grid, 420)

	var thresholds: Dictionary = _CRETES_THRESHOLDS[id]
	for to: StringName in thresholds:
		var positions: Vector2i = thresholds[to]
		var feet := _cretes_foot(grid, positions.x)
		def["entries"][String(to)] = _cretes_foot(grid, positions.y)
		var requires_clear := id == CRETES_BOSS and to == CRETES_EXIT
		def["gates"].append({
			"id": to, "rect": Rect2(feet - Vector2(20, 60), Vector2(40, 60)),
			"to": to, "entry": String(id), "label": _CRETES_TITLES[to],
			"requires_clear": requires_clear,
			"closed_label": "Vaincre le Souverain" if requires_clear else "",
		})
	if id == CRETES_BOSS:
		def["kind"] = "lair"
		def["boss_id"] = &"boss_souverain"
	def["room_terrain"] = {
		"p": "site:%s" % id, "v": CRETES_VERSION, "passage": passage,
		"c": SiteDug.identity_checksum(grid, def),
	}
	return def


## Creuse une galerie ou un chemin à ciel ouvert dans un massif plein, par paliers.
static func _cretes_carved_room(id: StringName, passage: int) -> Dictionary:
	var grid := TerrainGrid.new(80, 48, TerrainGrid.SOLID)
	grid.style = &"escarpement"
	var profile: Array = [[0, 40]]
	var ceiling := 0
	if id == CRETES_RAMPARTS:
		profile = [[0, 40], [22, 38], [31, 36], [49, 38], [59, 40]]
	elif id == CRETES_CAVE:
		profile = [[0, 40], [26, 42], [50, 44]]
		ceiling = 21
	elif id == CRETES_PASSAGE:
		profile = _CRETES_PASSAGE_PROFILES[passage]
		if passage == CRETES_FALLBACK:
			ceiling = 18
	var step := 0
	for x: int in range(2, grid.width - 2):
		if step + 1 < profile.size() and x == profile[step + 1][0]:
			step += 1
		var floor_row: int = profile[step][1]
		for y: int in range(ceiling, floor_row):
			grid.set_cell(x, y, TerrainGrid.AIR)
			if ceiling == 0:
				grid.set_back(x, y, TerrainGrid.BACK_SKY)
		if id == CRETES_RAMPARTS:
			for masonry_row: int in range(floor_row, grid.height):
				grid.mat[masonry_row * grid.width + x] = TerrainGrid.MAT_MASONRY
	var solid := grid.merged_rects(TerrainGrid.SOLID)
	var size := grid.size_px()
	solid.append(Rect2(0, -64, size.x, 64))
	return {
		"kind": "room", "route": "", "width": size.x, "height": size.y,
		"top": 0.0, "bottom": size.y, "terrain": grid,
		"solid": solid, "platforms": [], "hazards": [],
		"grunts": [], "lanceurs": [], "dummies": [], "trouvailles": [], "boss": null,
	}


static func _cretes_foot(grid: TerrainGrid, x: int) -> Vector2:
	# La rangée 24 est libre au droit de tous les seuils, y compris sous les voûtes.
	var col := grid.to_cell(Vector2(x, 0)).x
	for row: int in range(24, grid.height):
		if grid.is_solid(col, row):
			return Vector2(x, row * TerrainGrid.CELL)
	return Vector2.INF


## Plan de la Forêt. Le choix du passage se fixe à la construction.
static func build_foret(seed: int, available_passages: Array[int] = [1, 2]) -> Dictionary:
	var first := 1 + posmod(seed, 2)
	var second := 3 - first
	var passage := FORET_FALLBACK
	for candidate: int in [first, second]:
		if candidate in available_passages:
			passage = candidate
			break
	return {
		"biome_id": FORET, "version": FORET_VERSION, "passage": passage,
		"rooms": _FORET_ROOMS.duplicate(),
		"connections": _FORET_CONNECTIONS.duplicate(true),
	}


## Le lot fixe le tracé. L'ordre des connexions et leur orientation sont libres.
static func validate_foret(plan: Dictionary) -> Array[String]:
	var biome_id: Variant = plan.get("biome_id")
	var version: Variant = plan.get("version")
	var passage: Variant = plan.get("passage")
	var rooms: Variant = plan.get("rooms")
	var connections: Variant = plan.get("connections")
	if not biome_id is StringName or biome_id != FORET or not version is int or version != FORET_VERSION \
			or not passage is int or passage < 0 or passage >= _FORET_PASSAGE_PROFILES.size() \
			or not rooms is Dictionary or not connections is Array:
		return ["Structure du plan de la Forêt invalide"]
	if rooms.size() != _FORET_ROOMS.size():
		return ["Liste des salles de la Forêt invalide"]
	for id: Variant in rooms:
		if not id is StringName or not _FORET_ROOMS.has(id):
			return ["Identifiant de salle de la Forêt invalide"]
		var kind: Variant = rooms[id]
		if not kind is StringName or kind != _FORET_ROOMS[id]:
			return ["Type de salle de la Forêt invalide"]

	var missing := _FORET_CONNECTIONS.duplicate()
	for pair: Variant in connections:
		if not pair is Array or pair.size() != 2 or not pair[0] is StringName or not pair[1] is StringName:
			return ["Connexion de la Forêt invalide"]
		var index := missing.find(pair)
		if index < 0:
			index = missing.find([pair[1], pair[0]])
		if index < 0:
			return ["Connexion de la Forêt inconnue ou en double"]
		missing.remove_at(index)
	if not missing.is_empty():
		return ["Connexion obligatoire de la Forêt absente"]
	return []


## Les seuils et les repères de voyage ont chacun une arrivée sur le sol.
static func foret_room_def(id: StringName, plan: Dictionary) -> Dictionary:
	if not _FORET_ROOMS.has(id) or not validate_foret(plan).is_empty():
		return {}
	var passage: int = plan["passage"] if id == FORET_PASSAGE else FORET_FALLBACK
	var grid := _foret_terrain(id, passage)
	var size := grid.size_px()
	var solid := grid.merged_rects(TerrainGrid.SOLID)
	solid.append(Rect2(0, -64, size.x, 64))
	var entries: Dictionary = {}
	var gates: Array[Dictionary] = []
	var def := {
		"kind": "lair" if id == FORET_BOSS else "room",
		"route": "", "title": _FORET_TITLES[id], "terrain": grid,
		"width": size.x, "height": size.y, "top": 0.0, "bottom": size.y,
		"solid": solid, "platforms": [], "hazards": [], "fragile": [],
		"grunts": [], "lanceurs": [], "dummies": [], "trouvailles": [], "sources": [],
		"boss": null, "entries": entries, "gates": gates,
	}
	if id == FORET_ENTRY:
		entries["arrival"] = _foret_foot(grid, 96)
	if id == FORET_GLADE:
		def["miniboss_post"] = _foret_foot(grid, 304)
	if id == FORET_BOSS:
		def["boss"] = _foret_foot(grid, 320)
		def["boss_id"] = &"boss_esprit"
		def["tier_boss"] = true
	if _FORET_ROOT_STATIONS.has(id):
		entries["root_station"] = _foret_foot(grid, 272)
		def["travel_station"] = {
			"kind": &"passage_racines", "entry": "root_station",
			"label": _FORET_ROOT_STATIONS[id],
		}

	var thresholds: Dictionary = _FORET_THRESHOLDS[id]
	for to: StringName in thresholds:
		var positions: Vector2i = thresholds[to]
		var feet := _foret_foot(grid, positions.x)
		entries[String(to)] = _foret_foot(grid, positions.y)
		var requires_clear := id == FORET_BOSS and to == FORET_EXIT
		gates.append({
			"id": to, "rect": Rect2(feet - Vector2(20, 60), Vector2(40, 60)),
			"to": to, "entry": String(id), "label": "Vers %s" % _FORET_TITLES[to],
			"requires_clear": requires_clear,
			"closed_label": "Vaincre l’Esprit" if requires_clear else "",
		})
	def["room_terrain"] = {
		"p": "site:%s" % id, "v": FORET_VERSION, "passage": passage,
		"c": SiteDug.identity_checksum(grid, def),
	}
	return def


## Creuse dans un massif plein. Le passage et le détour gardent un sol continu.
static func _foret_terrain(id: StringName, passage: int) -> TerrainGrid:
	var grid := TerrainGrid.new(80, 48, TerrainGrid.SOLID)
	grid.style = &"foret"
	var profile: Array = [[0, 40]]
	var ceiling := 0
	match id:
		FORET_ROOTS:
			profile = [[0, 40], [23, 38], [57, 40]]
		FORET_GLADE:
			profile = [[0, 40], [26, 42], [50, 40]]
		FORET_PASSAGE:
			profile = _FORET_PASSAGE_PROFILES[passage]
			ceiling = 17
	var step := 0
	for x: int in range(2, grid.width - 2):
		if step + 1 < profile.size() and x == profile[step + 1][0]:
			step += 1
		var floor_row: int = profile[step][1]
		for y: int in range(ceiling, floor_row):
			grid.set_cell(x, y, TerrainGrid.AIR)
			if ceiling == 0:
				grid.set_back(x, y, TerrainGrid.BACK_SKY)
	return grid


static func _foret_foot(grid: TerrainGrid, x: int) -> Vector2:
	# La rangée 24 est sous la voûte et au-dessus du sol de tous les profils.
	var col := grid.to_cell(Vector2(x, 0)).x
	for row: int in range(24, grid.height):
		if grid.is_solid(col, row):
			return Vector2(x, row * TerrainGrid.CELL)
	return Vector2.INF

static func _final_room_def() -> Dictionary:
	var grid := TerrainGrid.new(80, 40, TerrainGrid.SOLID)
	grid.style = &"puits"
	for x: int in range(2, 78):
		var shoulder := (x >= 20 and x < 26) or (x >= 54 and x < 60)
		for y: int in range(4, 33 if shoulder else 35):
			grid.set_cell(x, y, TerrainGrid.AIR)
	var gate := _passage(FINAL_EXIT, Vector2(576, 280), SectorDefs.START, "home")
	gate["label"] = "Retour au Refuge"
	gate["closed_label"] = "Le Veilleur garde la sortie"
	gate["requires_clear"] = true
	var def := {"kind": "lair", "route": "", "title": "La Retenue", "terrain": grid,
		"width": 640.0, "height": 320.0, "top": 0.0, "bottom": 320.0,
		"solid": grid.merged_rects(TerrainGrid.SOLID), "platforms": [], "hazards": [], "fragile": [],
		"grunts": [], "lanceurs": [], "dummies": [], "trouvailles": [], "sources": [],
		"boss": Vector2(320, 280), "boss_id": FINAL_BIOME, "tier_boss": true,
		"entries": {"arrival": Vector2(80, 280)}, "gates": [gate]}
	def["room_terrain"] = {"p": "site:retenue", "v": FINAL_VERSION, "passage": 0,
		"c": SiteDug.identity_checksum(grid, def)}
	return def


static func _organica_waiting_def() -> Dictionary:
	var grid := TerrainGrid.new(48, 40, TerrainGrid.SOLID)
	grid.style = &"puits"
	for x: int in range(2, 46):
		for y: int in range(8, 35):
			grid.set_cell(x, y, TerrainGrid.AIR)
	var def := {"kind": "hall", "route": "", "title": "Organica · Salle d’attente", "terrain": grid,
		"width": 384.0, "height": 320.0, "top": 0.0, "bottom": 320.0, "tint": Color(0.13, 0.18, 0.16),
		"solid": grid.merged_rects(TerrainGrid.SOLID), "platforms": [], "hazards": [], "fragile": [],
		"grunts": [], "lanceurs": [], "dummies": [], "trouvailles": [], "sources": [],
		"boss": null, "entries": {"arrival": Vector2(80, 280)}, "gates": []}
	def["room_terrain"] = {"p": "site:organica_attente", "v": ORGANICA_WAITING_VERSION, "passage": 0,
		"c": SiteDug.identity_checksum(grid, def)}
	return def


static func regional_plan(biome: StringName, seed: int) -> Dictionary:
	match biome:
		CRETES: return build_cretes(seed)
		FORET: return build_foret(seed)
		FINAL_BIOME:
			return {"biome_id": biome, "version": FINAL_VERSION, "passage": 0,
				"rooms": {FINAL_ROOM: &"boss"}, "connections": []}
		ORGANICA:
			return {"biome_id": biome, "version": ORGANICA_WAITING_VERSION, "passage": 0,
				"rooms": {ORGANICA_WAITING: &"hall"}, "connections": []}
	return {}


static func regional_room_def(id: StringName, plan: Dictionary) -> Dictionary:
	var def: Dictionary
	match plan["biome_id"]:
		CRETES: def = cretes_room_def(id, plan)
		FORET: def = foret_room_def(id, plan)
		FINAL_BIOME: return _final_room_def() if id == FINAL_ROOM else {}
		ORGANICA: return _organica_waiting_def() if id == ORGANICA_WAITING else {}
		_: return {}
	if not def.is_empty() and id in [CRETES_EXIT, FORET_EXIT]:
		var grid: TerrainGrid = def["terrain"]
		def["gates"].append(_passage(&"retour_refuge", _cretes_foot(grid, 528), SectorDefs.START, "home"))
		def["room_terrain"]["c"] = SiteDug.identity_checksum(grid, def)
	return def


## Reconstruit le plan annoncé avant toute installation de la salle.
static func coop_plan(params: Dictionary) -> Dictionary:
	var biome := StringName(String(params.get("biome", "")))
	var seed: Variant = params.get("seed", null)
	if not seed is int:
		return {}
	if biome == PUITS:
		var descent: Variant = params.get("descent", null)
		if not descent is Dictionary or descent.is_empty() or params.get("version", -1) != MERCHANT_VERSION:
			return {}
		var puits := build_puits(descent, true, has_secret(seed), MERCHANT_VERSION)
		if params.has(P04Troncon.DUO_WIRE):
			var signature := P04Troncon.duo_signature()
			if signature.is_empty() or params[P04Troncon.DUO_WIRE] != signature:
				return {}
			puits[P04Troncon.DUO_WIRE] = signature
		return puits
	if params.has(P04Troncon.DUO_WIRE):
		return {}
	var plan := regional_plan(biome, seed)
	if plan.is_empty() or params.get("version", -1) != plan["version"] \
			or params.get("passage", -1) != plan["passage"]:
		return {}
	return plan


static func coop_room_def(id: StringName, plan: Dictionary) -> Dictionary:
	var room := room_def(id, plan["descent"], true, plan["rooms"].has(SECRET), true, true,
		plan.has(P04Troncon.DUO_WIRE)) \
		if plan["biome_id"] == PUITS else regional_room_def(id, plan)
	if id in [CACHOT, CRETES_PASSAGE] and not room.is_empty():
		# Un poste sur le terrain existant permet un nettoyage avant la Descente et après un changement de biome.
		var foot := Vector2(320, 320)
		if id == CRETES_PASSAGE:
			foot = _cretes_foot(room["terrain"], 320)
		room["kind"] = "route"
		room["grunts"] = [foot]
	return room


static func coop_station_entry(id: StringName, room: Dictionary) -> String:
	if id in [ENTRY, RESERVE]:
		return "arrival"
	var station: Dictionary = room.get("travel_station", {})
	return station.get("entry", "")


static func coop_travel_foot_valid(room: Dictionary, foot: Vector2) -> bool:
	if not foot.is_finite():
		return false
	var grid: TerrainGrid = room.get("terrain", null)
	if not is_instance_valid(grid):
		return false
	var floor_cell := grid.to_cell(foot + Vector2(0, 1))
	var air_cell := grid.to_cell(foot - Vector2(0, 2))
	if not grid.is_solid(floor_cell.x, floor_cell.y) or grid.is_solid(air_cell.x, air_cell.y):
		return false
	for gate: Dictionary in room.get("gates", []):
		var rect: Rect2 = gate.get("rect", Rect2())
		if rect.grow_individual(2.0, 0.0, 2.0, 2.0).has_point(foot - Vector2(0, 2)):
			return false
	return true


## Les seuils et les portes doivent correspondre avant qu'une grille puisse être utilisée.
static func coop_thresholds(def: Dictionary) -> String:
	return var_to_str([def["entries"], def["gates"]]).sha256_text()


static func coop_geometry(def: Dictionary) -> Dictionary:
	var grid: TerrainGrid = def["terrain"]
	return {"w": grid.width, "h": grid.height, "origin": grid.origin, "style": grid.style,
		"cells": grid.cells, "back": grid.back, "mat": grid.mat, "supports": grid.supports,
		"solid": def["solid"], "platforms": def["platforms"], "hazards": def["hazards"],
		"bounds": [def["width"], def["height"], def.get("top", 360.0 - float(def["height"])), def.get("bottom", 360.0)]}


## Repli limité à la géométrie. Le plan et les seuils restent ceux déjà validés.
static func coop_apply_geometry(def: Dictionary, raw: Variant, expected: String) -> bool:
	if not raw is Dictionary or expected.is_empty() or MapPool.fingerprint(raw) != expected:
		return false
	var geometry: Dictionary = raw
	var w: Variant = geometry.get("w", 0)
	var h: Variant = geometry.get("h", 0)
	if not w is int or not h is int or w < 1 or h < 1 \
			or w > MapPool.NET_MAX_W or h > MapPool.NET_MAX_H or w * h > MapPool.NET_MAX_CELLS:
		return false
	var origin: Variant = geometry.get("origin", null)
	var style: Variant = geometry.get("style", null)
	if not origin is Vector2 or not origin.is_finite() or not style is StringName:
		return false
	for key: String in ["cells", "back", "mat", "supports"]:
		var pixels: Variant = geometry.get(key, null)
		if not pixels is PackedByteArray or pixels.size() != w * h:
			return false
	var bounds: Variant = geometry.get("bounds", null)
	if not bounds is Array or bounds.size() != 4:
		return false
	for value: Variant in bounds:
		if not (value is float or value is int) or not is_finite(float(value)):
			return false
	for key: String in ["solid", "platforms", "hazards"]:
		var rects: Variant = geometry.get(key, null)
		if not rects is Array:
			return false
		for rect: Variant in rects:
			if not rect is Rect2 or not rect.is_finite():
				return false
	var grid := TerrainGrid.new(w, h)
	grid.origin = origin
	grid.style = style
	grid.cells = geometry["cells"]
	grid.back = geometry["back"]
	grid.mat = geometry["mat"]
	grid.supports = geometry["supports"]
	def["terrain"] = grid
	# Le type des tableaux fait partie de l'empreinte binaire, même quand ils sont vides.
	for key: String in ["solid", "platforms", "hazards"]:
		def[key] = geometry[key]
	def["width"] = bounds[0]
	def["height"] = bounds[1]
	def["top"] = bounds[2]
	def["bottom"] = bounds[3]
	return true


## Définition d'essai, avec un seuil fixe par voisin, même du côté fermé d'une valve.
static func organica_room_def(room_id: int, plan: Dictionary, grid: TerrainGrid, variant_id: int) -> Dictionary:
	var neighbors: Dictionary = {}
	var visible_links: Array[int] = []
	var links: Array = plan["links"]
	for link_id: int in range(links.size()):
		var link: Dictionary = links[link_id]
		var source: int = link["from"]
		var target: int = link["to"]
		if source == room_id:
			visible_links.append(link_id)
			neighbors[target] = true
		elif target == room_id:
			visible_links.append(link_id)
			neighbors[source] = link["kind"] != &"valve"
	var ids: Array = neighbors.keys()
	ids.sort()
	var size := grid.size_px()
	var entries: Dictionary = {"arrival": Vector2(412, 160)}
	var gates: Array[Dictionary] = []
	var exits: Array[Vector2] = []
	var closed_valves: Array[Vector2] = []
	for index: int in range(ids.size()):
		var neighbor: int = ids[index]
		var feet := Vector2(84 + 56 * index, 160)
		var destination := StringName("organica_%d" % neighbor)
		entries[String(destination)] = feet + Vector2(26, 0)
		if neighbors[neighbor]:
			var gate := _passage(destination, feet, destination, "organica_%d" % room_id)
			gate["label"] = "Salle %d" % neighbor
			gates.append(gate)
			exits.append(feet)
		else:
			closed_valves.append(feet)
	if room_id == plan["exit"]:
		var feet := Vector2(444, 160)
		gates.append(_passage(&"sortie", feet, &"sortie", "arrival"))
		gates.back()["label"] = "Sortie d’essai"
		exits.append(feet)
	var def := {
		"title": "Organica · Salle %d" % room_id, "kind": "room", "route": "",
		"width": size.x, "height": size.y, "top": grid.origin.y, "bottom": grid.origin.y + size.y,
		"tint": Color(0.19, 0.13, 0.16), "terrain": grid,
		"solid": SectorBuilder.solid_rects(grid), "platforms": grid.one_way_rects(),
		"hazards": grid.hazard_rects(), "fragile": [], "entries": entries, "gates": gates,
		"exits": exits, "grunts": [], "lanceurs": [], "dummies": [], "trouvailles": [], "sources": [],
		"organica_visible_links": visible_links, "organica_closed_valves": closed_valves,
		"boss": null,
	}
	def["room_terrain"] = {"p": "organica:%d" % room_id, "v": 1, "passage": variant_id,
		"c": SiteDug.identity_checksum(grid, def)}
	return def
