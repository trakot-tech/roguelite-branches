class_name OrganicaBlockPortal
extends RefCounted
## Contrôle du pied EXACT transmis à _place_team, dans les mêmes cases / variante
## que les collisions montées. Ce contrôle n'invente pas de point de substitution.

const FLOOR_EPS := 0.5
const HALF_WIDTH := 6.0 # RectangleShape2D_body dans hero.tscn
const HEIGHT := 28.0


static func valid(model: OrganicaState, room_id: int, local_feet: Vector2) -> bool:
	if model == null or room_id < 0 or not local_feet.is_finite():
		return false
	var def := model.room_definition(room_id)
	var variant: int = def.get("room_terrain", {}).get("passage", -1)
	if variant < 0:
		return false
	var seed := model.run_seed()
	# Comme le montage et sa réplique : géométrie des coutures depuis le plan
	# canonique. Le sens des valves ne perce aucun bord ; seule la variante change.
	var layout := OrganicaGridLayout.place(OrganicaLayout.generate(seed), seed)
	var geometry := OrganicaGridTerrain.compile(layout)
	if geometry.is_empty() or room_id >= layout["rooms"].size():
		return false
	var room: Dictionary = layout["rooms"][room_id]
	if room["id"] != room_id or room["corridor"]:
		return false
	var cells: Array = room["cells"]
	var primary: Vector2i = cells.front()
	var world_feet := OrganicaGridTerrain.cell_origin(primary) + local_feet
	for cell: Vector2i in cells:
		var candidate := world_feet - OrganicaGridTerrain.cell_origin(cell)
		if _stands_on(OrganicaGridTerrain.cell_grid(geometry, cell, variant), candidate):
			return true
	return false


static func _stands_on(grid: TerrainGrid, feet: Vector2) -> bool:
	if grid == null or not feet.is_finite():
		return false
	var row := roundi(feet.y / TerrainGrid.CELL)
	var surface := float(row * TerrainGrid.CELL)
	if absf(surface - feet.y) > FLOOR_EPS or not grid.in_bounds(0, row):
		return false
	var first := grid.to_cell(Vector2(feet.x - HALF_WIDTH, surface)).x
	var last := grid.to_cell(Vector2(feet.x + HALF_WIDTH - 0.001, surface)).x
	# Vérifier l'empreinte complète dans la même case. Les arrivées officielles
	# sont intérieures ; ne pas accepter un pied qui chevauche une couture.
	if not grid.in_bounds(first, row) or not grid.in_bounds(last, row) or surface < HEIGHT:
		return false
	var top := grid.to_cell(Vector2(feet.x, surface - HEIGHT)).y
	for col: int in range(first, last + 1):
		if grid.get_cell(col, row) not in [TerrainGrid.SOLID, TerrainGrid.ONE_WAY]:
			return false
		for y: int in range(top, row):
			if grid.get_cell(col, y) in [TerrainGrid.SOLID, TerrainGrid.HAZARD]:
				return false
	return true
