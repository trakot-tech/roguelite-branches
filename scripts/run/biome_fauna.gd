class_name BiomeFauna
extends RefCounted
## Faune V4 des biomes de départ. Poids relatifs entre espèces accessibles au palier courant.

const ELEMENTS: Array[int] = [Beast.Variant.FEU, Beast.Variant.GIVRE, Beast.Variant.FOUDRE]
const BIOMES: Dictionary = {
	&"biome_puits": {
		"species": {
			&"rat_geant": 4, &"chauve_souris": 3, &"araignee": 3,
			&"parasite": 2, &"chevalier_dechu": 3, &"spectre_abyssal": 4,
		},
		"variants": [Beast.Variant.GIVRE],
	},
	&"biome_cretes": {
		"species": {&"loup": 4, &"sanglier": 2, &"chauve_souris": 3, &"chevalier_dechu": 4},
		"variants": [Beast.Variant.GIVRE, Beast.Variant.FOUDRE],
	},
	&"biome_foret": {
		"species": {
			&"sanglier": 3, &"loup": 2, &"araignee": 4, &"scarabee": 4,
			&"cerf_maudit": 4, &"spectre_abyssal": 2,
		},
		"variants": [Beast.Variant.FOUDRE],
	},
}


## Profondeur 1 au premier secteur. Seuls les postes Vector2 finis peuvent être convertis.
static func compose(biome_id: Variant, grunt_spots: Array, depth: int, seed: int) -> Dictionary:
	var kept: Array = []
	var beasts: Array[Dictionary] = []
	if biome_id is not StringName and biome_id is not String:
		return {"grunts": grunt_spots.duplicate(), "beasts": beasts, "horde": false}
	var biome: Dictionary = BIOMES.get(StringName(biome_id), {})
	if biome.is_empty():
		return {"grunts": grunt_spots.duplicate(), "beasts": beasts, "horde": false}

	var tier: int = Bestiary.tier_for(clampi(depth, 1, 4))
	var weights: Dictionary = biome["species"]
	var pool: Array[StringName] = []
	var total_weight: int = 0
	for kind: StringName in weights:
		var species: Dictionary = Bestiary.SPECIES.get(kind, {})
		if not species.is_empty() and int(species["tier"]) <= tier and int(weights[kind]) > 0:
			pool.append(kind)
			total_weight += int(weights[kind])

	var spots: Array[Vector2] = []
	for spot: Variant in grunt_spots:
		if spot is Vector2 and spot.is_finite():
			spots.append(spot)

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed
	for index: int in spots.size():
		var pos: Vector2 = spots[index]
		var last_grunt: bool = spots.size() >= 3 and kept.is_empty() and index == spots.size() - 1
		if last_grunt or pool.is_empty() or beasts.size() >= Bestiary.MAX_BEASTS or rng.randf() >= Bestiary.CONVERT_SHARE:
			kept.append(pos)
			continue

		var kind: StringName = _pick_species(pool, weights, total_weight, rng)
		var species: Dictionary = Bestiary.SPECIES[kind]
		var pack: Array = species["pack"]
		var count: int = clampi(roundi(1.0 / float(species["threat"])), int(pack[0]), int(pack[1]))
		count = mini(count, Bestiary.MAX_BEASTS - beasts.size())
		var variants: Array[int] = []
		for element: int in ELEMENTS:
			if biome["variants"].has(element) and species["variants"].has(element):
				variants.append(element)
		for member: int in count:
			var variant: int = Beast.Variant.NORMAL
			if not variants.is_empty() and rng.randf() < Bestiary.ELEMENT_CHANCE:
				variant = variants[rng.randi_range(0, variants.size() - 1)]
			var offset: float = (member - (count - 1) / 2.0) * Bestiary.PACK_SPREAD
			beasts.append({"kind": kind, "pos": pos + Vector2(offset, 0), "variant": variant})
	return {"grunts": kept, "beasts": beasts, "horde": false}


## Appliqué une fois, après le tirage de base. Renvoie l'élément du poste marqué.
static func convert_one(biome_id: StringName, beasts: Array, seed_value: int) -> int:
	var biome: Dictionary = BIOMES.get(biome_id, {})
	var elements: Array = biome.get("variants", [])
	var candidates: Array[int] = []
	for index: int in beasts.size():
		var entry: Dictionary = beasts[index]
		var current: Variant = entry.get("variant", -1)
		if current is not int or current != Beast.Variant.NORMAL:
			continue
		var species: Dictionary = Bestiary.SPECIES.get(entry["kind"], {})
		if elements.any(func(element: int) -> bool: return element in species.get("variants", [])):
			candidates.append(index)
	if candidates.is_empty():
		return Beast.Variant.NORMAL
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, "corruption"])
	var target: Dictionary = beasts[candidates[rng.randi_range(0, candidates.size() - 1)]]
	var allowed: Array = Bestiary.SPECIES[target["kind"]]["variants"]
	var compatible := elements.filter(func(element: int) -> bool: return element in allowed)
	var variant: int = compatible[rng.randi_range(0, compatible.size() - 1)]
	target["variant"] = variant
	target["corruption_target"] = true
	return variant


static func _pick_species(pool: Array[StringName], weights: Dictionary, total: int, rng: RandomNumberGenerator) -> StringName:
	var roll: int = rng.randi_range(0, total - 1)
	for kind: StringName in pool:
		roll -= int(weights[kind])
		if roll < 0:
			return kind
	return pool.back()


static func validate(catalog: Dictionary = BIOMES) -> Array[String]:
	var errors: Array[String] = []
	var starts: Array[StringName] = WorldGraph.starts()
	for biome_id: Variant in catalog:
		if biome_id not in starts:
			errors.append("Biome inattendu : %s" % str(biome_id))
	for biome_id: StringName in starts:
		var biome: Variant = catalog.get(biome_id)
		if biome is not Dictionary:
			errors.append("Table manquante ou invalide : %s" % biome_id)
			continue
		var weights: Variant = biome.get("species")
		if weights is not Dictionary or weights.size() < 3:
			errors.append("Au moins trois espèces attendues : %s" % biome_id)
		if weights is Dictionary:
			var has_first_tier: bool = false
			for kind: Variant in weights:
				var weight: Variant = weights[kind]
				if not Bestiary.SPECIES.has(kind) or weight is not int or weight <= 0:
					errors.append("Espèce ou poids invalide : %s / %s" % [biome_id, kind])
				elif Bestiary.SPECIES[kind]["tier"] == 0:
					has_first_tier = true
			if not has_first_tier:
				errors.append("Aucune espèce accessible au premier secteur : %s" % biome_id)
		var variants: Variant = biome.get("variants")
		if variants is not Array:
			errors.append("Liste de variantes invalide : %s" % biome_id)
			continue
		var seen: Array[int] = []
		for element: Variant in variants:
			if element is not int or element not in ELEMENTS or element in seen:
				errors.append("Variante invalide ou en double : %s / %s" % [biome_id, element])
			else:
				seen.append(element)
	return errors
