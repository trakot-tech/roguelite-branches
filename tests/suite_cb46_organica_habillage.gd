extends RefCounted

const Atlas := preload("res://scripts/terrain/organica_flesh_atlas.gd")
const Ripple := preload("res://scripts/visual/organica_contraction_ripple.gd")
const ROOM := 4
const SEED := 51803


func run(t: Node) -> void:
	var old_fx := GameSettings.effects_mode
	GameSettings.effects_mode = 0
	_variants(t)
	await _mounted(t)
	GameSettings.effects_mode = old_fx
	_agony(t)


func _variants(t: Node) -> void:
	var stable := true
	var repeat := 0
	var count := 0
	var banks: Dictionary = {}
	var finishes: Dictionary = {}
	for y: int in range(-27, 38, 5):
		for x: int in range(-128, 128, 2):
			var cell := Vector2i(x, y)
			var finish := Atlas.finish_for(cell, Atlas.Role.SURFACE, false, false)
			var left := Atlas.atlas_cell(cell, Atlas.Role.SURFACE, finish)
			var right := Atlas.atlas_cell(cell + Vector2i.RIGHT, Atlas.Role.SURFACE,
				Atlas.finish_for(cell + Vector2i.RIGHT, Atlas.Role.SURFACE, false, false))
			var later := Atlas.atlas_cell(cell + Vector2i(64, 0), Atlas.Role.SURFACE, finish)
			stable = stable and left == Atlas.atlas_cell(cell, Atlas.Role.SURFACE, finish) \
				and left.y == 0 and right.x == left.x + 1 and right.y == left.y
			repeat += int(left == later)
			count += 1
			banks[left.x >> 1] = true
			finishes[finish] = true
	t.check(stable and banks.size() == 4 and finishes.size() == 3 and repeat < count / 2.0,
		"CB46 : quatre vraies paires, trois finitions de fond et moins de 50 % de répétition à 64 cellules")
	var painted := TerrainSkin.new()
	t.add_child(painted)
	var grid := TerrainGrid.new(10, 9, TerrainGrid.AIR)
	for y: int in range(2, 7):
		for x: int in range(2, 7):
			grid.set_cell(x, y, TerrainGrid.SOLID)
	grid.set_cell(5, 1, TerrainGrid.ONE_WAY)
	painted.build(grid, true)
	var l := painted.solid_layer
	t.check(l.get_cell_alternative_tile(Vector2i(2, 2)) == Atlas.Finish.LEFT_CORNER
		and l.get_cell_alternative_tile(Vector2i(6, 2)) == Atlas.Finish.RIGHT_CORNER
		and l.get_cell_alternative_tile(Vector2i(2, 4)) == Atlas.Finish.LEFT_WALL
		and l.get_cell_alternative_tile(Vector2i(6, 4)) == Atlas.Finish.RIGHT_WALL
		and l.get_cell_atlas_coords(Vector2i(4, 6)).y == Atlas.Role.CEILING
		and l.get_cell_atlas_coords(Vector2i(5, 1)).y == Atlas.Role.PLATFORM
		and l.get_cell_source_id(Vector2i(0, 0)) == -1 and not l.collision_enabled,
		"CB46 : les vrais TileMap attribuent murs, coins, plafond et tablier sans épaissir l’air")
	painted.queue_free()


func _mounted(t: Node) -> void:
	var model := OrganicaState.begin(SEED)
	var host := OrganicaBlockMount.new()
	var guest := OrganicaBlockMount.new()
	t.add_child(host)
	t.add_child(guest)
	var setup := host.setup(model) and host.show_room(ROOM) and guest.setup_replica(model.run_seed()) \
		and guest.mount_replica(OrganicaBlockWire.descriptor(model, host.layout, ROOM))
	t.check(setup, "CB46 : montage exact hôte et réplique avec des données identiques")
	if not setup:
		host.queue_free()
		guest.queue_free()
		return
	var before := host.primary_skin(ROOM)
	var before_spec := OrganicaBlockWire.descriptor(model, host.layout, ROOM)
	var grid_before := before.grid.checksum()
	var host_zone := host.zone_node(ROOM)
	var guest_zone := guest.zone_node(ROOM)
	t.check(_appearance(host, ROOM) == _appearance(guest, ROOM)
		and host_zone.get_node_or_null("ContractionVisual") == null
		and guest_zone.get_node_or_null("ContractionVisual") == null,
		"CB46 : même choix de tuiles dans les deux montages, aucun effet au premier chargement")
	var announced := model.announce_contraction(ROOM)
	t.check(not announced.is_empty() and host.primary_skin(ROOM).grid.checksum() == grid_before
		and host_zone.get_node_or_null("ContractionVisual") == null,
		"CB46 : aucune onde, collision ou mutation au simple signal d’annonce")
	var staged := model.stage_duo_contraction({1: {"room": ROOM,
		"feet": model.room_definition(ROOM)["entries"]["arrival"]}})
	var applied := not staged.is_empty() and host.can_apply_terrain_variant_changes() and host.show_room(ROOM)
	var rip: Node2D = host_zone.get_node_or_null("ContractionVisual")
	var replica := guest.mount_replica(OrganicaBlockWire.descriptor(model, host.layout, ROOM))
	var guest_rip: Node2D = guest_zone.get_node_or_null("ContractionVisual")
	t.check(applied and replica and host.primary_skin(ROOM) != before
		and host.primary_skin(ROOM).grid.checksum() != grid_before
		and _appearance(host, ROOM) == _appearance(guest, ROOM)
		and rip != null and guest_rip != null
		and rip._points == guest_rip._points and not rip._points.is_empty() and rip.get_child_count() == 0,
		"CB46 : même commit terrain et mêmes ancrages d’onde, aucun collider ajouté")
	if rip != null and guest_rip != null:
		t.check(host.show_room(ROOM) and host_zone.get_node_or_null("ContractionVisual") == rip
			and Ripple.DURATION < 1.0 and Ripple.envelope(0.0) == 0.0 and Ripple.envelope(0.5) == 1.0
			and Ripple.envelope(1.0) == 0.0,
			"CB46 : recentrage sans répétition, enveloppe progressive inférieure à une seconde")
		rip._process(Ripple.DURATION)
		guest_rip._process(Ripple.DURATION)
		await t.get_tree().process_frame
		await t.get_tree().process_frame
		t.check(not is_instance_valid(rip) and not is_instance_valid(guest_rip),
			"CB46 : les deux effets disparaissent automatiquement")
	var join := OrganicaBlockMount.new()
	t.add_child(join)
	var after_spec := OrganicaBlockWire.descriptor(model, host.layout, ROOM)
	t.check(join.setup_replica(model.run_seed()) and join.mount_replica(after_spec)
		and join.zone_node(ROOM).get_node_or_null("ContractionVisual") == null,
		"CB46 : une réplique rejoignant après contraction ne rejoue pas l’onde")
	join.queue_free()
	GameSettings.effects_mode = 2
	var no_fx := OrganicaBlockMount.new()
	t.add_child(no_fx)
	t.check(no_fx.setup_replica(model.run_seed()) and no_fx.mount_replica(before_spec)
		and no_fx.primary_skin(ROOM).grid.checksum() == grid_before and no_fx.mount_replica(after_spec)
		and no_fx.primary_skin(ROOM).grid.checksum() != grid_before
		and no_fx.zone_node(ROOM).get_node_or_null("ContractionVisual") == null,
		"CB46 : effets désactivés, même vraie mutation et aucun nœud d’effet")
	no_fx.queue_free()
	guest.queue_free()
	host.queue_free()


func _appearance(m: OrganicaBlockMount, id: int) -> Array:
	var result: Array = []
	for terrain: TerrainSkin in m._zones[id]["terrain"]:
		var tiles := terrain.solid_layer
		var used := tiles.get_used_cells()
		used.sort()
		for coord: Vector2i in used:
			result.append([terrain.position, coord, tiles.get_cell_atlas_coords(coord), tiles.get_cell_alternative_tile(coord)])
	return result


func _agony(t: Node) -> void:
	var idle := OrganicaAmbience.agony_width(1.7, 0, 1.0)
	var first := OrganicaAmbience.agony_width(0.39, 0, 1.0)
	var second := OrganicaAmbience.agony_width(1.05, 0, 1.0)
	var reduced := OrganicaAmbience.agony_width(0.39, 0, 0.4)
	var off := OrganicaAmbience.agony_width(0.39, 0, 0.0)
	t.check(first > second and second - idle >= 2.5 and first - idle >= 3.8
		and reduced > idle and reduced < second and off == idle
		and idle > OrganicaAmbience.pulse_width(2, 0.0, 0.0)
		and OrganicaAmbience.agony_width(0.0, 0, 1.0) == OrganicaAmbience.agony_width(2.45, 0, 1.0)
		and OrganicaAmbience.agony_width(0.39, 2, 1.0) < first,
		"CB46 : double battement en épaisseur, repos, effet réduit et niveau statique sans son")
