extends RefCounted


func run(t: Node) -> void:
	t.check(BiomeFauna.validate().is_empty(), "Faune V4 : catalogue valide")
	var invalid: Dictionary = BiomeFauna.BIOMES.duplicate(true)
	invalid[&"biome_puits"]["species"][&"rat_geant"] = 0
	invalid[&"biome_cretes"]["species"][&"inconnue"] = 1
	invalid[&"biome_foret"]["variants"].append(Beast.Variant.ELITE)
	t.check(BiomeFauna.validate(invalid).size() == 3, "Faune V4 : poids nul, espèce inconnue et élite détectés")

	var spots: Array[Vector2] = []
	for index: int in 32:
		spots.append(Vector2(100 * index, 200))
	var small: Array[Vector2] = [spots[0], spots[1], spots[2]]
	var before: Array[Vector2] = spots.duplicate()
	var legacy: Dictionary = Bestiary.compose(spots, 2, 1234, 90)
	var legacy_species: Dictionary = Bestiary.SPECIES.duplicate(true)
	var legacy_enabled: bool = Bestiary.enabled
	for biome_id: StringName in WorldGraph.starts():
		_check_biome(t, biome_id, spots, small)
	t.check(spots == before, "Faune V4 : postes source conservés")
	t.check(Bestiary.SPECIES == legacy_species and Bestiary.enabled == legacy_enabled
		and Bestiary.compose(spots, 2, 1234, 90) == legacy, "Faune V4 : le tirage historique reste intact")
	_check_invalid_data(t, spots, small)


func _check_biome(t: Node, biome_id: StringName, spots: Array[Vector2], small: Array[Vector2]) -> void:
	var biome: Dictionary = BiomeFauna.BIOMES[biome_id]
	var species: Dictionary = biome["species"]
	var variants: Array = biome["variants"]
	var catalog_ok: bool = species.size() >= 3
	for kind: StringName in species:
		catalog_ok = catalog_ok and Bestiary.SPECIES.has(kind)
	t.check(catalog_ok, "Faune V4 : espèces existantes dans %s" % biome_id)
	var deterministic: bool = true
	var capped: bool = true
	var reaches_cap: bool = false
	var keeps_grunt: bool = true
	var variants_ok: bool = true
	var saw_element: bool = false
	var species_ok: bool = true
	var seen_species: Dictionary = {}
	for seed_value: int in 128:
		var depth: int = 1 + seed_value % 4
		var result: Dictionary = BiomeFauna.compose(biome_id, spots, depth, seed_value)
		var beasts: Array = result["beasts"]
		var short_result: Dictionary = BiomeFauna.compose(biome_id, small, depth, seed_value)
		deterministic = deterministic and result == BiomeFauna.compose(biome_id, spots, depth, seed_value)
		capped = capped and beasts.size() <= Bestiary.MAX_BEASTS
		reaches_cap = reaches_cap or beasts.size() == Bestiary.MAX_BEASTS
		keeps_grunt = keeps_grunt and not result["grunts"].is_empty() and not short_result["grunts"].is_empty()
		for beast: Dictionary in beasts:
			var kind: StringName = beast["kind"]
			var variant: int = beast["variant"]
			var entry: Dictionary = Bestiary.SPECIES.get(kind, {})
			species_ok = species_ok and species.has(kind) and int(entry.get("tier", 99)) <= depth - 1
			seen_species[kind] = true
			if variant != Beast.Variant.NORMAL:
				saw_element = true
				variants_ok = variants_ok and variant != Beast.Variant.ELITE and variants.has(variant) \
					and entry.get("variants", []).has(variant)
	t.check(deterministic, "Faune V4 : tirage reproductible dans %s" % biome_id)
	t.check(capped and reaches_cap, "Faune V4 : plafond atteint et respecté dans %s" % biome_id)
	t.check(keeps_grunt, "Faune V4 : fantassin gardé dès trois postes dans %s" % biome_id)
	t.check(saw_element and variants_ok, "Faune V4 : variantes du biome et de l’espèce, aucun élite dans %s" % biome_id)
	t.check(species_ok and seen_species.size() == species.size(), "Faune V4 : espèces du biome et du palier dans %s" % biome_id)


func _check_invalid_data(t: Node, spots: Array[Vector2], small: Array[Vector2]) -> void:
	for unknown: Variant in [&"biome_inconnu", WorldGraph.FINAL_ID, null, 42]:
		t.check(BiomeFauna.compose(unknown, spots, 10, 0) == {"grunts": spots, "beasts": [], "horde": false},
			"Faune V4 : tous les postes restent aux fantassins pour %s" % str(unknown))
	var mixed: Array = [small[0], null, small[1], Vector2(INF, 0), small[2], "invalide"]
	var id: StringName = &"biome_puits"
	t.check(BiomeFauna.compose(id, mixed, -100, -42) == BiomeFauna.compose(id, small, 1, -42),
		"Faune V4 : postes invalides écartés et profondeur négative ramenée au premier palier")
	t.check(BiomeFauna.compose(id, small, 100, -42) == BiomeFauna.compose(id, small, 4, -42),
		"Faune V4 : grande profondeur ramenée au dernier palier")
	t.check(BiomeFauna.compose(id, [], 1, 0) == {"grunts": [], "beasts": [], "horde": false},
		"Faune V4 : secteur vide")
