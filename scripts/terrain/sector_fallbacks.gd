class_name SectorFallbacks
extends RefCounted
## Graines de repli PRÉVALIDÉES (J8-b unité 6), par plan. Elles ne servent que si les MAX_ATTEMPTS
## essais de la graine du secteur échouent tous : la suite d'essais reste déterministe (voir
## SectorGenerator.try_at). Trouvées par tests/j8_find_fallbacks.tscn ; chaque graine est validée à l'essai 0 par tests/test_gen_job.gd.
## v10 (7b) : regénérées avec la règle « montagne creusée » (le jeu de la v9 n'est plus valide).
const SEEDS: Dictionary = {
	&"a1": [7770003, 7770004, 7770005, 7770006],
	&"b1": [7770000, 7770002, 7770004, 7770006],
}


static func seeds(plan_id: StringName) -> Array:
	return SEEDS.get(plan_id, [])
