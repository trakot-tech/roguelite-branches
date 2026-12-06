class_name WorldGraph
extends RefCounted
## Destinations logiques de la V4, indépendantes de la génération des secteurs.

const FINAL_ID: StringName = BiomeLayout.FINAL_BIOME
const FINAL_ACCESS: String = "public_final"
const EXTENDED_FIELD: String = "extended_route_version"
const EXTENDED_VERSION: int = 1
const ORGANICA_ID: StringName = BiomeLayout.ORGANICA
const NORMAL: StringName = &"normal"
const SECRET: StringName = &"secret"
const CRETES_SECRET_BOSS: StringName = &"boss_secret_cave_cretes"
const SECRET_VICTORIES: String = "defeated_secret_bosses"

const _STARTS: Array[StringName] = [&"biome_puits", &"biome_cretes", &"biome_foret"]
const _BIOMES: Dictionary = {
	&"biome_puits": {
		"title": "Les Puits oubliés", "boss_id": &"boss_geolier",
		"status": &"jouable", "mini_boss_id": &"mini_boss_puits",
	},
	&"biome_cretes": {
		"title": "Les Crêtes brisées", "boss_id": &"boss_souverain",
		"status": &"jouable", "mini_boss_id": &"mini_boss_cretes",
	},
	&"biome_foret": {
		"title": "La Forêt engloutie", "boss_id": &"boss_esprit",
		"status": &"jouable", "mini_boss_id": &"mini_boss_foret",
	},
	FINAL_ID: {"title": "La Retenue", "boss_id": FINAL_ID, "status": &"jouable"},
}
# Connexions provisoires. Une arête secrète exige un secret_boss_id.
const _EXITS: Dictionary = {
	&"biome_puits": [
		{"to": &"biome_cretes", "type": NORMAL},
		{"to": &"biome_foret", "type": NORMAL},
		{"to": FINAL_ID, "type": NORMAL},
	],
	&"biome_cretes": [
		{"to": &"biome_foret", "type": NORMAL},
		{"to": FINAL_ID, "type": NORMAL},
		{"to": &"biome_puits", "type": SECRET, "secret_boss_id": CRETES_SECRET_BOSS},
	],
	&"biome_foret": [
		{"to": &"biome_cretes", "type": NORMAL},
		{"to": FINAL_ID, "type": NORMAL},
	],
}


static func starts() -> Array[StringName]:
	return _STARTS.duplicate()


static func destinations() -> Array[StringName]:
	var ids := starts()
	ids.append(FINAL_ID)
	return ids


static func biome(id: StringName) -> Dictionary:
	var definition: Dictionary = _BIOMES.get(id, {})
	return definition.duplicate(true)


## Les routes normales sont connues d'emblée. Un secret appartient à cette expédition.
static func visible_routes(id: StringName, run_state: Dictionary) -> Array[Dictionary]:
	var routes: Array[Dictionary] = []
	var enabled := final_enabled(run_state)
	var normal_puits: bool = enabled and id in [BiomeLayout.CRETES, BiomeLayout.FORET] \
		and missing_after_boss(id, run_state) == BiomeLayout.PUITS
	if normal_puits:
		routes.append({"to": BiomeLayout.PUITS, "type": NORMAL})
	for edge: Dictionary in _EXITS.get(id, []):
		if edge["to"] == FINAL_ID:
			if enabled and not _all_bosses_at_exit(id, run_state):
				continue
			if not enabled and id == BiomeLayout.PUITS:
				continue
		if normal_puits and edge["to"] == BiomeLayout.PUITS:
			continue
		if edge["type"] == NORMAL or has_secret_victory(run_state, edge["secret_boss_id"]):
			routes.append(edge.duplicate(true))
	return routes


static func has_secret_victory(run_state: Dictionary, target: StringName) -> bool:
	var victories: Variant = run_state.get(SECRET_VICTORIES, [])
	if victories is Array:
		for boss_id: Variant in victories:
			if (boss_id is String or boss_id is StringName) and StringName(boss_id) == target:
				return true
	return false


## Le boss doit correspondre au biome courant. Les visites déjà achevées bornent le trajet.
static func exits_after(id: StringName, run_state: Dictionary) -> Array[Dictionary]:
	var exits: Array[Dictionary] = []
	if not _boss_matches(id, run_state):
		return exits
	var completed: Array = run_state.get("completed_biomes", [])
	for edge: Dictionary in visible_routes(id, run_state):
		if String(edge["to"]) not in completed:
			exits.append(edge)
	return exits


static func final_enabled(state: Dictionary) -> bool:
	var enabled: Variant = state.get(FINAL_ACCESS, false)
	return enabled is bool and enabled


static func extended_enabled(state: Dictionary) -> bool:
	var version: Variant = state.get(EXTENDED_FIELD, 0)
	return final_enabled(state) and version is int and version == EXTENDED_VERSION


## Issue physique de la Retenue, hors des destinations de voyage rapide.
static func retenue_exit(state: Dictionary) -> StringName:
	return BiomeLayout.ORGANICA_WAITING if extended_enabled(state) else SectorDefs.START


static func _boss_matches(id: StringName, state: Dictionary) -> bool:
	var current: Variant = state.get("biome_id", "")
	var defeated: Variant = state.get("defeated_boss_id", "")
	var boss: Variant = biome(id).get("boss_id", null)
	var completed: Variant = state.get("completed_biomes", [])
	return id in _STARTS and (current is String or current is StringName) and StringName(current) == id \
		and (defeated is String or defeated is StringName) and StringName(defeated) == boss \
		and valid_completed_biomes(completed, id) \
		and (not final_enabled(state) or valid_final_progress(completed, id, state))


static func _all_bosses_at_exit(id: StringName, state: Dictionary) -> bool:
	if not _boss_matches(id, state):
		return false
	var completed: Array = state.get("completed_biomes", [])
	return completed.size() == _STARTS.size() - 1


static func missing_after_boss(id: StringName, state: Dictionary) -> StringName:
	if not final_enabled(state) or not _boss_matches(id, state):
		return &""
	var completed: Array = state.get("completed_biomes", [])
	if completed.size() != _STARTS.size() - 2:
		return &""
	for candidate: StringName in _STARTS:
		if candidate != id and String(candidate) not in completed:
			return candidate
	return &""


## Contrôle l'ordre enregistré en plus des doublons et des identifiants.
static func valid_final_progress(completed: Variant, current: StringName, state: Dictionary) -> bool:
	if not valid_completed_biomes(completed, current):
		return false
	var path: Array[String] = []
	path.assign(completed)
	if current == FINAL_ID:
		if not final_enabled(state) or path.size() != _STARTS.size():
			return false
	elif current in _STARTS:
		path.append(String(current))
	else:
		return false
	if path.size() >= 2 and path[1] == String(BiomeLayout.PUITS):
		return path[0] == String(BiomeLayout.CRETES) and has_secret_victory(state, CRETES_SECRET_BOSS)
	return true


static func valid_completed_biomes(completed: Variant, current: StringName) -> bool:
	if not completed is Array:
		return false
	var seen: Dictionary = {}
	for id: Variant in completed:
		if not id is String or not _STARTS.has(StringName(id)) or StringName(id) == current or seen.has(id):
			return false
		seen[id] = true
	return true


static func can_travel(from: StringName, to: StringName, run_state: Dictionary,
		experimental: bool = false, public_cretes: bool = true, public_foret: bool = true) -> bool:
	if not destination_available(from, experimental, public_cretes, public_foret) \
			or not destination_available(to, experimental, public_cretes, public_foret, final_enabled(run_state)):
		return false
	for edge: Dictionary in exits_after(from, run_state):
		if edge["to"] == to:
			return true
	return false


static func destination_available(id: StringName, experimental: bool,
		public_cretes: bool = true, public_foret: bool = true, public_final: bool = false) -> bool:
	if id == FINAL_ID:
		return public_final
	if experimental:
		return room_start(id) != &""
	return is_available(id) and (id != BiomeLayout.CRETES or public_cretes) \
		and (id != BiomeLayout.FORET or public_foret)


static func is_available(id: StringName) -> bool:
	var definition: Dictionary = _BIOMES.get(id, {})
	var status: Variant = definition.get("status", &"")
	return status is StringName and status == &"jouable"


## Première salle construite de chaque biome, indépendamment de son ouverture publique.
static func room_start(id: StringName) -> StringName:
	match id:
		&"biome_puits": return BiomeLayout.ENTRY
		&"biome_cretes": return BiomeLayout.CRETES_ENTRY
		&"biome_foret": return BiomeLayout.FORET_ENTRY
		FINAL_ID: return BiomeLayout.FINAL_ROOM
	return &""


static func exit_biome(room: StringName) -> StringName:
	match room:
		BiomeLayout.EXIT: return BiomeLayout.PUITS
		BiomeLayout.CRETES_EXIT: return BiomeLayout.CRETES
		BiomeLayout.FORET_EXIT: return BiomeLayout.FORET
	return &""


static func validate() -> Array[String]:
	var errors := _validate_routes(_EXITS)
	for start: StringName in _STARTS:
		for secret: bool in [false, true]:
			_validate_progress(start, [], secret, errors)
	return errors


static func _validate_progress(id: StringName, completed: Array, secret: bool, errors: Array[String]) -> void:
	var state := {"biome_id": id, "defeated_boss_id": biome(id)["boss_id"],
		FINAL_ACCESS: true, "completed_biomes": completed,
		SECRET_VICTORIES: [CRETES_SECRET_BOSS] if secret else []}
	var exits := exits_after(id, state)
	if id == FINAL_ID:
		if not exits.is_empty():
			errors.append("Le final doit rester terminal")
		return
	if exits.is_empty() or (completed.size() == 2 and (exits.size() != 1 or exits[0]["to"] != FINAL_ID)):
		errors.append("Impasse après %s → %s" % [completed, id])
		return
	for edge: Dictionary in exits:
		var to: StringName = edge["to"]
		if String(to) in completed or to == id or (to == FINAL_ID and completed.size() != 2):
			errors.append("Sortie invalide après %s → %s : %s" % [completed, id, to])
			continue
		var previous := completed.duplicate()
		previous.append(String(id))
		_validate_progress(to, previous, secret, errors)


static func _validate_routes(routes: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var normal_routes: Dictionary = {}
	var all_routes: Dictionary = {}
	for id: StringName in routes:
		if not _BIOMES.has(id):
			errors.append("Source inconnue : %s" % id)
	for id: StringName in _BIOMES:
		var normal: Array[StringName] = []
		var all: Array[StringName] = []
		for edge: Dictionary in routes.get(id, []):
			var to: StringName = edge["to"]
			if not _BIOMES.has(to) or to == id:
				errors.append("Sortie inconnue ou vers soi : %s → %s" % [id, to])
				continue
			match edge["type"]:
				NORMAL:
					if to in normal:
						errors.append("Sortie normale en double : %s → %s" % [id, to])
					else:
						normal.append(to)
				SECRET:
					if edge.get("secret_boss_id", &"") == &"":
						errors.append("Sortie secrète sans boss secret : %s → %s" % [id, to])
				_:
					errors.append("Type de sortie inconnu : %s → %s" % [id, to])
					continue
			all.append(to)
		if id == FINAL_ID:
			if not all.is_empty():
				errors.append("Le boss final doit être terminal")
		elif normal.size() < 2 or normal.size() > 3:
			errors.append("%s doit avoir deux ou trois sorties normales" % id)
		normal_routes[id] = normal
		all_routes[id] = all

	var reachable: Dictionary = _can_reach_final(all_routes)
	var reachable_normally: Dictionary = _can_reach_final(normal_routes)
	for id: StringName in _STARTS:
		if not reachable.has(id):
			errors.append("Final inaccessible depuis le départ %s" % id)
	for id: StringName in _BIOMES:
		if not reachable.has(id):
			errors.append("Aucune issue vers le final depuis %s" % id)
		elif not reachable_normally.has(id):
			errors.append("Un secret remplace un chemin obligatoire depuis %s" % id)
	return errors


## Remonte les arêtes jusqu'à stabilisation, y compris en présence de cycles.
static func _can_reach_final(routes: Dictionary) -> Dictionary:
	var reachable: Dictionary = {FINAL_ID: true}
	var changed: bool = true
	while changed:
		changed = false
		for id: StringName in routes:
			if reachable.has(id):
				continue
			for to: StringName in routes[id]:
				if reachable.has(to):
					reachable[id] = true
					changed = true
					break
	return reachable
