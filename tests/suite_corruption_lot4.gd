extends RefCounted


func run(t: Node) -> void:
	# Codec de la méta seul, sans charger de secteur ni lancer une expédition.
	var arena := TestArena.new()
	arena.hud = Hud.new()
	arena.run = {
		"corruption": 30,
		"biome_gold": 15,
		TestArena.CORRUPTION_PAID: {"biome_puits/a1": true},
		TestArena.ROUTE_ENCOUNTERS: {"biome_puits/a1": {}},
	}
	var current := arena.meta()
	var wire_run: Dictionary = current.get("run", {})
	var score: Variant = wire_run.get("corruption", -1)
	var balance: Variant = wire_run.get("biome_gold", -1)
	t.check(score is int and score == 30 and balance is int and balance == 15
		and not wire_run.has(TestArena.CORRUPTION_PAID) and not wire_run.has(TestArena.ROUTE_ENCOUNTERS)
		and arena.run.has(TestArena.CORRUPTION_PAID) and arena.run.has(TestArena.ROUTE_ENCOUNTERS),
		"Corruption duo : la méta expose les totaux et garde les reçus et compositions chez l’hôte")

	var legacy := current.duplicate(true)
	var legacy_run: Dictionary = legacy.get("run", {})
	legacy_run.erase("corruption")
	arena._apply_meta_now(current)
	t.check(arena.run_corruption() == 30, "Corruption duo : lecture du compteur transmis")
	arena._apply_meta_now(legacy)
	t.check(arena.run_corruption() == 0, "Corruption duo : une méta sans compteur se lit à zéro")
	legacy_run["corruption"] = "30"
	arena._apply_meta_now(legacy)
	t.check(arena.run_corruption() == 0, "Corruption duo : un compteur de type inattendu se lit à zéro")
	arena.hud.free()
	arena.free()
