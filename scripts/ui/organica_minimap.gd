class_name OrganicaMinimap
extends Control
## Carte passive. Le parent fournit une projection filtrée et décide quand l'afficher.

const PANEL_SIZE := Vector2(130, 100)
const PANEL_FILL := Color("#121a23ed")
const PANEL_EDGE := Color("#687987")
const ROOM_COLOR := Color("#8499a4")
const CURRENT_COLOR := Color("#ffe39b")
const EXIT_COLOR := Color("#f0ba84")
const PORTAL_COLOR := Color("#acddf0")
const TEXT_COLOR := Color("#e6eef0")
const CORRIDOR_COLOR := Color("#637780")
const HINT_COLOR := Color("#cbd4db")

var _projection: Dictionary = {}
var _known_cells: Dictionary = {}
var _first_cell := Vector2i.ZERO
var _last_cell := Vector2i.ZERO


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	resized.connect(queue_redraw)


func set_projection(data: Dictionary) -> void:
	if _projection == data:
		return
	_projection = data.duplicate(true)
	_known_cells.clear()
	# Ni seuil ni marqueur n'étend le cadre : seule la surface connue le fait.
	for list_name: String in ["rooms", "passages"]:
		for item: Dictionary in _projection.get(list_name, []):
			for cell: Vector2i in item.get("cells", []):
				if _known_cells.is_empty():
					_first_cell = cell
					_last_cell = cell
				else:
					_first_cell = _first_cell.min(cell)
					_last_cell = _last_cell.max(cell)
				_known_cells[cell] = true
	queue_redraw()


func _draw() -> void:
	if size.x < 16.0 or size.y < 24.0:
		return
	var panel := Rect2(Vector2(0.5, 0.5), size - Vector2.ONE)
	draw_rect(panel, PANEL_FILL)
	draw_rect(panel, PANEL_EDGE, false, 1.0)
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(6, 12), "Organica", HORIZONTAL_ALIGNMENT_LEFT, size.x - 12.0, 12, TEXT_COLOR)
	if _known_cells.is_empty():
		draw_string(font, Vector2(6, 28), "Aucun repère", HORIZONTAL_ALIGNMENT_LEFT, size.x - 12.0, 11, ROOM_COLOR)
		return

	var board := Rect2(Vector2(8, 18), size - Vector2(16, 26))
	var grid := Vector2(_last_cell - _first_cell + Vector2i.ONE)
	var step := minf(13.0, minf(board.size.x / grid.x, board.size.y / grid.y))
	var origin := board.position + (board.size - grid * step) * 0.5 + Vector2.ONE * step * 0.5
	var radius := step * 0.32
	for passage: Dictionary in _projection.get("passages", []):
		var path: Array = passage.get("cells", [])
		var corridor: bool = passage.get("corridor", false)
		var color := CORRIDOR_COLOR if corridor else ROOM_COLOR
		for i: int in range(path.size() - 1):
			var a: Vector2i = path[i]
			var b: Vector2i = path[i + 1]
			if absi(a.x - b.x) + absi(a.y - b.y) == 1:
				draw_line(_center(a, origin, step), _center(b, origin, step), color, minf(1.3, step * 0.18), true)
		if corridor and path.size() == 3:
			draw_circle(_center(path[1], origin, step), step * 0.20, CORRIDOR_COLOR)
	for room: Dictionary in _projection.get("rooms", []):
		for cell: Vector2i in room.get("cells", []):
			var point := _center(cell, origin, step)
			var bounds := Rect2(point - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
			if room.get("current", false):
				draw_rect(bounds, CURRENT_COLOR, false, minf(1.0, step * 0.13))
				draw_circle(point, step * 0.13, CURRENT_COLOR)
			else:
				draw_rect(bounds, ROOM_COLOR)
			if room.get("exit", false):
				# Sortie = équerre, lisible sans distinguer sa couleur.
				var edge := point + Vector2(radius, -radius)
				draw_polyline(PackedVector2Array([edge - Vector2(radius, 0), edge, edge + Vector2(0, radius)]),
					EXIT_COLOR, minf(1.5, step * 0.18), true)
	for portal: Dictionary in _projection.get("portals", []):
		var cell: Vector2i = portal.get("cell", Vector2i.ZERO)
		if not _known_cells.has(cell) or portal.get("kind") == &"exit":
			continue  # la sortie est déjà une équerre sur la salle visitée
		var point := _center(cell, origin, step)
		var d := step * 0.26
		var diamond := PackedVector2Array([point + Vector2(0, -d), point + Vector2(d, 0),
			point + Vector2(0, d), point - Vector2(d, 0), point + Vector2(0, -d)])
		if not portal.get("unknown", false):
			draw_colored_polygon(diamond.slice(0, 4), PANEL_FILL)
		draw_polyline(diamond, PORTAL_COLOR, minf(1.1, step * 0.15), true)
		if portal.get("kind") == &"valve":
			draw_line(point + Vector2(-d * 0.5, 0), point + Vector2(d * 0.5, 0),
				PORTAL_COLOR, minf(1, step * 0.13), true)
	for hint: Dictionary in _projection.get("hints", []):
		var cell: Vector2i = hint.get("cell", Vector2i.ZERO)
		var direction := Vector2(hint.get("direction", Vector2i.ZERO))
		if not _known_cells.has(cell) or direction.is_zero_approx():
			continue
		# Le chevron reste à l'intérieur de la case connue, sans dessiner la case suivante.
		var dir := direction.normalized()
		var wing := dir.orthogonal() * step * 0.15
		var center := _center(cell, origin, step) + dir * step * 0.18
		draw_polyline(PackedVector2Array([center - dir * step * 0.13 + wing,
			center + dir * step * 0.13, center - dir * step * 0.13 - wing]), HINT_COLOR, minf(1.1, step * 0.15), true)


func _center(cell: Vector2i, origin: Vector2, step: float) -> Vector2:
	return origin + Vector2(cell - _first_cell) * step
