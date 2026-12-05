class_name Loadout
extends RefCounted
## Équipement TEMPORAIRE d'un héros pour une expédition : jusqu'à RelicDefs.SLOTS reliques et une
## technique de zone. Tenu par l'hôte ; vidé au retour au refuge (aucune progression de puissance
## conservée). Transmis à l'invité sous forme d'indices compacts.

var relics: Array[StringName] = []
## Améliorations de la refonte solo, hors emplacements de reliques.
var weapon_upgrades: Array[StringName] = []
var technique: StringName = &""


func has(id: StringName) -> bool:
	if relics.has(id):
		return true
	for upgrade: StringName in weapon_upgrades:
		if WeaponUpgrades.ALL[upgrade]["legacy_id"] == id:
			return true
	return false


func add_weapon_upgrade(id: StringName, hero: StringName) -> bool:
	if not WeaponUpgrades.usable_by(id, hero) or has(WeaponUpgrades.ALL[id]["legacy_id"]):
		return false
	weapon_upgrades.append(id)
	return true


func is_full() -> bool:
	return relics.size() >= RelicDefs.SLOTS


## Ajoute si une place est libre (et sans doublon). Retourne vrai si ajoutée.
func add(id: StringName) -> bool:
	if is_full() or has(id) or not RelicDefs.ALL.has(id):
		return false
	relics.append(id)
	return true


## Remplacement volontaire : l'ancienne relique est DÉTRUITE pour la suite de l'expédition.
func replace(slot: int, id: StringName) -> StringName:
	if slot < 0 or slot >= relics.size() or has(id):
		return &""
	var old: StringName = relics[slot]
	relics[slot] = id
	return old


func clear() -> void:
	relics.clear()
	weapon_upgrades.clear()
	technique = &""


func to_net() -> Array:
	var r: Array = []
	for id: StringName in relics:
		r.append(RelicDefs.ORDER.find(id))
	return [r, TechniqueDefs.ORDER.find(technique)]


func from_net(a: Array) -> void:
	relics.clear()
	for i: int in a[0]:
		if i >= 0 and i < RelicDefs.ORDER.size():
			relics.append(RelicDefs.ORDER[i])
	var t: int = a[1]
	technique = TechniqueDefs.ORDER[t] if t >= 0 and t < TechniqueDefs.ORDER.size() else &""


## Retire ce qui ne peut pas servir au héros `hero_id` (reliques réservées, technique d'un autre
## héros). Retourne le nombre d'éléments retirés (ils sont perdus, pas transférés).
func strip_incompatible(hero_id: StringName) -> int:
	var before: int = relics.size()
	relics.assign(relics.filter(func(id: StringName) -> bool: return RelicDefs.usable_by(id, hero_id)))
	var n: int = before - relics.size()
	if technique != &"" and TechniqueDefs.ALL[technique]["hero"] != hero_id:
		technique = &""
		n += 1
	return n
