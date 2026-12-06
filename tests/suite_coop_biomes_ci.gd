extends RefCounted

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const DRIVER: GDScript = preload("res://tests/net_test_driver.gd")


func run(t: Node) -> void:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.net_config = {"net_test": true}
	t.add_child(arena)
	arena.net.mode = NetSync.Mode.HOST
	arena.coop_biomes_active = true
	arena.world.world_seed = 12345
	arena.run["biome"] = String(BiomeLayout.PUITS)
	arena.run["puits_layout_version"] = BiomeLayout.MERCHANT_VERSION
	arena.run["puits_descent"] = SectorBuilder.draw_puits_descent(
		arena.world.world_seed, int(arena.run.get("expedition", 0)))

	var driver := DRIVER.new()
	driver.arena = arena
	driver._pin_gold_encounter(BiomeLayout.CACHOT, Vector2(320, 320))
	driver.free()
	var bestiary_before := Bestiary.enabled
	Bestiary.enabled = false
	arena.load_sector(BiomeLayout.CACHOT, "arrival")
	t.check(arena.encounter == BiomeLayout.CACHOT and _encounter_counts(arena) == Vector2i(1, 0),
		"CI coop V4 : bestiaire désactivé, le Cachot utilise son fantassin de base")
	Bestiary.enabled = true
	arena.load_sector(BiomeLayout.CACHOT, "arrival")
	t.check(arena.encounter == BiomeLayout.CACHOT and _encounter_counts(arena) == Vector2i(1, 1),
		"CI coop V4 : bestiaire actif, le Cachot instancie le fantassin et la cible préparés par le pilote")

	Bestiary.enabled = bestiary_before
	arena.net.mode = NetSync.Mode.SOLO
	await t._cleanup(arena)


func _encounter_counts(arena: TestArena) -> Vector2i:
	var counts := Vector2i.ZERO
	for actor: Node in arena.actors.get_children():
		if not is_instance_valid(actor):
			continue
		if actor is Grunt:
			counts.x += 1
		elif actor is Beast and actor.corruption_target:
			counts.y += 1
	return counts
