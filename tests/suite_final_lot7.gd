extends RefCounted

const ARENA := preload("res://scenes/arena/test_arena.tscn")


func run(t: Node) -> void:
	var route := FumeeExport.final_itinerary()
	t.check(route == [
		SectorDefs.START, BiomeLayout.ENTRY, BiomeLayout.CACHOT, BiomeLayout.DESCENTE,
		BiomeLayout.BOSS, BiomeLayout.EXIT, BiomeLayout.CRETES_ENTRY, BiomeLayout.CRETES_RAMPARTS,
		BiomeLayout.CRETES_PASSAGE, BiomeLayout.CRETES_BOSS, BiomeLayout.CRETES_EXIT,
		BiomeLayout.FORET_ENTRY, BiomeLayout.FORET_ROOTS, BiomeLayout.FORET_PASSAGE,
		BiomeLayout.FORET_BOSS, BiomeLayout.FORET_EXIT, BiomeLayout.FINAL_ROOM, SectorDefs.START],
		"Final 7 : le robot traverse les trois biomes et la Retenue avant de revenir au Refuge")

	var context := {"biome_id": BiomeLayout.FORET, "defeated_boss_id": &"boss_esprit",
		"completed_biomes": [String(BiomeLayout.PUITS), String(BiomeLayout.CRETES)]}
	t.check(not WorldGraph.can_travel(BiomeLayout.FORET, WorldGraph.FINAL_ID, context),
		"Final 7 : une reprise sans champ d’ouverture conserve sa fin")
	context[WorldGraph.FINAL_ACCESS] = false
	t.check(not WorldGraph.can_travel(BiomeLayout.FORET, WorldGraph.FINAL_ID, context),
		"Final 7 : une expédition explicitement fermée conserve sa fin")
	context[WorldGraph.FINAL_ACCESS] = true
	t.check(WorldGraph.can_travel(BiomeLayout.FORET, WorldGraph.FINAL_ID, context),
		"Final 7 : la troisième victoire ouvre la Retenue pour une nouvelle expédition")

	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = true
	arena.net_config = {"net_test": true}
	var tree := t.get_tree() as SceneTree
	var auto_quit := tree.auto_accept_quit
	t.add_child(arena)
	t.check(WorldGraph.final_enabled(arena.run) and WorldGraph.final_enabled(arena.world_map_context())
		and not arena.experimental_biomes and not arena.can_travel_world_map(WorldGraph.FINAL_ID),
		"Final 7 : le Refuge public affiche la Retenue verrouillée dès le départ")
	await t._cleanup(arena)
	tree.auto_accept_quit = auto_quit
