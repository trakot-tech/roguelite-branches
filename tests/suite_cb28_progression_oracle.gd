extends RefCounted

const Oracle := preload("res://tests/cb28_progression_oracle.gd")

func run(t: Node) -> void:
	var before := {"xp": 10, "gold": 3, "essence": 0, "kills": 1, "elites": 0, "receipts": ["ancien"]}
	var expected := {"xp": 70, "gold": 21, "essence": 10, "kills": 2, "elites": 1,
		"count": 2, "known": ["route-témoin", "chef-témoin"]}
	var usual := {"xp": 80, "gold": 24, "essence": 10, "kills": 3, "elites": 1,
		"receipts": ["ancien", "route-témoin", "chef-témoin"]}
	t.check(Oracle.compare(before, usual, expected).is_empty(), "CB28 : relevé exact accepté")
	var wrong_extra := usual.duplicate(true)
	wrong_extra["xp"] += 10
	wrong_extra["kills"] += 1
	wrong_extra["receipts"].append("jeton-supplémentaire")
	t.check(not Oracle.compare(before, wrong_extra, expected).is_empty(),
		"CB28 : relevé synthétique avec un versement et un identifiant en trop refusé")
	var wrong_missing := usual.duplicate(true)
	wrong_missing["xp"] -= 10
	wrong_missing["receipts"].erase("route-témoin")
	t.check(not Oracle.compare(before, wrong_missing, expected).is_empty(),
		"CB28 : relevé synthétique incomplet refusé même avec un solde positif")
	var swapped := usual.duplicate(true)
	swapped["receipts"][1] = "autre-événement"
	t.check(not Oracle.compare(before, swapped, expected).is_empty(),
		"CB28 : identifiant imprévu refusé même si les totaux et le nombre sont identiques")
