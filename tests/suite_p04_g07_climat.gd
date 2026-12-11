extends RefCounted
## P04 · G07 (essai TestArena.p04_climate, coupé par défaut) : météo de décor de la région.
## Recette G07 « Climat » : effets désactivés -> rien de dessiné, le jeu reste lisible ; même graine -> même météo ;
## plafond de 48 particules ; aucune collision ; interrupteur coupé -> aucun calque.

const ARENA_SCENE := preload("res://scenes/arena/test_arena.tscn")

var t: Node


func run(runner: Node) -> void:
	t = runner
	var mode: int = GameSettings.effects_mode
	_choix()
	_effets()
	await _arene()
	GameSettings.effects_mode = mode


func _choix() -> void:
	GameSettings.effects_mode = 0
	var rect := Rect2(0, 0, 640, 360)
	var a := ClimateLayer.new()
	var b := ClimateLayer.new()
	var ok_a: bool = a.setup(&"biome_cretes", 777, rect)
	var ok_b: bool = b.setup(&"biome_cretes", 777, rect)
	t.check(ok_a and ok_b and a.condition == b.condition and a.wind == b.wind and a.condition.begins_with("rb2_env_0"),
		"G07 · même graine : même météo et même sens du vent chez l'hôte et chez l'invité (%s)" % a.condition)
	var seen: Dictionary = {}
	for seed_value: int in 40:
		var c := ClimateLayer.new()
		c.setup(&"biome_foret", seed_value, rect)
		seen[c.condition] = true
		c.free()
	t.check(seen.size() >= 2 and not seen.has(&"rb2_env_12"),
		"G07 · la Forêt varie selon la graine, jamais la pulsation d'Organica (expérimentale) %s" % [seen.keys()])
	var none := ClimateLayer.new()
	t.check(not none.setup(&"biome_organica", 1, rect) and not none.setup(&"", 1, rect),
		"G07 · Organica et un secteur sans région : pas de météo")
	t.check(a.particle_count() <= ClimateLayer.MAX_PARTICLES and a.get_child_count() == 0,
		"G07 · au plus 48 particules, aucun corps ni zone de collision (%d)" % a.particle_count())
	for n: ClimateLayer in [a, b, none]:
		n.free()


func _effets() -> void:
	var rect := Rect2(0, 0, 640, 360)
	var counts: Array[int] = []
	for m: int in 3:
		GameSettings.effects_mode = m
		var c := ClimateLayer.new()
		c.setup(&"biome_puits", 12345, rect)
		counts.append(c.particle_count())
		c.free()
	t.check(counts == [48, 19, 0],
		"G07 · effets normaux, réduits, désactivés : 48, 19 puis 0 particule %s" % [counts])
	GameSettings.effects_mode = 0


func _arene() -> void:
	var off: TestArena = await _start(false)
	t.check(off.climate_layer == null, "G07 · interrupteur coupé : aucune météo au Refuge (jeu actuel)")
	off.queue_free()
	await t.get_tree().process_frame
	var on: TestArena = await _start(true)
	t.check(on.climate_layer != null and on.climate_layer.condition == &"rb2_env_11" and on.climate_layer.get_parent() == on.level,
		"G07 · essai allumé : la lueur du feu du Refuge est posée derrière les acteurs (%s)"
		% [on.climate_layer.condition if on.climate_layer != null else &"aucune"])
	on.queue_free()
	await t.get_tree().process_frame


func _start(climate: bool) -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.generated_routes = false
	arena.dug_sites_enabled = false
	arena.p04_climate = climate
	(arena.get_node("Hero") as Hero).use_device_input = false
	t.add_child(arena)
	await t._frames(2)
	return arena
