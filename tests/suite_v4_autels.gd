extends RefCounted


func run(t: Node) -> void:
	_check_catalog(t)
	_check_restrictions(t)
	_check_offers(t)
	_check_legacy_effects(t)


func _check_catalog(t: Node) -> void:
	t.check(WeaponUpgrades.validate().is_empty()
		and WeaponUpgrades.ALL.size() == RelicMigration.TABLE.size(), "Autels V4 : catalogue valide et complet")
	for legacy_id: StringName in RelicMigration.TABLE:
		var mapping: Dictionary = RelicMigration.TABLE[legacy_id]
		var entry: Dictionary = WeaponUpgrades.ALL.get(mapping["upgrade_id"], {})
		t.check(entry.get("legacy_id") == legacy_id and entry.get("hero") == mapping["hero"]
			and not entry.get("name", "").is_empty() and not entry.get("desc", "").is_empty(),
			"Autels V4 : texte et correspondance pour %s" % legacy_id)


func _check_restrictions(t: Node) -> void:
	for biome: StringName in WorldGraph.starts():
		var faucheuse: Array[StringName] = WeaponUpgrades.offer(&"faucheuse", biome, [], 0, 100)
		faucheuse.sort()
		var allowed: Array[StringName] = [&"autel_braise_captive", &"autel_echo_frappe", &"autel_pas_de_vent", &"autel_sang_froid"]
		# Comparaison sans ordre : le tri des StringName ne suit pas l'ordre alphabétique.
		t.check(faucheuse.size() == allowed.size() and allowed.all(func(x: StringName) -> bool: return faucheuse.has(x)),
			"Autels V4 : seuls les effets compatibles sont proposés à la Faucheuse dans %s" % biome)
		var sabreur: Array[StringName] = WeaponUpgrades.offer(&"sabreur", biome, [], 0, 100)
		t.check(sabreur.has(&"autel_lame_remanente") and not sabreur.has(&"autel_grimoire_reactions")
			and not sabreur.has(&"autel_lentille_du_puits")
			and sabreur.has(&"autel_sel_des_cretes") == (biome == &"biome_cretes"),
			"Autels V4 : offres du Sabreur dans %s" % biome)
		var mage: Array[StringName] = WeaponUpgrades.offer(&"mage", biome, [], 0, 100)
		t.check(mage.has(&"autel_grimoire_reactions") and not mage.has(&"autel_lame_remanente")
			and not mage.has(&"autel_sel_des_cretes")
			and mage.has(&"autel_lentille_du_puits") == (biome == &"biome_puits"),
			"Autels V4 : offres du Mage dans %s" % biome)


func _check_offers(t: Node) -> void:
	var owned: Array = ["autel_echo_frappe", &"autel_echo_frappe", null, 4, {}, &"inconnue"]
	var offers: Array[StringName] = WeaponUpgrades.offer("mage", "biome_puits", owned, -67)
	t.check(offers.size() == 3 and offers == WeaponUpgrades.offer(&"mage", &"biome_puits", owned, -67)
		and offers == WeaponUpgrades.offer(&"mage", &"biome_puits", [&"autel_echo_frappe"], -67),
		"Autels V4 : tirage déterministe et valeurs invalides ignorées")
	var all: Array[StringName] = WeaponUpgrades.offer(&"mage", &"biome_puits", owned, -67, 100)
	var seen: Dictionary = {}
	for id: StringName in all:
		seen[id] = true
	t.check(all.size() == 7 and seen.size() == all.size() and not all.has(&"autel_echo_frappe")
		and owned == ["autel_echo_frappe", &"autel_echo_frappe", null, 4, {}, &"inconnue"],
		"Autels V4 : offres uniques, hors inventaire, entrée préservée")
	t.check(WeaponUpgrades.offer(&"mage", &"biome_puits", WeaponUpgrades.ALL.keys(), 0).is_empty()
		and WeaponUpgrades.offer(&"mage", &"biome_puits", [], 0, 0).is_empty()
		and WeaponUpgrades.offer(&"mage", &"biome_puits", [], 0, -1).is_empty()
		and WeaponUpgrades.offer(&"inconnu", &"biome_puits", [], 0).is_empty()
		and WeaponUpgrades.offer(&"mage", &"inconnu", [], 0).is_empty()
		and WeaponUpgrades.offer(null, &"biome_puits", [], 0).is_empty()
		and WeaponUpgrades.offer(&"mage", {}, [], 0).is_empty(),
		"Autels V4 : aucune offre si tout est possédé ou si la demande est invalide")


func _check_legacy_effects(t: Node) -> void:
	var owned: Array = [null, "autel_lentille_du_puits", &"autel_echo_frappe", 8,
		&"autel_lentille_du_puits", "lentille_du_puits", &"inconnue"]
	t.check(WeaponUpgrades.legacy_effects(owned) == [&"lentille_du_puits", &"echo_frappe"]
		and WeaponUpgrades.legacy_effects(WeaponUpgrades.ALL.keys()).size() == RelicMigration.TABLE.size()
		and WeaponUpgrades.legacy_effects([]).is_empty() and WeaponUpgrades.legacy_effects(null).is_empty(),
		"Autels V4 : anciens effets uniques dans l'ordre de possession")
