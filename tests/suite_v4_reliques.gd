extends RefCounted


func run(t: Node) -> void:
	_check_catalog(t)
	_check_totals(t)
	_check_migration(t)
	_check_invalid_data(t)


func _check_catalog(t: Node) -> void:
	t.check(RelicStats.validate().is_empty(), "Reliques V4 : catalogue valide")
	var ids: Dictionary = {}
	var boss_counts: Dictionary = {}
	var common: int = 0
	for entry: Dictionary in RelicStats.ALL:
		var id: StringName = entry["id"]
		t.check(not ids.has(id) and not RelicDefs.ORDER.has(id), "Reliques V4 : id distinct %s" % id)
		ids[id] = true
		var hero: StringName = entry["hero"]
		t.check(hero == &"" or ProgressDefs.WEAPON_NAMES.has(hero), "Reliques V4 : héros valide pour %s" % id)
		var boss_id: StringName = entry.get("boss_id", &"")
		t.check(entry.size() == (5 if boss_id == &"" else 6), "Reliques V4 : pas de champ de rareté ou de tirage pour %s" % id)
		for value: Variant in entry["bonuses"].values():
			t.check(value is float or value is int, "Reliques V4 : bonus numérique fixe pour %s" % id)
		if boss_id == &"":
			common += 1
		else:
			boss_counts[boss_id] = boss_counts.get(boss_id, 0) + 1
	t.check(common == 10 and boss_counts.size() == 3, "Reliques V4 : dix reliques communes et trois de boss")
	for biome_id: StringName in WorldGraph.starts():
		var boss_id: StringName = WorldGraph.biome(biome_id)["boss_id"]
		t.check(boss_counts.get(boss_id, 0) == 1, "Reliques V4 : une récompense pour %s" % boss_id)


func _check_totals(t: Node) -> void:
	var totals: Dictionary = RelicStats.totals(["eclat_de_silex", &"ficelle_tressee", &"sablier_de_poche"])
	t.check(is_equal_approx(totals[&"power"], 0.07) and is_equal_approx(totals[&"dodge_reach"], 0.03)
		and is_equal_approx(totals[&"cooldowns"], -0.04) and is_zero_approx(totals[&"attack_speed"]),
		"Reliques V4 : addition des valeurs signées et zéro en l'absence de bonus")
	var repeated: Array[StringName] = []
	for entry: Dictionary in RelicStats.ALL:
		for copy: int in range(10):
			repeated.append(entry["id"])
	var capped: Dictionary = RelicStats.totals(repeated)
	for stat: StringName in RelicStats.CAPS:
		t.check(is_equal_approx(capped[stat], RelicStats.CAPS[stat]), "Reliques V4 : cumul plafonné pour %s" % stat)


func _check_migration(t: Node) -> void:
	var converted: Dictionary = RelicMigration.convert(RelicDefs.ORDER)
	var upgrades: Array[Dictionary] = converted["upgrades"]
	var replacements: Array[StringName] = converted["relic_ids"]
	t.check(RelicMigration.TABLE.size() == 10 and upgrades.size() == 10 and replacements.size() == 10
		and converted["unresolved"].is_empty(), "Reliques V4 : conversion complète des dix reliques historiques")
	var upgrade_ids: Dictionary = {}
	for index: int in range(upgrades.size()):
		var upgrade: Dictionary = upgrades[index]
		var legacy_id: StringName = upgrade["legacy_id"]
		var upgrade_id: StringName = upgrade["upgrade_id"]
		t.check(index < RelicDefs.ORDER.size() and legacy_id == RelicDefs.ORDER[index]
			and upgrade_id != &"" and not upgrade_ids.has(upgrade_id)
			and upgrade["hero"] == RelicDefs.ALL.get(legacy_id, {}).get("hero"),
			"Reliques V4 : amélioration d'autel distincte et héros conservé pour %s" % legacy_id)
		upgrade_ids[upgrade_id] = true
	for id: StringName in replacements:
		var entry: Dictionary = RelicStats.definition(id)
		t.check(not entry.is_empty() and not entry.has("boss_id"), "Reliques V4 : remplacement commun valide %s" % id)
	var again: Dictionary = RelicMigration.convert(replacements)
	t.check(again["relic_ids"] == replacements and again["upgrades"].is_empty()
		and again["unresolved"].is_empty(), "Reliques V4 : les ids du nouveau catalogue restent lisibles")
	var input: Array = ["echo_frappe", &"clef_du_geolier", "echo_frappe"]
	var mixed: Dictionary = RelicMigration.convert(input)
	t.check(mixed["relic_ids"] == [&"eclat_de_silex", &"clef_du_geolier", &"eclat_de_silex"]
		and mixed["upgrades"].size() == 2 and input == ["echo_frappe", &"clef_du_geolier", "echo_frappe"],
		"Reliques V4 : la migration préserve l'ordre, les doublons et la liste source")


func _check_invalid_data(t: Node) -> void:
	var converted: Dictionary = RelicMigration.convert(["relique_inconnue", null, 3, {}, ""])
	t.check(converted["relic_ids"].is_empty() and converted["upgrades"].is_empty()
		and converted["unresolved"] == [
			{"index": 0, "value": "relique_inconnue", "reason": &"unknown_id"},
			{"index": 1, "value": null, "reason": &"invalid_id"},
			{"index": 2, "value": 3, "reason": &"invalid_id"},
			{"index": 3, "value": {}, "reason": &"invalid_id"},
			{"index": 4, "value": "", "reason": &"invalid_id"},
		], "Reliques V4 : identifiants inconnus et données mal formées signalés avec leur position")
	t.check(RelicMigration.convert(null)["unresolved"] == [{"index": -1, "value": null, "reason": &"invalid_list"}]
		and RelicStats.totals(null) == RelicStats.totals([42, null, &"inconnue"]),
		"Reliques V4 : liste absente ou invalide tolérée")
	t.check(not RelicStats.validate(null).is_empty() and not RelicStats.validate([null]).is_empty(),
		"Reliques V4 : catalogue mal formé détecté")
	var entry: Dictionary = RelicStats.definition(&"eclat_de_silex")
	t.check(not RelicStats.validate([entry, entry]).is_empty(), "Reliques V4 : doublon détecté")
	for patch: Dictionary in [
		{"rarity": &"rare"}, {"hero": &"inconnu"}, {"boss_id": &"boss_inconnu"}, {"desc": 42},
		{"bonuses": {&"stat_inconnue": 0.04}}, {"bonuses": {&"power": [0.02, 0.04]}},
		{"bonuses": {&"power": NAN}}, {"bonuses": {&"power": -0.04}}, {"bonuses": {&"power": 1.0}},
	]:
		var invalid: Dictionary = entry.duplicate(true)
		invalid.merge(patch, true)
		t.check(not RelicStats.validate([invalid]).is_empty(), "Reliques V4 : rejet de %s" % str(patch))
