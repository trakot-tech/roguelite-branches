class_name WorldGraph
extends RefCounted
## Destinations logiques de la V4, indépendantes de la génération des secteurs.

const FINAL_ID: StringName = &"boss_final"
const NORMAL: StringName = &"normal"
const SECRET: StringName = &"secret"

const _STARTS: Array[StringName] = [&"biome_puits", &"biome_cretes", &"biome_foret"]
const _BIOMES: Dictionary = {
	&"biome_puits": {
		"title": "Les Puits oubliés", "boss_id": &"boss_geolier",
		"status": &"jouable", "mini_boss_id": &"mini_boss_puits",
	},
	&"biome_cretes": {
		"title": "Les Crêtes brisées", "boss_id": &"boss_souverain",
		"status": &"a_venir", "mini_boss_id": &"mini_boss_cretes",
	},
	&"biome_foret": {
		"title": "La Forêt engloutie", "boss_id": &"boss_esprit",
		"status": &"a_venir", "mini_boss_id": &"mini_boss_foret",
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


## Le contexte de l'expédition indique le biome courant et son boss vaincu.
## Les sorties à venir restent visibles. can_travel vérifie aussi la disponibilité.
static func exits_after(id: StringName, run_state: Dictionary) -> Array[Dictionary]:
	var exits: Array[Dictionary] = []
	var definition: Dictionary = _BIOMES.get(id, {})
	if definition.is_empty() or run_state.get("biome_id") != id:
		return exits
	if run_state.get("defeated_boss_id") != definition["boss_id"]:
		return exits
	var secret_bosses: Variant = run_state.get("defeated_secret_bosses", [])
	for edge: Dictionary in _EXITS.get(id, []):
		if edge["type"] == NORMAL:
			exits.append(edge.duplicate(true))
		elif edge["type"] == SECRET and secret_bosses is Array:
			if secret_bosses.has(edge["secret_boss_id"]):
				exits.append(edge.duplicate(true))
	return exits


static func can_travel(from: StringName, to: StringName, run_state: Dictionary) -> bool:
	if not is_available(from) or not is_available(to):
		return false
	for edge: Dictionary in exits_after(from, run_state):
		if edge["to"] == to:
			return true
	return false


static func is_available(id: StringName) -> bool:
	var definition: Dictionary = _BIOMES.get(id, {})
	return definition.get("status") == &"jouable"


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
