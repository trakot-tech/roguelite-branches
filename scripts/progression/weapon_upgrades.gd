class_name WeaponUpgrades
extends RefCounted
## Catalogue proposé [D]. Un héros vide reprend la restriction universelle de la migration.
## Une liste de biomes vide autorise l'offre dans tout biome connu.

const ALL: Dictionary = {
	&"autel_echo_frappe": {"name": "Écho de frappe", "desc": "Après plusieurs touches, une onde frappe la cible.",
		"hero": &"", "legacy_id": &"echo_frappe", "biomes": []},
	&"autel_fer_leste": {"name": "Fer lesté", "desc": "L'attaque de zone brise plus de blocs et étourdit certains ennemis.",
		"hero": &"", "legacy_id": &"fer_leste", "biomes": [], "excluded_heroes": [&"faucheuse"]},
	&"autel_braise_captive": {"name": "Braise captive", "desc": "Les coups brûlent les ennemis sensibles au feu.",
		"hero": &"", "legacy_id": &"braise_captive", "biomes": []},
	&"autel_sang_froid": {"name": "Sang-froid", "desc": "À moins de 30 % de vie, la capacité de zone revient plus vite.",
		"hero": &"", "legacy_id": &"sang_froid", "biomes": []},
	&"autel_pas_de_vent": {"name": "Pas de vent", "desc": "L'esquive dissipe les projectiles volants proches.",
		"hero": &"", "legacy_id": &"pas_de_vent", "biomes": []},
	&"autel_lame_remanente": {"name": "Lame rémanente", "desc": "Le dernier coup du combo laisse une coupe retardée.",
		"hero": &"sabreur", "legacy_id": &"lame_remanente", "biomes": []},
	&"autel_grimoire_reactions": {"name": "Grimoire des réactions", "desc": "Un trait du Mage consume un état compatible et déclenche une réaction.",
		"hero": &"mage", "legacy_id": &"grimoire_reactions", "biomes": []},
	&"autel_sceau_cooperation": {"name": "Sceau de coopération", "desc": "Renforce les synergies en duo et permet une version plus faible en solo.",
		"hero": &"", "legacy_id": &"sceau_cooperation", "biomes": [], "excluded_heroes": [&"faucheuse"]},
	&"autel_sel_des_cretes": {"name": "Sel des Crêtes", "desc": "Le dernier coup du combo ralentit certains ennemis avec du givre.",
		"hero": &"sabreur", "legacy_id": &"sel_des_cretes", "biomes": [&"biome_cretes"]},
	&"autel_lentille_du_puits": {"name": "Lentille du Puits", "desc": "L'attaque de zone standard du Mage se forme plus loin devant lui.",
		"hero": &"mage", "legacy_id": &"lentille_du_puits", "biomes": [&"biome_puits"]},
}


static func offer(hero_id: Variant, biome_id: Variant, owned: Array, seed: int, count: int = 3) -> Array[StringName]:
	var candidates: Array[StringName] = []
	if count <= 0 or not _is_id(hero_id) or not _is_id(biome_id):
		return candidates
	var hero: StringName = StringName(hero_id)
	var biome: StringName = StringName(biome_id)
	if not ProgressDefs.WEAPON_NAMES.has(hero) or WorldGraph.biome(biome).is_empty():
		return candidates
	var owned_ids: Dictionary = _known_ids(owned)
	for id: StringName in ALL:
		var biomes: Array = ALL[id]["biomes"]
		if not owned_ids.has(id) and usable_by(id, hero) and (biomes.is_empty() or biomes.has(biome)):
			candidates.append(id)
	# Ordre initial stable et tirage local sans remise.
	# Tri par texte : le tri direct des StringName ne suit pas l'ordre alphabétique (stable d'un lancement à l'autre).
	candidates.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var offers: Array[StringName] = []
	for _index: int in range(mini(count, candidates.size())):
		var chosen: int = rng.randi_range(0, candidates.size() - 1)
		offers.append(candidates[chosen])
		candidates.remove_at(chosen)
	return offers


static func usable_by(id: StringName, hero: StringName) -> bool:
	var entry: Dictionary = ALL.get(id, {})
	if entry.is_empty():
		return false
	var required_hero: StringName = entry["hero"]
	var excluded_heroes: Array = entry.get("excluded_heroes", [])
	return (required_hero == &"" or required_hero == hero) and not excluded_heroes.has(hero)


static func legacy_effects(owned: Variant) -> Array[StringName]:
	var effects: Array[StringName] = []
	for id: StringName in _known_ids(owned):
		effects.append(ALL[id]["legacy_id"])
	return effects


static func validate() -> Array[String]:
	var errors: Array[String] = []
	var expected: Dictionary = {}
	for legacy_id: StringName in RelicMigration.TABLE:
		var mapping: Dictionary = RelicMigration.TABLE[legacy_id]
		var id: StringName = mapping["upgrade_id"]
		if expected.has(id) or id == &"":
			errors.append("Identifiant de migration invalide ou répété : %s" % id)
		expected[id] = legacy_id
		var entry: Dictionary = ALL.get(id, {})
		if entry.get("legacy_id") != legacy_id or entry.get("hero") != mapping["hero"]:
			errors.append("Correspondance de migration incorrecte : %s" % id)
	for id: StringName in ALL:
		var entry: Dictionary = ALL[id]
		var hero: StringName = entry["hero"]
		if not expected.has(id):
			errors.append("Amélioration hors migration : %s" % id)
		if hero != &"" and not ProgressDefs.WEAPON_NAMES.has(hero):
			errors.append("Héros inconnu : %s" % id)
		for excluded: StringName in entry.get("excluded_heroes", []):
			if not ProgressDefs.WEAPON_NAMES.has(excluded):
				errors.append("Héros exclu inconnu : %s" % id)
		for biome: StringName in entry["biomes"]:
			if WorldGraph.biome(biome).is_empty():
				errors.append("Biome inconnu : %s" % id)
	return errors


static func _known_ids(owned: Variant) -> Dictionary:
	var ids: Dictionary = {}
	if owned is Array:
		for raw_id: Variant in owned:
			if _is_id(raw_id):
				var id: StringName = StringName(raw_id)
				if ALL.has(id):
					ids[id] = true
	return ids


static func _is_id(value: Variant) -> bool:
	return value is StringName or value is String
