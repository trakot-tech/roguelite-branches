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
## Biomes sans boss : ils n'exigent aucune victoire ni pour en sortir ni pour la Retenue.
## Les Puits « Cloisons » (17/12) n'ont pas encore de boss : le Geôlier n'est plus une condition du parcours.
## Quand un boss des Puits existera, il suffira de retirer le biome de cette liste.
const BOSSLESS: Array[StringName] = [&"biome_puits"]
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
	# Aucun passage direct Puits → Retenue (décision du 17/12) : on sort des Puits par la corde vers la Forêt.
	&"biome_puits": [
		{"to": &"biome_cretes", "type": NORMAL},
		{"to": &"biome_foret", "type": NORMAL},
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
	var completed: Variant = run_state.get("completed_biomes", [])
	for edge: Dictionary in _EXITS.get(id, []):
		if edge["to"] == FINAL_ID:
			if enabled and not _all_bosses_at_exit(id, run_state):
				continue
		elif not _leads_somewhere(edge["to"], id, completed):
			continue  # impasse : ne jamais proposer un biome dont on ne pourrait plus repartir
		if edge["type"] == NORMAL or has_secret_victory(run_state, edge["secret_boss_id"]):
			routes.append(edge.duplicate(true))
	# Expédition reprise dans l'ancien plan des Puits (avant les Cloisons) : l'ancienne sortie vers la Retenue reste,
	# sinon Crêtes et Forêt déjà faites ne laisseraient aucune issue après le Geôlier.
	if id == &"biome_puits" and String(run_state.get("biome", "")) == String(BiomeLayout.PUITS) \
			and not run_state.has("cloisons_version") and enabled and _all_bosses_at_exit(id, run_state):
		var has_final := false
		for edge: Dictionary in routes:
			has_final = has_final or edge["to"] == FINAL_ID
		if not has_final:
			routes.append({"to": FINAL_ID, "type": NORMAL})
	return routes


## Vrai si le biome `to` offre encore une sortie utile (la Retenue, ou un biome ni courant ni déjà fait).
static func _leads_somewhere(to: StringName, from_id: StringName, completed: Variant) -> bool:
	var done: Array = completed if completed is Array else []
	for edge: Dictionary in _EXITS.get(to, []):
		var next: StringName = edge["to"]
		if next == FINAL_ID:
			return true
		if next != from_id and String(next) not in done and edge["type"] == NORMAL:
			return true
	return false


static func has_boss(id: StringName) -> bool:
	return id in _STARTS and id not in BOSSLESS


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
		and (not has_boss(id) or ((defeated is String or defeated is StringName) and StringName(defeated) == boss)) \
		and valid_completed_biomes(completed, id) \
		and (not final_enabled(state) or valid_final_progress(completed, id, state))


## Tous les autres biomes À BOSS sont faits (les biomes sans boss ne comptent pas).
static func _all_bosses_at_exit(id: StringName, state: Dictionary) -> bool:
	if not _boss_matches(id, state):
		return false
	var completed: Array = state.get("completed_biomes", [])
	return _covers_bosses(completed, id)


static func _covers_bosses(completed: Array, current: StringName) -> bool:
	for candidate: StringName in _STARTS:
		if candidate != current and has_boss(candidate) and String(candidate) not in completed:
			return false
	return true


## Le dernier biome à boss qui manque (jamais un biome sans boss), ou &"" s'il en manque zéro ou plusieurs.
static func missing_after_boss(id: StringName, state: Dictionary) -> StringName:
	if not final_enabled(state) or not _boss_matches(id, state):
		return &""
	var completed: Array = state.get("completed_biomes", [])
	var missing: Array[StringName] = []
	for candidate: StringName in _STARTS:
		if candidate != id and has_boss(candidate) and String(candidate) not in completed:
			missing.append(candidate)
	return missing[0] if missing.size() == 1 else &""


## Contrôle l'ordre enregistré en plus des doublons et des identifiants.
static func valid_final_progress(completed: Variant, current: StringName, state: Dictionary) -> bool:
	if not valid_completed_biomes(completed, current):
		return false
	var path: Array[String] = []
	path.assign(completed)
	if current == FINAL_ID:
		if not final_enabled(state) or not _covers_bosses(path, FINAL_ID):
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


## Salle d'arrivée du parcours RÉEL : les Puits démarrent dans la carte unique « Cloisons » (entrée « chute »).
## `room_start` reste la première salle du plan historique des Puits (anciennes reprises, tests et robots).
static func route_start(id: StringName, cloisons: bool = true) -> StringName:
	if id == BiomeLayout.PUITS and cloisons:
		return PuitsCloisons.ID
	return room_start(id)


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
	var ready: bool = _covers_bosses(completed, id)
	var final_open: bool = false
	for edge: Dictionary in exits:
		final_open = final_open or edge["to"] == FINAL_ID
	if exits.is_empty() or final_open != ready:
		errors.append("Impasse ou Retenue mal ouverte après %s → %s" % [completed, id])
		return
	for edge: Dictionary in exits:
		var to: StringName = edge["to"]
		if String(to) in completed or to == id or (to == FINAL_ID and not ready):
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
