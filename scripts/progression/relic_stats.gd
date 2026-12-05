class_name RelicStats
extends RefCounted
## Catalogue V4 proposé [D]. Les valeurs [T] sont des fractions signées, comme dans HeroStats.

## Plafonds propres aux reliques, avant le futur cumul avec les autres sources de bonus.
const CAPS: Dictionary = {
	&"power": 0.12, &"attack_speed": 0.12, &"cooldowns": -0.12,
	&"dodge_reach": 0.18, &"guard_cd": -0.12, &"shield_time": 0.20,
}

const ALL: Array[Dictionary] = [
	{"id": &"eclat_de_silex", "name": "Éclat de silex", "desc": "Dégâts +4 %.",
		"hero": &"", "bonuses": {&"power": 0.04}},
	{"id": &"anneau_de_frappe", "name": "Anneau de frappe", "desc": "Délai entre attaques de base −4 %.",
		"hero": &"", "bonuses": {&"attack_speed": 0.04}},
	{"id": &"sablier_de_poche", "name": "Sablier de poche", "desc": "Temps de recharge des techniques −4 %.",
		"hero": &"", "bonuses": {&"cooldowns": -0.04}},
	{"id": &"cordon_de_marche", "name": "Cordon de marche", "desc": "Portée d’esquive +6 %.",
		"hero": &"", "bonuses": {&"dodge_reach": 0.06}},
	{"id": &"boucle_de_garde", "name": "Boucle de garde", "desc": "Facteur de recharge de la garde réduit de 5 points.",
		"hero": &"", "bonuses": {&"guard_cd": -0.05}},
	{"id": &"ficelle_tressee", "name": "Ficelle tressée", "desc": "Dégâts +3 %, portée d’esquive +3 %.",
		"hero": &"", "bonuses": {&"power": 0.03, &"dodge_reach": 0.03}},
	{"id": &"rondelle_de_cuivre", "name": "Rondelle de cuivre", "desc": "Délai entre attaques de base −3 %, temps de recharge des techniques −2 %.",
		"hero": &"", "bonuses": {&"attack_speed": 0.03, &"cooldowns": -0.02}},
	{"id": &"soie_de_fourreau", "name": "Soie de fourreau", "desc": "Délai entre attaques de base −5 %.",
		"hero": &"sabreur", "bonuses": {&"attack_speed": 0.05}},
	{"id": &"pierre_de_garde", "name": "Pierre de garde", "desc": "Facteur de recharge de la garde réduit de 6 points.",
		"hero": &"sabreur", "bonuses": {&"guard_cd": -0.06}},
	{"id": &"verre_de_voile", "name": "Verre de voile", "desc": "Durée du bouclier +12 %.",
		"hero": &"mage", "bonuses": {&"shield_time": 0.12}},
	{"id": &"clef_du_geolier", "name": "Clef du Geôlier", "desc": "Temps de recharge des techniques −6 %.",
		"hero": &"", "boss_id": &"boss_geolier", "bonuses": {&"cooldowns": -0.06}},
	{"id": &"fragment_de_couronne", "name": "Fragment de couronne", "desc": "Dégâts +6 %.",
		"hero": &"", "boss_id": &"boss_souverain", "bonuses": {&"power": 0.06}},
	{"id": &"racine_de_l_esprit", "name": "Racine de l’Esprit", "desc": "Portée d’esquive +8 %.",
		"hero": &"", "boss_id": &"boss_esprit", "bonuses": {&"dodge_reach": 0.08}},
]

const REQUIRED_FIELDS: Array[String] = ["id", "name", "desc", "hero", "bonuses"]


static func definition(id: StringName) -> Dictionary:
	for entry: Dictionary in ALL:
		if entry["id"] == id:
			return entry.duplicate(true)
	return {}


## L'appelant fournit les reliques équipées et utilisables par son héros. Chaque occurrence compte.
## Les entrées invalides ou inconnues sont ignorées ici. RelicMigration les signale à la lecture.
static func totals(ids: Variant) -> Dictionary:
	var result: Dictionary = {}
	for stat: StringName in CAPS:
		result[stat] = 0.0
	if not ids is Array:
		return result
	for raw_id: Variant in ids:
		if not (raw_id is String or raw_id is StringName):
			continue
		var entry: Dictionary = definition(StringName(raw_id))
		var bonuses: Dictionary = entry.get("bonuses", {})
		for stat: StringName in bonuses:
			result[stat] += bonuses[stat]
	for stat: StringName in CAPS:
		var cap: float = CAPS[stat]
		result[stat] = clampf(result[stat], minf(cap, 0.0), maxf(cap, 0.0))
	return result


## Renvoie les erreurs du catalogue. Un tableau vide signifie que les données sont valides.
static func validate(catalog: Variant = ALL) -> Array[String]:
	var errors: Array[String] = []
	if not catalog is Array or catalog.is_empty():
		errors.append("Le catalogue doit être un tableau non vide.")
		return errors
	var ids: Dictionary = {}
	var boss_ids: Array[StringName] = []
	for biome_id: StringName in WorldGraph.starts():
		boss_ids.append(WorldGraph.biome(biome_id)["boss_id"])
	for index: int in range(catalog.size()):
		var entry: Variant = catalog[index]
		if not entry is Dictionary:
			errors.append("Entrée %d : fiche invalide." % index)
			continue
		for field: Variant in entry:
			if not REQUIRED_FIELDS.has(field) and field != "boss_id":
				errors.append("Entrée %d : champ inattendu." % index)
		var id: Variant = entry.get("id")
		if not id is StringName or id == &"" or ids.has(id):
			errors.append("Entrée %d : identifiant invalide ou en double." % index)
		else:
			ids[id] = true
		for field: String in ["name", "desc"]:
			var label: Variant = entry.get(field)
			if not label is String or label.strip_edges().is_empty():
				errors.append("Entrée %d : texte manquant (%s)." % [index, field])
		var hero: Variant = entry.get("hero")
		if not hero is StringName or (hero != &"" and not ProgressDefs.WEAPON_NAMES.has(hero)):
			errors.append("Entrée %d : héros inconnu." % index)
		if entry.has("boss_id"):
			var boss_id: Variant = entry["boss_id"]
			if not boss_id is StringName or not boss_ids.has(boss_id):
				errors.append("Entrée %d : boss de biome inconnu." % index)
		var bonuses: Variant = entry.get("bonuses")
		if not bonuses is Dictionary or bonuses.is_empty():
			errors.append("Entrée %d : bonus manquants ou invalides." % index)
			continue
		for stat: Variant in bonuses:
			if not CAPS.has(stat) or not HeroStats.CAPS.has(stat):
				errors.append("Entrée %d : statistique inconnue." % index)
				continue
			var value: Variant = bonuses[stat]
			var cap: float = CAPS[stat]
			if not (value is float or value is int) or not is_finite(float(value)) \
					or value == 0.0 or value * cap < 0.0 or absf(float(value)) > absf(cap):
				errors.append("Entrée %d : valeur de bonus invalide." % index)
	return errors
