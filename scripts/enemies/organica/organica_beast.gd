class_name OrganicaBeast
extends Beast
## Base des monstres d'Organica (lot 9). Le stade de mutation (lot 8) et
## l'hostilité sont fixés avant l'entrée dans la scène.

## Bonus de PV par stade : Originel +0 %, Muté +25 %, Abomination +50 %.
const STAGE_HP: Array[float] = [1.0, 1.25, 1.5]

var monster_id: int = -1
var stage: int = OrganicaBestiary.ORIGINEL
var hostility: StringName = OrganicaHostility.DORMANCE


## À appeler avant add_child. Refuse un stade ou un niveau inconnu.
func configure(new_stage: int, level: StringName, id: int = -1) -> bool:
	if new_stage < OrganicaBestiary.ORIGINEL or new_stage > OrganicaBestiary.ABOMINATION:
		return false
	if OrganicaHostility.rank(level) < 0:
		return false
	stage = new_stage
	hostility = level
	monster_id = id
	return true


func _ready() -> void:
	var factors: Vector2 = OrganicaHostility.monster_scale(hostility)
	max_hp = maxi(1, roundi(max_hp * factors.x * STAGE_HP[stage]))
	super()
	damage_mult *= factors.y


## À la mort, laisse un cadavre (une seule fois) que les Dévoreurs peuvent manger.
func _die() -> void:
	var first_death: bool = phase != Phase.DEAD
	super()
	if first_death and leaves_corpse():
		var parent := get_parent()
		if parent != null:
			var corpse := OrganicaCorpse.new()
			corpse.species = species
			corpse.stage = stage
			corpse.monster_id = monster_id
			corpse.position = position
			parent.add_child.call_deferred(corpse)


func leaves_corpse() -> bool:
	return true
