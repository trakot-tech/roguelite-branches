class_name WorldMemory
extends RefCounted
## P04 · G02 : registre de mémoire du monde, clé de sauvegarde versionnée « rb2_world » (version 1).
## Lot minimal : une seule ancre (la poulie des Crêtes). Le résultat est décoratif : aucun effet
## de jeu, aucune récompense. Règles : état qui ne baisse jamais ; entrée invalide écartée et
## mise en quarantaine telle quelle (jamais réparée) ; ancienne sauvegarde sans clé = registre vide.

const KEY: String = "rb2_world"
const QUARANTINE_KEY: String = "rb2_quarantine"
const VERSION: int = 1
const ANCHOR_POULIE: String = "rb2_poulie_cretes"
const MAX_INT: int = 2147483647
const MAX_QUARANTINE: int = 8


## Reçu de la poulie réglée (état 2) pour une expédition et une visite données.
static func receipt_entry(expedition: int, visit: int) -> Dictionary:
	return {"state": 2, "av": 1, "exp": expedition, "visit": visit,
		"receipt": "poulie:%d:%d" % [expedition, visit]}


static func _bounded(v: Variant) -> bool:
	return v is int and v >= 0 and v <= MAX_INT


## Vrai seulement si l'entrée respecte exactement le format (sinon elle est écartée).
static func valid_entry(e: Variant) -> bool:
	if not e is Dictionary or e.size() != 5:
		return false
	for k: String in ["state", "av", "exp", "visit", "receipt"]:
		if not e.has(k):
			return false
	if not (e["state"] is int and e["state"] >= 1 and e["state"] <= 2) or not e["av"] is int or e["av"] != 1:
		return false
	if not _bounded(e["exp"]) or not _bounded(e["visit"]) or not e["receipt"] is String:
		return false
	var r: String = e["receipt"]
	if r.length() < 1 or r.length() > 128:
		return false
	var re := RegEx.new()
	re.compile("^[A-Za-z0-9_:/.-]+$")
	return re.search(r) != null


static func _copy(v: Variant) -> Variant:
	if v is Dictionary or v is Array:
		return v.duplicate(true)
	return v


## Lit la valeur brute de « rb2_world ». Retourne {"anchors": {nom: entrée valide}, "rejected": {nom: brut}}.
static func parse(raw: Variant, quarantine: Variant = null) -> Dictionary:
	var anchors: Dictionary = {}
	var rejected: Dictionary = {}
	if quarantine is Dictionary:
		for k: Variant in quarantine:
			if k is String and rejected.size() < MAX_QUARANTINE:
				rejected[k] = _copy(quarantine[k])
	if raw == null:
		return {"anchors": anchors, "rejected": rejected}
	if not raw is Dictionary or not raw.get("v") is int or raw.get("v") != VERSION or not raw.get("anchors") is Dictionary:
		if rejected.size() < MAX_QUARANTINE:
			rejected["_root"] = _copy(raw)
		return {"anchors": anchors, "rejected": rejected}
	var list: Dictionary = raw["anchors"]
	for name: Variant in list:
		var entry: Variant = list[name]
		if name is String and name == ANCHOR_POULIE and valid_entry(entry):
			anchors[name] = (entry as Dictionary).duplicate(true)
		elif name is String and rejected.size() < MAX_QUARANTINE:
			rejected[name] = _copy(entry)
	return {"anchors": anchors, "rejected": rejected}


## Fusion monotone : pour chaque ancre, l'état le plus haut gagne (jamais de baisse).
static func merge(into: Dictionary, other: Dictionary) -> void:
	for name: Variant in other:
		if not valid_entry(other[name]):
			continue
		if not into.has(name) or int(into[name]["state"]) < int(other[name]["state"]):
			into[name] = (other[name] as Dictionary).duplicate(true)


## Forme écrite dans la sauvegarde (le monde n'écrit la clé que si le registre n'est pas vide).
static func export(anchors: Dictionary) -> Dictionary:
	return {"v": VERSION, "anchors": anchors.duplicate(true)}
