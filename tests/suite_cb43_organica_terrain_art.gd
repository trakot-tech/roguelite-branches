extends RefCounted

const ARENA := preload("res://scenes/arena/test_arena.tscn")
const SEED := 51803
const ATLAS := TerrainSkin.BOWEL_TILES
const LEGACY_ATLAS := TerrainSkin.ORGANICA_TILES


func run(t: Node) -> void:
	var path := ATLAS if ResourceLoader.exists(ATLAS, "Texture2D") else LEGACY_ATLAS
	if not ResourceLoader.exists(path, "Texture2D"):
		var fallback := TerrainSkin.new()
		t.add_child(fallback)
		fallback.build(OrganicaTerrain._carve(0), true)
		t.check(not _uses_organica_atlas(fallback) and not fallback.solid_layer.get_used_cells().is_empty(),
			"CB43 terrain : atlas absent, secours procédural réellement construit")
		await t._cleanup(fallback)
		return
	var atlas := load(path) as Texture2D
	var detailed := path == ATLAS
	var expected_size := Vector2(64, 32) if detailed else Vector2(48, 16)
	t.check(atlas != null and atlas.get_size() == expected_size,
		"CB43 terrain : atlas actif réellement importé (%s)" % expected_size)
	if atlas == null:
		return
	await _roles(t, atlas, detailed)
	await _mounted(t, path)
	await _room(t, path)


func _roles(t: Node, atlas: Texture2D, detailed: bool) -> void:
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
	var atlas_path := atlas.resource_path
	var all_roles := true
	if detailed:
		# Expected rows are authored atlas layout, not the production selector.
		all_roles = _role_cell(painted, Vector2i(2, 3), atlas_path, 0) \
			and _role_cell(painted, Vector2i(3, 4), atlas_path, 1) \
			and _role_cell(painted, Vector2i(2, 5), atlas_path, 1) \
			and _role_cell(painted, Vector2i(2, 6), atlas_path, 2) \
			and _role_cell(painted, Vector2i(4, 1), atlas_path, 3) \
			and _role_cell(painted, Vector2i(5, 1), atlas_path, 3)
		var left := painted.solid_layer.get_cell_atlas_coords(Vector2i(4, 1))
		var right := painted.solid_layer.get_cell_atlas_coords(Vector2i(5, 1))
		all_roles = all_roles and right.x == left.x + 1
	else:
		for cell: Vector2i in [Vector2i(2, 3), Vector2i(3, 4), Vector2i(2, 5), Vector2i(4, 1), Vector2i(5, 1)]:
			all_roles = all_roles and _cell_uses_atlas(painted, cell, atlas_path)
		all_roles = all_roles \
			and painted.solid_layer.get_cell_atlas_coords(Vector2i(2, 3)) == Vector2i(0, 0) \
			and painted.solid_layer.get_cell_atlas_coords(Vector2i(3, 4)) == Vector2i(1, 1) \
			and painted.solid_layer.get_cell_atlas_coords(Vector2i(2, 5)) == Vector2i(2, 1) \
			and painted.solid_layer.get_cell_atlas_coords(Vector2i(4, 1)) == Vector2i(4, 0) \
			and painted.solid_layer.get_cell_atlas_coords(Vector2i(5, 1)) == Vector2i(5, 0)
	t.check(all_roles and painted.solid_layer.get_cell_source_id(Vector2i(0, 0)) == -1,
		"CB43 terrain : dessus, remplissage, plafond, tablier et air sélectionnent les cases attendues")
	t.check(_uses_atlas(painted, atlas_path) and not _uses_organica_atlas(legacy)
		and not painted.solid_layer.collision_enabled and painted.solid_layer.tile_set.get_physics_layers_count() == 0
		and before == [g.checksum(), g.style, g.merged_rects(TerrainGrid.SOLID), g.one_way_rects()],
		"CB43 terrain : source visuelle isolée, grille intacte et TileSet sans collisions")
	var enabled := TerrainSkin.painted_enabled
	TerrainSkin.painted_enabled = false
	var fallback := TerrainSkin.new()
	t.add_child(fallback)
	fallback.build(g, true)
	TerrainSkin.painted_enabled = enabled
	t.check(not _uses_organica_atlas(fallback) and fallback.solid_layer.get_used_cells().size() == legacy.solid_layer.get_used_cells().size(),
		"CB43 terrain : le secours procédural habille les mêmes cases")
	await t._cleanup(painted)
	await t._cleanup(legacy)
	await t._cleanup(fallback)


func _mounted(t: Node, path: String) -> void:
	var model := OrganicaState.begin(SEED)
	var mount := OrganicaBlockMount.new()
	t.add_child(mount)
	var initial: bool = mount.setup(model) and mount.show_room(model.entry_room())
	var actual: Dictionary = {}
	var both := false
	if initial:
		var resident := mount.zone_ids()
		both = resident.size() > 1
		for id: int in resident:
			var skin := mount.primary_skin(id)
			var physical := _physical_layout(skin)
			actual[id] = physical
			both = both and _uses_atlas(skin, path) and not physical.is_empty() \
				and skin.get_children().any(func(child: Node) -> bool:
					return child is StaticBody2D and child.collision_layer == Combat.WORLD_MASK)
	await t._cleanup(mount)
	var enabled := TerrainSkin.painted_enabled
	TerrainSkin.painted_enabled = false
	var control := OrganicaBlockMount.new()
	var control_model := OrganicaState.begin(SEED)
	t.add_child(control)
	var control_ready: bool = control.setup(control_model) and control.show_room(control_model.entry_room())
	TerrainSkin.painted_enabled = enabled
	var expected: Dictionary = {}
	if control_ready:
		for id: int in control.zone_ids():
			expected[id] = _physical_layout(control.primary_skin(id))
	t.check(initial and both and control_ready and actual == expected,
		"CB43 terrain : atlas dans les zones résidentes, sans modifier leurs corps de collision")
	await t._cleanup(control)


func _room(t: Node, path: String) -> void:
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
	var legacy := not _uses_organica_atlas(arena.terrain_skin)
	arena.world.world_seed = SEED
	arena.run["biome"] = String(WorldGraph.ORGANICA_ID)
	arena.run[WorldGraph.EXTENDED_FIELD] = WorldGraph.EXTENDED_VERSION
	arena.load_sector(&"organica_0", "arrival")
	await t._frames(3)
	t.check(legacy and arena.encounter == &"organica_0" and arena.organica_block_mount == null and _uses_atlas(arena.terrain_skin, path),
		"CB43 terrain : vraie salle hors bloc habillée, Refuge non modifié")
	await t._cleanup(arena)


func _uses_organica_atlas(skin: TerrainSkin) -> bool:
	return _uses_atlas(skin, ATLAS) or _uses_atlas(skin, LEGACY_ATLAS)


func _uses_atlas(skin: TerrainSkin, path: String) -> bool:
	if not is_instance_valid(skin) or not is_instance_valid(skin.solid_layer):
		return false
	for cell: Vector2i in skin.solid_layer.get_used_cells():
		if _cell_uses_atlas(skin, cell, path):
			return true
	return false


func _cell_uses_atlas(skin: TerrainSkin, cell: Vector2i, path: String) -> bool:
	var id := skin.solid_layer.get_cell_source_id(cell)
	if id < 0:
		return false
	var source := skin.solid_layer.tile_set.get_source(id) as TileSetAtlasSource
	return source != null and source.texture != null and source.texture.resource_path == path \
		and source.texture_region_size == Vector2i(8, 8) and source.has_tile(skin.solid_layer.get_cell_atlas_coords(cell))


func _role_cell(skin: TerrainSkin, cell: Vector2i, path: String, row: int) -> bool:
	var tile := skin.solid_layer.get_cell_atlas_coords(cell)
	return _cell_uses_atlas(skin, cell, path) and tile.y == row \
		and tile.x >= 0 and tile.x < 8 and posmod(tile.x, 2) == posmod(cell.x, 2)


func _physical_layout(skin: TerrainSkin) -> Array:
	var layout: Array = []
	for child: Node in skin.get_children():
		var body := child as StaticBody2D
		if body == null:
			continue
		for node: Node in body.get_children():
			var collision := node as CollisionShape2D
			if collision != null and collision.shape is RectangleShape2D:
				var rectangle := collision.shape as RectangleShape2D
				layout.append([body.position + collision.position, rectangle.size, body.collision_layer,
					body.collision_mask, collision.one_way_collision, collision.one_way_collision_margin, collision.disabled])
	return layout
