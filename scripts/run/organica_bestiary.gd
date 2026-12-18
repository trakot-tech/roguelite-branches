class_name OrganicaBestiary
extends RefCounted

signal monster_defeated(id: int)
## La mort, le relevage et le repas sont trois changements de devenir distincts.
signal monster_fate_changed(id: int, previous: StringName, current: StringName)
## Monstres d'Organica (lot 8) : identité, stade de mutation et devenir du corps.
## Un monstre mute selon ses propres actions (déclencheur de son espèce), mais
## l'hostilité de la région plafonne son stade. Une mutation n'est jamais perdue.
## Un corps ne sert qu'une fois : relevé par la Faucheuse ou dévoré, jamais les deux.

const ORIGINEL: int = 0
const MUTE: int = 1
const ABOMINATION: int = 2
const STAGE_NAMES: Array[String] = ["Originel", "Muté", "Abomination"]

## Nombre d'actions de son déclencheur pour passer Muté, puis Abomination.
const MUTATE_AT: int = 3
const ABOMINATION_AT: int = 6
const MAX_EVENTS: int = 999
const MAX_MONSTERS: int = 256

const ALIVE: StringName = &"vivant"
const DEAD: StringName = &"mort"
const SERVANT: StringName = &"serviteur"
const EATEN: StringName = &"devore"
const FATES: Array[StringName] = [ALIVE, DEAD, SERVANT, EATEN]

## Les 10 espèces du cahier et leur déclencheur individuel (proposition P).
const SPECIES: Dictionary = {
	&"parasite": {"title": "Parasite rampant", "trigger": &"survie"},
	&"oeil": {"title": "Œil sentinelle", "trigger": &"detection"},
	&"gardien": {"title": "Gardien de chair", "trigger": &"protection"},
	&"sangsue": {"title": "Sangsue abyssale", "trigger": &"vie_drainee"},
	&"anticorps": {"title": "Anticorps", "trigger": &"combat"},
	&"gueule": {"title": "Gueule murale", "trigger": &"proie"},
	&"assimile": {"title": "Assimilé", "trigger": &"technique"},
	&"genitrice": {"title": "Génitrice", "trigger": &"eclosion"},
	&"tisseur": {"title": "Tisseur nerveux", "trigger": &"connexion"},
	&"devoreur": {"title": "Dévoreur cellulaire", "trigger": &"corps"},
}

## Unité des blessures : la part de vie perdue est comptée en millièmes.
const WOUND_SCALE: int = 1000

var _monsters: Dictionary = {}
var _next_id: int = 1
## Blessures des monstres vivants (BUG-07) : numéro -> part de vie perdue, en millièmes (1 à 999).
## En part plutôt qu'en PV : le monstre garde la même blessure s'il mute entre deux visites.
var _wounds: Dictionary = {}


## Stade le plus haut permis par l'hostilité : Originel en Dormance, Muté en
## Irritation, Abomination à partir de l'Agression.
static func stage_cap(hostility: StringName) -> int:
	if hostility == OrganicaHostility.IRRITATION:
		return MUTE
	if hostility == OrganicaHostility.AGRESSION or hostility == OrganicaHostility.AGONIE:
		return ABOMINATION
	return ORIGINEL


## Stade mérité par les actions seules, sans tenir compte de l'hostilité.
static func earned_stage(events: int) -> int:
	if events >= ABOMINATION_AT:
		return ABOMINATION
	if events >= MUTATE_AT:
		return MUTE
	return ORIGINEL


## Ajoute un monstre vivant. Renvoie son identifiant, ou -1 si refusé.
func spawn(species: StringName, room_id: int) -> int:
	if not SPECIES.has(species) or room_id < 0 or _monsters.size() >= MAX_MONSTERS:
		return -1
	var id: int = _next_id
	_next_id += 1
	_monsters[id] = {"species": species, "room": room_id, "events": 0, "stage": ORIGINEL, "fate": ALIVE}
	return id


func has(id: int) -> bool:
	return _monsters.has(id)


func stage(id: int) -> int:
	return int(_monsters[id]["stage"]) if _monsters.has(id) else -1


func species(id: int) -> StringName:
	return _monsters[id]["species"] if _monsters.has(id) else &""


func events(id: int) -> int:
	return int(_monsters[id]["events"]) if _monsters.has(id) else -1


func fate(id: int) -> StringName:
	return _monsters[id]["fate"] if _monsters.has(id) else &""


func room(id: int) -> int:
	return int(_monsters[id]["room"]) if _monsters.has(id) else -1


func count() -> int:
	return _monsters.size()


## Compte des actions du déclencheur de l'espèce, puis applique la mutation
## permise. Renvoie le stade obtenu, ou -1 si le monstre n'agit plus.
func record(id: int, amount: int, hostility: StringName) -> int:
	if not _monsters.has(id) or amount < 0:
		return -1
	var monster: Dictionary = _monsters[id]
	if monster["fate"] != ALIVE:
		return -1
	monster["events"] = mini(MAX_EVENTS, int(monster["events"]) + amount)
	_mutate(monster, hostility)
	return int(monster["stage"])


## Quand l'hostilité monte, chaque monstre vivant atteint le stade qu'il a déjà mérité.
## Renvoie le nombre de monstres qui ont muté.
func refresh(hostility: StringName) -> int:
	var changed: int = 0
	for id: int in _monsters:
		var monster: Dictionary = _monsters[id]
		if monster["fate"] != ALIVE:
			continue
		var before: int = monster["stage"]
		_mutate(monster, hostility)
		if monster["stage"] != before:
			changed += 1
	return changed


func kill(id: int) -> bool:
	if not _monsters.has(id) or _monsters[id]["fate"] != ALIVE:
		return false
	_monsters[id]["fate"] = DEAD
	_wounds.erase(id)
	monster_fate_changed.emit(id, ALIVE, DEAD)
	monster_defeated.emit(id)
	return true


## Garde la blessure d'un monstre vivant qui quitte le jeu (on sort de sa salle).
## Un monstre en pleine forme n'a pas de blessure ; un monstre vivant garde toujours 1 PV.
func set_wound(id: int, hp: int, max_hp: int) -> void:
	if not _monsters.has(id) or _monsters[id]["fate"] != ALIVE or max_hp <= 0:
		return
	var lost: int = clampi(roundi(float(max_hp - hp) * WOUND_SCALE / max_hp), 0, WOUND_SCALE - 1)
	if lost == 0:
		_wounds.erase(id)
	else:
		_wounds[id] = lost


## PV d'un monstre qui revient en jeu, d'après sa blessure gardée (au moins 1).
func wounded_hp(id: int, max_hp: int) -> int:
	var lost: int = int(_wounds.get(id, 0))
	return maxi(1, max_hp - roundi(float(max_hp) * lost / WOUND_SCALE))


## La Faucheuse relève un corps. Le serviteur garde le stade de mutation du monstre.
## Renvoie ce stade, ou -1 si le corps n'est pas disponible.
func raise_servant(id: int) -> int:
	if not _monsters.has(id) or _monsters[id]["fate"] != DEAD:
		return -1
	_monsters[id]["fate"] = SERVANT
	var kept_stage := int(_monsters[id]["stage"])
	monster_fate_changed.emit(id, DEAD, SERVANT)
	return kept_stage


## Un Dévoreur mange un corps : le corps disparaît, et le Dévoreur compte une action.
func devour(eater: int, corpse: int, hostility: StringName) -> bool:
	if eater == corpse or not _monsters.has(eater) or not _monsters.has(corpse):
		return false
	if _monsters[eater]["species"] != &"devoreur" or _monsters[eater]["fate"] != ALIVE:
		return false
	if _monsters[corpse]["fate"] != DEAD:
		return false
	_monsters[corpse]["fate"] = EATEN
	record(eater, 1, hostility)
	monster_fate_changed.emit(corpse, DEAD, EATEN)
	return true


## Un cadavre a été mangé en combat (le repas est compté à part, par l'action du Dévoreur).
func mark_eaten(id: int) -> bool:
	if not _monsters.has(id) or _monsters[id]["fate"] != DEAD:
		return false
	_monsters[id]["fate"] = EATEN
	monster_fate_changed.emit(id, DEAD, EATEN)
	return true


## Les numéros des monstres, sans copier tout le registre.
func ids() -> Array:
	return _monsters.keys()


func to_dict() -> Dictionary:
	return {"next": _next_id, "monsters": _monsters.duplicate(true), "wounds": _wounds.duplicate()}


## Relit une liste sauvegardée ; null si elle est invalide ou hors limites.
static func from_dict(data: Variant, room_count: int) -> OrganicaBestiary:
	if not data is Dictionary:
		return null
	var next: Variant = data.get("next", 1)
	var monsters: Variant = data.get("monsters", {})
	if not next is int or next < 1 or not monsters is Dictionary or monsters.size() > MAX_MONSTERS:
		return null
	var per_room: Dictionary = {}
	var result := OrganicaBestiary.new()
	for key: Variant in monsters:
		var entry: Variant = monsters[key]
		if not key is int or key < 1 or key >= next or not entry is Dictionary or entry.size() != 5:
			return null
		var species: Variant = entry.get("species", null)
		var room_id: Variant = entry.get("room", null)
		var events: Variant = entry.get("events", null)
		var saved_stage: Variant = entry.get("stage", null)
		var saved_fate: Variant = entry.get("fate", null)
		if not species is StringName or not SPECIES.has(species):
			return null
		if not room_id is int or room_id < 0 or room_id >= room_count:
			return null
		if not events is int or events < 0 or events > MAX_EVENTS:
			return null
		# Un stade ne peut pas dépasser ce que les actions ont mérité.
		if not saved_stage is int or saved_stage < ORIGINEL or saved_stage > earned_stage(events):
			return null
		if not saved_fate is StringName or not FATES.has(saved_fate):
			return null
		# Mêmes règles que le tirage : 4 monstres au plus par salle, une seule
		# Génitrice, un seul Tisseur et un seul Dévoreur par salle.
		var here: Array = per_room.get(room_id, [])
		if here.size() >= OrganicaPopulation.ROOM_MAX \
				or (OrganicaPopulation.ONE_PER_ROOM.has(species) and here.has(species)):
			return null
		here.append(species)
		per_room[room_id] = here
		result._monsters[key] = {"species": species, "room": room_id, "events": events,
			"stage": saved_stage, "fate": saved_fate}
	result._next_id = next
	# Blessures : absentes des anciennes sauvegardes. Seulement des monstres vivants, entre 1 et 999.
	var wounds: Variant = data.get("wounds", {})
	if not wounds is Dictionary:
		return null
	for key: Variant in wounds:
		var lost: Variant = wounds[key]
		if not key is int or not result._monsters.has(key) or result._monsters[key]["fate"] != ALIVE \
				or not lost is int or lost < 1 or lost >= WOUND_SCALE:
			return null
		result._wounds[key] = lost
	return result


## Vrai si ce registre vient bien du tirage d'origine `initial` (BUG-03) : mêmes numéros,
## mêmes espèces, mêmes salles, aucun monstre ajouté ni retiré. Seuls le stade, les actions
## et le devenir du corps peuvent avoir changé. (Pas encore de monstre créé en cours de route.)
func matches_origin(initial: OrganicaBestiary) -> bool:
	if initial == null or _next_id != initial._next_id or _monsters.size() != initial._monsters.size():
		return false
	for id: int in initial._monsters:
		if not _monsters.has(id):
			return false
		var mine: Dictionary = _monsters[id]
		var origin: Dictionary = initial._monsters[id]
		if mine["species"] != origin["species"] or int(mine["room"]) != int(origin["room"]):
			return false
	return true


func _mutate(monster: Dictionary, hostility: StringName) -> void:
	var allowed: int = mini(earned_stage(int(monster["events"])), stage_cap(hostility))
	monster["stage"] = maxi(int(monster["stage"]), allowed)
