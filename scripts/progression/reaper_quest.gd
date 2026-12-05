class_name ReaperQuest
extends RefCounted
## Quête permanente par profil, indépendante de l'état de l'expédition.

const VERSION: int = 1
const MINIBOSS_BY_BIOME: Dictionary = {
	&"biome_puits": &"mini_boss_puits",
	&"biome_cretes": &"mini_boss_cretes", # [D] Identifiant provisoire du graphe.
	&"biome_foret": &"mini_boss_foret", # [D] Identifiant provisoire du graphe.
}

# Une âme acquise est enregistrée par biome, même si sa rencontre change.
var _souls: Dictionary = {}
var _secret_boss_defeated: bool = false


## Renvoie true à la première victoire sur le mini-boss associé à ce biome.
func record_miniboss(biome_id: StringName, miniboss_id: StringName) -> bool:
	if not MINIBOSS_BY_BIOME.has(biome_id) or _souls.has(biome_id):
		return false
	if MINIBOSS_BY_BIOME[biome_id] != miniboss_id:
		return false
	_souls[biome_id] = true
	return true


func souls_count() -> int:
	return _souls.size()


func sanctuary_open() -> bool:
	return souls_count() == MINIBOSS_BY_BIOME.size()


## Renvoie true si la victoire est enregistrée pour la première fois.
func record_secret_boss() -> bool:
	if not sanctuary_open() or _secret_boss_defeated:
		return false
	_secret_boss_defeated = true
	return true


func reaper_unlocked() -> bool:
	return _secret_boss_defeated


func to_dict() -> Dictionary:
	var souls: Dictionary = {}
	for biome_id: StringName in _souls:
		souls[String(biome_id)] = true
	return {
		"version": VERSION,
		"souls": souls,
		"secret_boss_defeated": _secret_boss_defeated,
	}


static func from_dict(data: Variant) -> ReaperQuest:
	var quest: ReaperQuest = ReaperQuest.new()
	if not data is Dictionary:
		return quest

	# Les champs connus restent lisibles même si la version est absente ou future.
	var souls: Variant = data.get("souls")
	if souls is Dictionary:
		for key: Variant in souls:
			if not (key is String or key is StringName):
				continue
			var biome_id: StringName = StringName(key)
			var acquired: Variant = souls[key]
			if MINIBOSS_BY_BIOME.has(biome_id) and acquired is bool and acquired:
				quest._souls[biome_id] = true

	var defeated: Variant = data.get("secret_boss_defeated")
	if defeated is bool and defeated:
		quest.record_secret_boss()
	return quest
