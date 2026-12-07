class_name OrganicaWorm
extends RefCounted
## Ver originel d'Organica (lot 11, 1re tranche) : ses règles, sans le combat lui-même.
## Cahier V4 §5. Présent une expédition sur deux. Absent ou endormi, il ne se manifeste
## d'aucune façon : seul un coup volontaire d'un joueur le réveille. On l'affronte 2, 3 ou
## 4 fois selon le nombre de cœurs ; il se retire à chaque seuil de vie. Ses PV et ses
## blessures restent d'un combat à l'autre, sans régénération. À 0 PV avant le Cœur
## primordial, il fuit et ouvre la brèche B ; il ne revient jamais.

const ABSENT: StringName = &"absent"
const DORMANT: StringName = &"endormi"
const AWAKE: StringName = &"eveille"
const FIGHTING: StringName = &"combat"
const FLED: StringName = &"enfui"
const DEAD: StringName = &"mort"
const STATES: Array[StringName] = [ABSENT, DORMANT, AWAKE, FIGHTING, FLED, DEAD]

## [D] PV du Ver, dans les bornes des boss.
const MAX_HP: int = 1500
const SALT: int = 0x7E57
## Seuils de retraite (part des PV max), cahier : 50/0, 67/33/0, 75/50/25/0.
const RETREATS: Dictionary = {
	3: [0.5, 0.0],
	4: [0.67, 0.33, 0.0],
	5: [0.75, 0.5, 0.25, 0.0],
}
## Cinq parties destructibles (cahier §5) : PV propres, effet une fois détruite, matériau.
## [D] Chaque partie a 10 % des PV du Ver ; un coup sur une partie blesse aussi le Ver.
const PART_SHARE: float = 0.10
const PARTS: Dictionary = {
	&"carapace": {"effect": "+20 % de dégâts sur la zone exposée", "material": &"os_primordial"},
	&"machoire": {"effect": "-30 % de dégâts de morsure", "material": &"croc_ancestral"},
	&"queue": {"effect": "-40 % de portée du balayage", "material": &"vertebre_titanesque"},
	&"pointes": {"effect": "-50 % de projectiles", "material": &"epine_parasitaire"},
	&"yeux": {"effect": "précision et traque réduites", "material": &"oeil_origine"},
}

var state: StringName = ABSENT
var hp: int = MAX_HP
var heart_total: int = 3
## Combats terminés (par retraite, fuite ou mort).
var fights_done: int = 0
var part_hp: Dictionary = {}
## Matériaux déjà donnés (une fois par expédition, même si le Ver fuit).
var materials: Array[StringName] = []
var breach_open: bool = false


## Prépare le Ver d'une expédition. Présent une fois sur deux, selon la graine.
static func create(run_seed: int, hearts: int) -> OrganicaWorm:
	if not RETREATS.has(hearts):
		return null
	var worm := OrganicaWorm.new()
	worm.heart_total = hearts
	worm.state = DORMANT if is_present(run_seed) else ABSENT
	for part: StringName in PARTS:
		worm.part_hp[part] = part_max_hp()
	return worm


static func is_present(run_seed: int) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed ^ SALT
	return rng.randf() < 0.5


static func part_max_hp() -> int:
	return int(round(MAX_HP * PART_SHARE))


## Nombre de combats prévus : 2, 3 ou 4 pour 3, 4 ou 5 cœurs.
func fight_total() -> int:
	return RETREATS[heart_total].size()


## Seuil de PV où le combat en cours s'arrête.
func retreat_hp() -> int:
	var thresholds: Array = RETREATS[heart_total]
	return int(round(MAX_HP * float(thresholds[mini(fights_done, thresholds.size() - 1)])))


## Seul un coup volontaire d'un joueur réveille le Ver endormi. Renvoie vrai s'il s'éveille.
func wake(by_player_hit: bool) -> bool:
	if state != DORMANT or not by_player_hit:
		return false
	state = AWAKE
	return true


## Le Ver éveillé engage un combat.
func engage() -> bool:
	if state != AWAKE:
		return false
	state = FIGHTING
	return true


## Dégâts pendant un combat, éventuellement sur une partie. Renvoie ce qui s'est passé :
## &"" (rien de spécial), &"retraite", &"fuite" ou &"mort".
func take_damage(amount: int, part: StringName = &"", primordial_summoned: bool = false) -> StringName:
	if state != FIGHTING or amount <= 0:
		return &""
	if PARTS.has(part) and int(part_hp[part]) > 0:
		part_hp[part] = maxi(0, int(part_hp[part]) - amount)
		if int(part_hp[part]) == 0 and not materials.has(PARTS[part]["material"]):
			materials.append(PARTS[part]["material"])
	hp = maxi(0, hp - amount)
	if hp > retreat_hp():
		return &""
	fights_done += 1
	if hp > 0:
		state = AWAKE
		return &"retraite"
	if primordial_summoned:
		state = DEAD
		return &"mort"
	# Vaincu avant le Cœur : il fuit, la brèche B s'ouvre, il ne revient pas.
	state = FLED
	breach_open = true
	return &"fuite"


func part_broken(part: StringName) -> bool:
	return part_hp.has(part) and int(part_hp[part]) == 0


func to_dict() -> Dictionary:
	return {"state": state, "hp": hp, "hearts": heart_total, "fights": fights_done,
		"parts": part_hp.duplicate(), "materials": materials.duplicate(), "breach": breach_open}


## Relit un Ver sauvegardé ; null si les valeurs sont impossibles.
static func from_dict(data: Variant) -> OrganicaWorm:
	if not data is Dictionary or data.size() != 7:
		return null
	var hearts: Variant = data.get("hearts")
	var saved_state: Variant = data.get("state")
	var saved_hp: Variant = data.get("hp")
	var fights: Variant = data.get("fights")
	var parts: Variant = data.get("parts")
	var saved_materials: Variant = data.get("materials")
	var breach: Variant = data.get("breach")
	if not hearts is int or not RETREATS.has(hearts) or not saved_state is StringName or not STATES.has(saved_state):
		return null
	if not saved_hp is int or saved_hp < 0 or saved_hp > MAX_HP or not breach is bool:
		return null
	if not fights is int or fights < 0 or fights > RETREATS[hearts].size():
		return null
	if not parts is Dictionary or parts.size() != PARTS.size() or not saved_materials is Array:
		return null
	var worm := OrganicaWorm.new()
	worm.heart_total = hearts
	for part: StringName in PARTS:
		var value: Variant = parts.get(part)
		if not value is int or value < 0 or value > part_max_hp():
			return null
		worm.part_hp[part] = value
	for material: Variant in saved_materials:
		if not material is StringName or worm.materials.has(material) or not _is_material(material):
			return null
		worm.materials.append(material)
	# Cohérence : la brèche suit la fuite ; un Ver absent ou endormi n'a jamais été touché.
	if breach != (saved_state == FLED):
		return null
	if (saved_state == ABSENT or saved_state == DORMANT) and (saved_hp != MAX_HP or fights != 0):
		return null
	worm.state = saved_state
	worm.hp = saved_hp
	worm.fights_done = fights
	worm.breach_open = breach
	return worm


static func _is_material(material: StringName) -> bool:
	for part: StringName in PARTS:
		if PARTS[part]["material"] == material:
			return true
	return false
