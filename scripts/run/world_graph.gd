class_name WorldGraph
extends RefCounted
## Destinations logiques de la V4, indépendantes de la génération des secteurs.

const FINAL_ID: StringName = &"boss_final"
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
	FINAL_ID: {"title": "Boss final", "boss_id": FINAL_ID, "status": &"a_venir"},
}
# Connexions provisoires. Une arête secrète exige un secret_boss_id.
const _EXITS: Dictionary = {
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


static func biome(id: StringName) -> Dictionary:
	var definition: Dictionary = _BIOMES.get(id, {})
	return definition.duplicate(true)


## Les routes normales sont connues d'emblée. Un secret appartient à cette expédition.
static func visible_routes(id: StringName, run_state: Dictionary) -> Array[Dictionary]:
	var routes: Array[Dictionary] = []
	for edge: Dictionary in _EXITS.get(id, []):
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
	var definition := biome(id)
	var current: Variant = run_state.get("biome_id", "")
	var defeated: Variant = run_state.get("defeated_boss_id", "")
	var completed: Variant = run_state.get("completed_biomes", [])
	if definition.is_empty() or not (current is String or current is StringName) \
			or StringName(current) != id or not (defeated is String or defeated is StringName) \
			or StringName(defeated) != definition["boss_id"] or not valid_completed_biomes(completed, id):
		return exits
	for edge: Dictionary in visible_routes(id, run_state):
		if String(edge["to"]) not in completed:
			exits.append(edge)
	return exits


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
			or not destination_available(to, experimental, public_cretes, public_foret):
		return false
	for edge: Dictionary in exits_after(from, run_state):
		if edge["to"] == to:
			return true
	return false


static func destination_available(id: StringName, experimental: bool,
		public_cretes: bool = true, public_foret: bool = true) -> bool:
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
	return &""


static func exit_biome(room: StringName) -> StringName:
	match room:
		BiomeLayout.EXIT: return BiomeLayout.PUITS
		BiomeLayout.CRETES_EXIT: return BiomeLayout.CRETES
		BiomeLayout.FORET_EXIT: return BiomeLayout.FORET
	return &""


static func validate() -> Array[String]:
	return _validate_routes(_EXITS)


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
