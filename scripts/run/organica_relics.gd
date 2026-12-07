class_name OrganicaRelics
extends RefCounted
## Reliques d'Organica (lot 14, 1re tranche, récit H-14) : catalogue et sac d'un joueur.
## Cahier V4 §7. 15 reliques, gardées hors de la région pendant la même expédition,
## remises à zéro à la suivante ; le journal du Refuge garde leur découverte pour toujours.
## Trois familles :
## - symbiotiques : sans contrepartie, évolution modérée ;
## - parasitaires : plus fortes, avec une contrepartie ; le joueur doit les accepter ;
## - trophées : gagnées par une issue des boss (Cœur parasitaire, Ver primordial, sortie C).
## Six reliques sont vivantes : Dormante, puis Mutée, puis Transcendée, selon ce que fait le joueur.
## Toutes les valeurs sont [T] à tester. Elles restent sous des plafonds pour éviter les excès.

const SYMBIOTIC: StringName = &"symbiotique"
const PARASITIC: StringName = &"parasitaire"
const TROPHY: StringName = &"trophee"

const DORMANT: int = 0
const MUTATED: int = 1
const TRANSCENDED: int = 2
const STAGE_NAMES: Array[String] = ["Dormante", "Mutée", "Transcendée"]

## Une rencontre ne peut faire avancer une relique que d'un quart du palier visé :
## frapper longtemps un ennemi inoffensif ne la fait pas évoluer.
const PER_ENCOUNTER_SHARE: float = 0.25

## Plafonds de tous les bonus d'Organica réunis (fractions signées).
const CAPS: Dictionary = {
	&"max_hp": 0.25, &"power": 0.20, &"cooldowns": -0.15, &"damage_taken": -0.15,
	&"boss_damage": 0.30, &"lifesteal": 0.04, &"contact_damage": 6.0, &"acid_damage": 4.0,
	&"knockback_taken": -0.40, &"healing": -0.20,
}

## stat : bonus par stade (une seule valeur si la relique n'évolue pas).
## condition / steps : ce qui la fait évoluer, et les seuils pour Mutée puis Transcendée.
const CATALOG: Dictionary = {
	&"coeur_secondaire": {"name": "Cœur secondaire", "family": SYMBIOTIC,
		"bonuses": [{&"max_hp": 0.15}]},
	&"fibre_musculaire": {"name": "Fibre musculaire", "family": SYMBIOTIC,
		"bonuses": [{&"power": 0.08}, {&"power": 0.10}, {&"power": 0.12}],
		"condition": &"degats_infliges", "steps": [600, 1800]},
	&"ganglion_nerveux": {"name": "Ganglion nerveux", "family": SYMBIOTIC,
		"bonuses": [{&"cooldowns": -0.06}, {&"cooldowns": -0.08}, {&"cooldowns": -0.10}],
		"condition": &"techniques", "steps": [20, 60]},
	&"glande_corrosive": {"name": "Glande corrosive", "family": PARASITIC,
		"bonuses": [{&"acid_damage": 3.0, &"max_hp": -0.10}]},
	&"carapace_vivante": {"name": "Carapace vivante", "family": SYMBIOTIC,
		"bonuses": [{&"damage_taken": -0.06}, {&"damage_taken": -0.08}, {&"damage_taken": -0.10}],
		"condition": &"degats_encaisses", "steps": [150, 450]},
	&"sangsue_symbiotique": {"name": "Sangsue symbiotique", "family": SYMBIOTIC,
		"bonuses": [{&"lifesteal": 0.02}, {&"lifesteal": 0.03}, {&"lifesteal": 0.04}],
		"condition": &"vie_absorbee", "steps": [60, 180]},
	&"oeil_sentinelle": {"name": "Œil sentinelle", "family": SYMBIOTIC,
		"bonuses": [{&"reveal_hidden": 1.0}]},
	&"cellule_mutante": {"name": "Cellule mutante", "family": SYMBIOTIC,
		"bonuses": [{&"power": 0.03}, {&"power": 0.05}, {&"power": 0.05, &"max_hp": 0.05}],
		"condition": &"coeurs_detruits", "steps": [1, 3]},
	&"croc_ancestral": {"name": "Croc ancestral", "family": PARASITIC,
		"bonuses": [{&"boss_damage": 0.25, &"healing": -0.20}]},
	&"vertebre_titanesque": {"name": "Vertèbre titanesque", "family": SYMBIOTIC,
		"bonuses": [{&"knockback_taken": -0.30}]},
	&"epine_parasitaire": {"name": "Épine parasitaire", "family": PARASITIC,
		"bonuses": [{&"contact_damage": 4.0, &"damage_taken": 0.08}]},
	&"essence_primordiale": {"name": "Essence primordiale", "family": SYMBIOTIC,
		"bonuses": [{}]},
	&"dernier_battement": {"name": "Le Dernier Battement", "family": TROPHY, "source": &"coeur_parasitaire",
		"bonuses": [{&"last_stand": 1.0}]},
	&"instinct_primordial": {"name": "L'Instinct primordial", "family": TROPHY, "source": &"ver_primordial",
		"bonuses": [{&"chain_damage": 0.03}, {&"chain_damage": 0.04}, {&"chain_damage": 0.05}],
		"condition": &"ennemis_puissants", "steps": [3, 8]},
	&"paradoxe_organique": {"name": "Le Paradoxe organique", "family": TROPHY, "source": &"sortie_c",
		"bonuses": [{&"rift_chance": 0.10}]},
}
## L'Essence renforce les autres reliques d'Organica de 25 % (toujours sous les plafonds).
const ESSENCE_BOOST: float = 1.25

## Reliques portées : id -> {"stage": int, "progress": int}.
var carried: Dictionary = {}
## Progrès déjà compté par rencontre, pour le plafond par rencontre : "relique|rencontre" -> int.
var _per_encounter: Dictionary = {}
## Le Dernier Battement a-t-il déjà servi dans cette région ?
var last_stand_used: bool = false


## Ajoute une relique. Une parasitaire exige l'accord du joueur ; un trophée, l'issue qui le donne.
func add(id: StringName, accept_parasite: bool = false, source: StringName = &"") -> bool:
	if not CATALOG.has(id) or carried.has(id):
		return false
	var entry: Dictionary = CATALOG[id]
	if entry["family"] == PARASITIC and not accept_parasite:
		return false
	if entry["family"] == TROPHY and entry.get("source", &"") != source:
		return false
	carried[id] = {"stage": DORMANT, "progress": 0}
	return true


func stage(id: StringName) -> int:
	return int(carried[id]["stage"]) if carried.has(id) else -1


## Compte une action pour les reliques vivantes qui y réagissent. Renvoie les reliques qui ont évolué.
func record(condition: StringName, amount: int, encounter: String) -> Array[StringName]:
	var evolved: Array[StringName] = []
	if amount <= 0 or encounter.is_empty():
		return evolved
	for id: StringName in carried:
		var entry: Dictionary = CATALOG[id]
		if entry.get("condition", &"") != condition:
			continue
		var held: Dictionary = carried[id]
		var steps: Array = entry["steps"]
		if int(held["stage"]) >= steps.size():
			continue
		var goal: int = int(steps[int(held["stage"])])
		var key: String = "%s|%s" % [id, encounter]
		var room: int = maxi(1, int(ceil(goal * PER_ENCOUNTER_SHARE))) - int(_per_encounter.get(key, 0))
		var gained: int = clampi(amount, 0, maxi(0, room))
		if gained == 0:
			continue
		_per_encounter[key] = int(_per_encounter.get(key, 0)) + gained
		held["progress"] = int(held["progress"]) + gained
		if int(held["progress"]) >= goal:
			held["stage"] = int(held["stage"]) + 1
			evolved.append(id)
	return evolved


## Bonus réunis de toutes les reliques portées, sous les plafonds.
func bonuses() -> Dictionary:
	var boost: float = ESSENCE_BOOST if carried.has(&"essence_primordiale") else 1.0
	var total: Dictionary = {}
	for id: StringName in carried:
		var steps: Array = CATALOG[id]["bonuses"]
		var values: Dictionary = steps[mini(stage(id), steps.size() - 1)]
		for stat: StringName in values:
			var value: float = float(values[stat])
			# L'Essence renforce les avantages, jamais les contreparties.
			if _is_advantage(stat, value):
				value *= boost
			total[stat] = float(total.get(stat, 0.0)) + value
	for stat: StringName in total:
		if CAPS.has(stat):
			var cap: float = CAPS[stat]
			total[stat] = minf(total[stat], cap) if cap > 0.0 else maxf(total[stat], cap)
	return total


static func _is_advantage(stat: StringName, value: float) -> bool:
	var lower_is_better: bool = stat in [&"cooldowns", &"damage_taken", &"knockback_taken"]
	return value < 0.0 if lower_is_better else value > 0.0


## Le Dernier Battement : une fois par région, un coup fatal laisse 1 PV. Renvoie vrai s'il sauve.
func try_last_stand() -> bool:
	if not carried.has(&"dernier_battement") or last_stand_used:
		return false
	last_stand_used = true
	return true


## Nouvelle région : le Dernier Battement peut resservir. Les reliques et leur stade restent.
func enter_region() -> void:
	last_stand_used = false
	_per_encounter.clear()


## Ajoute au journal permanent les reliques découvertes ; renvoie les nouvelles.
static func discover(journal: Array, found: Array) -> Array[StringName]:
	var added: Array[StringName] = []
	for id: Variant in found:
		if id is StringName and CATALOG.has(id) and not journal.has(id):
			journal.append(id)
			added.append(id)
	return added


func to_dict() -> Dictionary:
	return {"carried": carried.duplicate(true), "last_stand": last_stand_used}


static func from_dict(data: Variant) -> OrganicaRelics:
	if not data is Dictionary or not data.get("carried") is Dictionary or not data.get("last_stand") is bool:
		return null
	var bag := OrganicaRelics.new()
	for id: Variant in data["carried"]:
		var held: Variant = data["carried"][id]
		if not id is StringName or not CATALOG.has(id) or not held is Dictionary or held.size() != 2:
			return null
		var saved_stage: Variant = held.get("stage")
		var progress: Variant = held.get("progress")
		var steps: Array = CATALOG[id].get("steps", [])
		if not saved_stage is int or saved_stage < 0 or saved_stage > steps.size():
			return null
		if not progress is int or progress < 0 or (saved_stage > 0 and progress < int(steps[saved_stage - 1])):
			return null
		bag.carried[id] = {"stage": saved_stage, "progress": progress}
	bag.last_stand_used = data["last_stand"]
	return bag
