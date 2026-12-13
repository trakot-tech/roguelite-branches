extends RefCounted

const Portal := preload("res://scripts/run/organica_block_portal.gd")


func run(t: Node) -> void:
	const SEED := 0
	const PLAIN := 3
	const HEART := 7
	var model := OrganicaState.begin(SEED)
	var plan := OrganicaLayout.generate(SEED)
	var layout := OrganicaGridLayout.place(plan, SEED)
	var mesh := OrganicaGridTerrain.compile(layout)
	t.check(model != null and not mesh.is_empty(), "CB38 · plan témoin montable")
	if model == null or mesh.is_empty():
		return

	var plain_cell: Vector2i = layout["rooms"][PLAIN]["cells"][0]
	var plain_variant: int = model.room_definition(PLAIN)["room_terrain"]["passage"]
	var plain_grid := OrganicaGridTerrain.cell_grid(mesh, plain_cell, plain_variant)
	var clipped := Vector2(18, 160)
	var center := plain_grid.to_cell(clipped + Vector2.UP)
	t.check(not mesh["openings"][plain_cell].has(Vector2i.LEFT)
		and plain_grid.get_cell(center.x, center.y) == TerrainGrid.AIR
		and plain_grid.get_cell(center.x, center.y + 1) == TerrainGrid.SOLID,
		"CB38 · centre du héros libre et appuyé contre une paroi intacte")
	t.check(not Portal.valid(model, PLAIN, clipped), "CB38 · l’épaule dans la roche suffit à refuser")
	t.check(Portal.valid(model, PLAIN, Vector2(24, 160)), "CB38 · six pixels plus loin, corps libre et appuyé")

	var local := Vector2(32, 160)
	var heart_cell: Vector2i = layout["rooms"][HEART]["cells"][0]
	t.check(mesh["openings"][heart_cell].has(Vector2i.LEFT) and Portal.valid(model, HEART, local),
		"CB38 · l’ancre est réellement sur un raccord du bloc avant la contraction")
	var contracted := not model.announce_contraction(HEART).is_empty() and model.apply_pending(
		{OrganicaState.MAP_HOST_SLOT: {"room": HEART, "feet": Vector2(412, 160)}})
	t.check(contracted, "CB38 · véritable variante de contraction obtenue")
	if not contracted:
		return
	var def := model.room_definition(HEART)
	var variant: int = def["room_terrain"]["passage"]
	var legacy: TerrainGrid = def["terrain"]
	var mounted := OrganicaGridTerrain.cell_grid(mesh, heart_cell, variant)
	t.check(variant >= 2 and not legacy.body_clear(local) and mounted.body_clear(local),
		"CB38 · divergence réelle : roche historique, ouverture raccordée dans le bloc")
	t.check(Portal.valid(model, HEART, local), "CB38 · la validation choisit le vrai bloc plutôt que la roche historique")
	t.check(not Portal.valid(model, HEART, local + Vector2.UP * 4.0), "CB38 · corps libre mais sans appui exact refusé")
	t.check(not Portal.valid(model, HEART, Vector2(2, 160)), "CB38 · corps qui déborde de la case refusé")
	t.check(not Portal.valid(model, HEART, Vector2.INF) and not Portal.valid(model, -1, local),
		"CB38 · pied non fini et salle inexistante refusés")
