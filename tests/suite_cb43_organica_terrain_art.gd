extends RefCounted

const ARENA := preload("res://scenes/arena/test_arena.tscn")
const SEED := 51803
const ATLAS := TerrainSkin.ORGANICA_TILES


func run(t: Node) -> void:
	if not ResourceLoader.exists(ATLAS):
		var fallback := TerrainSkin.new()
		t.add_child(fallback)
		fallback.build(OrganicaTerrain._carve(0), true)
		t.check(not _uses_atlas(fallback) and not fallback.solid_layer.get_used_cells().is_empty(),
			"CB43 terrain : atlas absent, secours procédural réellement construit")
		await t._cleanup(fallback)
		return
	var atlas := load(ATLAS) as Texture2D
	t.check(atlas != null and atlas.get_size() == Vector2(48, 16), "CB43 terrain : atlas 48×16 réellement importé")
	if atlas == null:
		return
	await _roles(t, atlas)
	await _mounted(t)
	await _room(t)


func _roles(t: Node, atlas: Texture2D) -> void:
	var g := TerrainGrid.new(10, 9, TerrainGrid.AIR)
	g.style = &"puits" # le style des données et ses empreintes ne changent pas
	for y: int in range(3, 7):
		for x: int in range(2, 8):
			g.set_cell(x, y, TerrainGrid.SOLID)
	g.set_cell(4, 1, TerrainGrid.ONE_WAY)
	g.set_cell(5, 1, TerrainGrid.ONE_WAY)
	var before := [g.checksum(), g.style, g.merged_rects(TerrainGrid.SOLID), g.one_way_rects()]
	var painted := TerrainSkin.new()
	var legacy := TerrainSkin.new()
	t.add_child(painted)
	t.add_child(legacy)
	painted.build(g, true)
	legacy.build(g)
	var source_id := painted.solid_layer.get_cell_source_id(Vector2i(2, 3))
	var source := painted.solid_layer.tile_set.get_source(source_id) as TileSetAtlasSource
	t.check(source != null and source.texture == atlas and source.texture_region_size == Vector2i(8, 8)
		and painted.solid_layer.get_cell_atlas_coords(Vector2i(2, 3)) == Vector2i(0, 0)
		and painted.solid_layer.get_cell_atlas_coords(Vector2i(3, 4)) == Vector2i(1, 1)
		and painted.solid_layer.get_cell_atlas_coords(Vector2i(2, 5)) == Vector2i(2, 1)
		and painted.solid_layer.get_cell_atlas_coords(Vector2i(4, 1)) == Vector2i(4, 0)
		and painted.solid_layer.get_cell_atlas_coords(Vector2i(5, 1)) == Vector2i(5, 0)
		and painted.solid_layer.get_cell_source_id(Vector2i(0, 0)) == -1,
		"CB43 terrain : dessus, remplissage, tablier et air sélectionnent les quarts réels sans débord")
	t.check(_uses_atlas(painted) and not _uses_atlas(legacy) and not painted.solid_layer.collision_enabled
		and painted.solid_layer.tile_set.get_physics_layers_count() == 0
		and painted.get_child_count() == 4 and legacy.get_child_count() > painted.get_child_count()
		and before == [g.checksum(), g.style, g.merged_rects(TerrainGrid.SOLID), g.one_way_rects()],
		"CB43 terrain : source visuelle isolée, grille, style logique et collisions identiques")
	var enabled := TerrainSkin.painted_enabled
	TerrainSkin.painted_enabled = false
	var fallback := TerrainSkin.new()
	t.add_child(fallback)
	fallback.build(g, true)
	TerrainSkin.painted_enabled = enabled
	t.check(not _uses_atlas(fallback) and fallback.solid_layer.get_used_cells().size() == legacy.solid_layer.get_used_cells().size(),
		"CB43 terrain : le secours procédural habille les mêmes cases")
	await t._cleanup(painted)
	await t._cleanup(legacy)
	await t._cleanup(fallback)


func _mounted(t: Node) -> void:
	var model := OrganicaState.begin(SEED)
	var mount := OrganicaBlockMount.new()
	t.add_child(mount)
	var initial: bool = mount.setup(model) and mount.show_room(model.entry_room())
	var both := false
	if initial:
		var resident := mount.zone_ids()
		both = resident.size() > 1
		for id: int in resident:
			var skin := mount.primary_skin(id)
			both = both and _uses_atlas(skin) and skin.get_children().any(func(child: Node) -> bool:
				return child is StaticBody2D and child.collision_layer == Combat.WORLD_MASK)
	t.check(initial and both, "CB43 terrain : vraies zones résidentes utilisent le nouvel atlas et leurs vrais corps de collision")
	await t._cleanup(mount)


func _room(t: Node) -> void:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = true
	arena.organica_rooms = true
	arena.auto_respawn = false
	arena.net_config = {"net_test": true, "save_dir": "", "guide": false}
	(arena.get_node("Hero") as Hero).use_device_input = false
	t.add_child(arena)
	await t._frames(2)
	var legacy := not _uses_atlas(arena.terrain_skin)
	arena.world.world_seed = SEED
	arena.run["biome"] = String(WorldGraph.ORGANICA_ID)
	arena.run[WorldGraph.EXTENDED_FIELD] = WorldGraph.EXTENDED_VERSION
	arena.load_sector(&"organica_0", "arrival")
	await t._frames(3)
	t.check(legacy and arena.encounter == &"organica_0" and arena.organica_block_mount == null and _uses_atlas(arena.terrain_skin),
		"CB43 terrain : vraie salle hors bloc habillée, Refuge non modifié")
	await t._cleanup(arena)


func _uses_atlas(skin: TerrainSkin) -> bool:
	if not is_instance_valid(skin) or not is_instance_valid(skin.solid_layer):
		return false
	var ts := skin.solid_layer.tile_set
	for i: int in ts.get_source_count():
		var source := ts.get_source(ts.get_source_id(i)) as TileSetAtlasSource
		if source != null and source.texture != null and source.texture.resource_path == ATLAS:
			return true
	return false
