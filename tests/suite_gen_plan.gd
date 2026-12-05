extends RefCounted


func run(t: Node) -> void:
	_check_layout(t)
	_check_invalid_connections(t)
	_check_access(t)


func _check_layout(t: Node) -> void:
	var plan: Dictionary = BiomeLayout.build_puits()
	t.check(BiomeLayout.validate(plan).is_empty(), "Plan des Puits : le plan construit est valide")
	t.check(plan["biome_id"] == &"biome_puits" and plan["rooms"] == {
		&"puits_entree": &"entry",
		&"puits_cachot": &"cachot",
		&"puits_descente": &"puits_vertical",
		&"puits_antre": &"boss",
		&"puits_sortie": &"exit",
	}, "Plan des Puits : identifiants stables, salles fixes et deux ambiances")
	t.check(plan["connections"] == [
		[&"puits_entree", &"puits_cachot"],
		[&"puits_cachot", &"puits_descente"],
		[&"puits_descente", &"puits_antre"],
		[&"puits_antre", &"puits_sortie"],
	], "Plan des Puits : un axe continu de l'entrée à la sortie via l'antre")
	var second: Dictionary = BiomeLayout.build_puits()
	t.check(second == plan, "Plan des Puits : deux constructions donnent les mêmes données")
	second["connections"][0][0] = &"refuge"
	second["rooms"].erase(&"puits_cachot")
	t.check(BiomeLayout.build_puits() == plan and BiomeLayout.validate(plan).is_empty(),
		"Plan des Puits : une construction modifiée ne contamine pas les autres")


func _check_invalid_connections(t: Node) -> void:
	var plan: Dictionary = BiomeLayout.build_puits()
	plan["connections"].append([&"puits_cachot", &"a1"])
	t.check(BiomeLayout.validate(plan) == ["Connexion invalide à l'indice 4"],
		"Plan des Puits : un identifiant de secteur historique est refusé comme destination")
	plan["connections"][4] = [&"puits_cachot", &"puits_cachot"]
	t.check(BiomeLayout.validate(plan) == ["Connexion invalide à l'indice 4"],
		"Plan des Puits : une connexion d'une salle vers elle-même est refusée")
	plan["connections"][4] = [&"puits_cachot", &"puits_entree"]
	t.check(BiomeLayout.validate(plan) == ["Connexion en double à l'indice 4"],
		"Plan des Puits : inverser une connexion bidirectionnelle ne crée pas une nouvelle liaison")


func _check_access(t: Node) -> void:
	var plan: Dictionary = BiomeLayout.build_puits()
	plan["connections"][0].reverse()
	t.check(BiomeLayout.validate(plan).is_empty(),
		"Plan des Puits : l'ordre des extrémités d'une liaison ne change pas l'accès")
	plan["rooms"][&"puits_isole"] = &"cachot"
	t.check(BiomeLayout.validate(plan) == ["Salle inaccessible depuis l'entrée : puits_isole"],
		"Plan des Puits : une salle isolée est refusée malgré un axe intact")
	plan["rooms"].erase(&"puits_isole")
	plan["connections"].remove_at(2)
	t.check(BiomeLayout.validate(plan) == [
		"Salle inaccessible depuis l'entrée : puits_antre",
		"Salle inaccessible depuis l'entrée : puits_sortie",
	], "Plan des Puits : l'antre et la sortie reliés entre eux doivent rester accessibles")
	plan = BiomeLayout.build_puits()
	plan["connections"].append([&"puits_cachot", &"puits_sortie"])
	t.check(BiomeLayout.validate(plan) == ["La sortie doit être reliée uniquement à l'antre"],
		"Plan des Puits : une liaison qui contourne l'antre est refusée")
	plan = BiomeLayout.build_puits()
	plan["rooms"].erase(&"puits_antre")
	t.check(BiomeLayout.validate(plan) == ["Salle fixe absente ou invalide : puits_antre"],
		"Plan des Puits : l'antre fixe est obligatoire")
