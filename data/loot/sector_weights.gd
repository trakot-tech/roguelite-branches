extends RefCounted
## Poids relatifs parmi les reliques admissibles. Les poids absents valent 1.
## Les reliques régionales nécessitent un poids explicite. Les secteurs de test sont neutres.
const REGIONAL: Array[StringName] = [&"sel_des_cretes", &"lentille_du_puits"]
const BY_SECTOR: Dictionary = {
	&"refuge": {&"sel_des_cretes": 1, &"lentille_du_puits": 1},
	&"a1": {&"sel_des_cretes": 3, &"lentille_du_puits": 1, &"fer_leste": 2},
	&"b1": {&"sel_des_cretes": 1, &"lentille_du_puits": 3, &"pas_de_vent": 2},
	&"carrefour": {&"sel_des_cretes": 2, &"lentille_du_puits": 2, &"sceau_cooperation": 2},
	&"repaire": {&"sel_des_cretes": 2, &"lentille_du_puits": 2, &"echo_frappe": 2},
}

## Q190 : poids planchers pour la récompense existante de nettoyage de route.
## Le Protecteur est réservé à un futur archétype distinct.
const BY_ELITE: Dictionary = {
	&"protecteur": {&"fer_leste": 3, &"sel_des_cretes": 2},
	&"lanceur": {&"pas_de_vent": 3, &"lentille_du_puits": 2},
}


static func weight(sector: StringName, id: StringName, elite: StringName = &"") -> int:
	var overrides: Dictionary = BY_SECTOR.get(sector, {})
	var regional_weight := int(overrides.get(id, 0 if REGIONAL.has(id) else 1))
	if regional_weight == 0:
		return 0
	var elite_weights: Dictionary = BY_ELITE.get(elite, {})
	return maxi(regional_weight, int(elite_weights.get(id, 0)))
