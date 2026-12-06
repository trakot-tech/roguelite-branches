class_name OrganicaHostility
extends RefCounted
## Hostilité d'Organica, déduite du nombre de cœurs détruits (cahier §3).
## Seuils historiques 0–24 %, 25–49 %, 50–74 %, 75 % et plus ; l'Agonie est
## prioritaire dès qu'il ne reste qu'un cœur. Aucun chiffre n'est montré au joueur.

const DORMANCE: StringName = &"dormance"
const IRRITATION: StringName = &"irritation"
const AGRESSION: StringName = &"agression"
const AGONIE: StringName = &"agonie"
const LEVELS: Array[StringName] = [DORMANCE, IRRITATION, AGRESSION, AGONIE]

## Multiplicateurs proposés (B du cahier, non confirmés) : x = PV, y = dégâts.
## Ils ne se cumulent pas : chaque niveau remplace le précédent.
const MONSTER_SCALE: Dictionary = {
	DORMANCE: Vector2(1.00, 1.00), IRRITATION: Vector2(1.10, 1.05),
	AGRESSION: Vector2(1.25, 1.15), AGONIE: Vector2(1.45, 1.30),
}
const HEART_SCALE: Dictionary = {
	DORMANCE: Vector2(1.00, 1.00), IRRITATION: Vector2(1.10, 1.05),
	AGRESSION: Vector2(1.25, 1.15), AGONIE: Vector2(1.40, 1.25),
}
const CUES: Dictionary = {
	DORMANCE: "Organica respire lentement.",
	IRRITATION: "Les artères d’Organica s’allument.",
	AGRESSION: "Organica se raidit : les os percent la chair.",
	AGONIE: "Organica agonise. Il ne reste qu’un cœur.",
}


## Niveau pour `total` cœurs dont `destroyed` sont détruits. Quand tous sont
## détruits, l'Agonie reste en place jusqu'au combat final.
static func level(total: int, destroyed: int) -> StringName:
	if total <= 0:
		return DORMANCE
	var count: int = clampi(destroyed, 0, total)
	if total - count <= 1:
		return AGONIE
	var percent: int = int(floor(100.0 * float(count) / float(total)))
	if percent >= 75:
		return AGONIE
	if percent >= 50:
		return AGRESSION
	if percent >= 25:
		return IRRITATION
	return DORMANCE


static func rank(value: StringName) -> int:
	return LEVELS.find(value)


static func monster_scale(value: StringName) -> Vector2:
	return MONSTER_SCALE.get(value, Vector2.ONE)


static func heart_scale(value: StringName) -> Vector2:
	return HEART_SCALE.get(value, Vector2.ONE)


## Texte d'ambiance quand le niveau monte ; vide s'il ne change pas.
static func cue(before: StringName, after: StringName) -> String:
	if rank(after) <= rank(before):
		return ""
	return CUES.get(after, "")
