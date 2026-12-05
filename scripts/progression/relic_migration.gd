class_name RelicMigration
extends RefCounted
## Correspondances proposées [D]. Une référence d'autel identifie un effet à porter.
## Le champ hero reprend la restriction historique : &"" désigne tous les héros.

const TABLE: Dictionary = {
	&"echo_frappe": {"upgrade_id": &"autel_echo_frappe", "hero": &"", "relic_id": &"eclat_de_silex"},
	&"fer_leste": {"upgrade_id": &"autel_fer_leste", "hero": &"", "relic_id": &"boucle_de_garde"},
	&"braise_captive": {"upgrade_id": &"autel_braise_captive", "hero": &"", "relic_id": &"ficelle_tressee"},
	&"sang_froid": {"upgrade_id": &"autel_sang_froid", "hero": &"", "relic_id": &"sablier_de_poche"},
	&"pas_de_vent": {"upgrade_id": &"autel_pas_de_vent", "hero": &"", "relic_id": &"cordon_de_marche"},
	&"lame_remanente": {"upgrade_id": &"autel_lame_remanente", "hero": &"sabreur", "relic_id": &"soie_de_fourreau"},
	&"grimoire_reactions": {"upgrade_id": &"autel_grimoire_reactions", "hero": &"mage", "relic_id": &"verre_de_voile"},
	&"sceau_cooperation": {"upgrade_id": &"autel_sceau_cooperation", "hero": &"", "relic_id": &"rondelle_de_cuivre"},
	&"sel_des_cretes": {"upgrade_id": &"autel_sel_des_cretes", "hero": &"sabreur", "relic_id": &"pierre_de_garde"},
	&"lentille_du_puits": {"upgrade_id": &"autel_lentille_du_puits", "hero": &"mage", "relic_id": &"anneau_de_frappe"},
}


## Conversion pure, dans l'ordre et avec les doublons. Les nouveaux ids passent tels quels.
## upgrades donne les références d'autel, sans décider de leur attribution.
## unresolved conserve valeur, position (-1 pour une liste invalide) et raison.
static func convert(ids: Variant) -> Dictionary:
	var relic_ids: Array[StringName] = []
	var upgrades: Array[Dictionary] = []
	var unresolved: Array[Dictionary] = []
	var result: Dictionary = {"relic_ids": relic_ids, "upgrades": upgrades, "unresolved": unresolved}
	if not ids is Array:
		unresolved.append({"index": -1, "value": ids, "reason": &"invalid_list"})
		return result
	for index: int in range(ids.size()):
		var raw_id: Variant = ids[index]
		if not (raw_id is String or raw_id is StringName) or raw_id == "":
			unresolved.append({"index": index, "value": raw_id, "reason": &"invalid_id"})
			continue
		var id: StringName = StringName(raw_id)
		if TABLE.has(id):
			var mapping: Dictionary = TABLE[id]
			upgrades.append({"legacy_id": id, "upgrade_id": mapping["upgrade_id"], "hero": mapping["hero"]})
			var replacement: StringName = mapping["relic_id"]
			if replacement != &"":
				relic_ids.append(replacement)
		elif not RelicStats.definition(id).is_empty():
			relic_ids.append(id)
		else:
			unresolved.append({"index": index, "value": raw_id, "reason": &"unknown_id"})
	return result
