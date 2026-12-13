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
	var block_portals: bool = _projection.get("block_portals", false)
	var badge_counts: Dictionary = {}
	if block_portals:
		for portal: Dictionary in _projection.get("portals", []):
			if portal.get("kind") in [&"shortcut", &"valve"]:
				var cell: Vector2i = portal["cell"]
				badge_counts[cell] = int(badge_counts.get(cell, 0)) + 1
	for portal: Dictionary in _projection.get("portals", []):
		var cell: Vector2i = portal.get("cell", Vector2i.ZERO)
		if not _known_cells.has(cell) or portal.get("kind") == &"exit":
			continue  # la sortie est déjà une équerre sur la salle visitée
		var point := _center(cell, origin, step)
		var d := step * 0.26
		if block_portals:
			if int(badge_counts.get(cell, 0)) > 1:
				point.x += step * (-0.20 if portal.get("kind") == &"shortcut" else 0.20)
				d = step * 0.18
			_draw_block_portal(portal, point, d, minf(1.1, step * 0.15))
			continue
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


func _draw_block_portal(portal: Dictionary, point: Vector2, d: float, width: float) -> void:
	var strokes := block_portal_strokes(portal, d)
	if strokes.is_empty():
		return
	if not portal.get("unknown", false):
		# Fond plat derrière le trait afin de le distinguer du marqueur de salle.
		draw_circle(point, d, PANEL_FILL)
	for line: PackedVector2Array in strokes:
		var positions := PackedVector2Array()
		for offset: Vector2 in line:
			positions.append(point + offset)
		draw_polyline(positions, PORTAL_COLOR, width, true)


## Motifs en coordonnées relatives, testables sans dépendre de la couleur :
## raccourci = anneaux liés ; valve = flèche (ou vanne neutre si sens inconnu).
static func block_portal_strokes(portal: Dictionary, d: float) -> Array[PackedVector2Array]:
	match portal.get("kind"):
		&"shortcut":
			if portal.get("unknown", false):
				# Deux moitiés qui ne se rejoignent : seulement un seuil local.
				return [PackedVector2Array([Vector2(-0.2, -0.75) * d, Vector2(-1, 0) * d, Vector2(-0.2, 0.75) * d]),
					PackedVector2Array([Vector2(0.2, -0.75) * d, Vector2(1, 0) * d, Vector2(0.2, 0.75) * d])]
			var rings: Array[PackedVector2Array] = []
			for shift: float in [-0.32, 0.32]:
				var center := Vector2(shift * d, 0)
				var x := Vector2(d * 0.68, 0)
				var y := Vector2(0, d * 0.70)
				rings.append(PackedVector2Array([center - x, center - y, center + x, center + y, center - x]))
			return rings
		&"valve":
			var direction := Vector2(portal.get("direction", Vector2i.ZERO)).normalized()
			if portal.get("unknown", false) or portal.get("uncertain", false) or direction == Vector2.ZERO:
				return [PackedVector2Array([Vector2(-d, -d * 0.65), Vector2(d, -d * 0.65),
					Vector2(-d, d * 0.65), Vector2(d, d * 0.65), Vector2(-d, -d * 0.65)])]
			var wing := direction.orthogonal() * d * 0.60
			var tip := direction * d * 0.84
			var tail := -direction * d * 0.92
			var notch := -direction * d * 0.20
			var arrows: Array[PackedVector2Array] = [PackedVector2Array([tail, tip]),
				PackedVector2Array([notch - wing, tip, notch + wing])]
			if portal.get("endpoint") == &"in":
				arrows.append(PackedVector2Array([tip - wing, tip + wing]))
			return arrows
	return [] # sortie déjà représentée par l'équerre de la salle


func _center(cell: Vector2i, origin: Vector2, step: float) -> Vector2:
	return origin + Vector2(cell - _first_cell) * step
