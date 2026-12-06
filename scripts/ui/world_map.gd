class_name WorldMap
extends VBoxContainer
## Schéma du graphe fixe, suivi des départs possibles depuis la sortie courante.

signal destination_requested(destination: StringName)

const POSITIONS: Dictionary = {
	BiomeLayout.PUITS: Vector2(70, 57),
	BiomeLayout.CRETES: Vector2(220, 22),
	BiomeLayout.FORET: Vector2(220, 92),
	WorldGraph.FINAL_ID: Vector2(370, 57),
}
const TITLES: Dictionary = {
	BiomeLayout.PUITS: "Les Puits",
	BiomeLayout.CRETES: "Les Crêtes",
	BiomeLayout.FORET: "La Forêt",
	WorldGraph.FINAL_ID: "La Retenue",
}
const NODE_SIZE := Vector2(112, 36)
const ROUTE_COLOR := Color(0.65, 0.72, 0.79)
const ACCENT := Color(1.0, 0.82, 0.46)

var _diagram: Control
var _choices: VBoxContainer
var _context: Dictionary
var _experimental_biomes: bool = false
var _public_cretes: bool = true
var _public_foret: bool = true


func _ready() -> void:
	_diagram = Control.new()
	_diagram.custom_minimum_size = Vector2(440, 114)
	_diagram.draw.connect(_draw_routes)
	add_child(_diagram)
	_choices = VBoxContainer.new()
	add_child(_choices)


func show_routes(context: Dictionary, can_depart: Callable, experimental_biomes: bool = false,
		public_cretes: bool = true, public_foret: bool = true) -> void:
	_context = context
	_experimental_biomes = experimental_biomes
	_public_cretes = public_cretes
	_public_foret = public_foret
	_diagram.queue_redraw()
	var previous_choice: StringName = &""
	for child: Button in _choices.get_children():
		if child.has_focus():
			previous_choice = child.get_meta(&"destination", &"")
	for child: Node in _choices.get_children():
		_choices.remove_child(child)
		child.queue_free()
	var current: Variant = context.get("biome_id", "")
	if not (current is String or current is StringName):
		return
	for edge: Dictionary in WorldGraph.exits_after(StringName(current), context):
		var destination: StringName = edge["to"]
		if not can_depart.call(destination):
			continue
		var button := Button.new()
		button.text = "Partir vers %s" % WorldGraph.biome(destination)["title"]
		if edge["type"] == WorldGraph.SECRET:
			button.text += " (route secrète)"
		button.add_theme_font_size_override("font_size", GameSettings.font(12))
		button.focus_entered.connect(func() -> void: Sfx.play(&"ui_move"))
		button.pressed.connect(_request_destination.bind(destination))
		button.set_meta(&"destination", destination)
		_choices.add_child(button)
		if destination == previous_choice:
			button.grab_focus()


func _request_destination(destination: StringName) -> void:
	destination_requested.emit(destination)


func _draw_routes() -> void:
	var offset := Vector2((_diagram.size.x - 440.0) * 0.5, 0)
	for source: StringName in WorldGraph.starts():
		for edge: Dictionary in WorldGraph.visible_routes(source, _context):
			var to: StringName = edge["to"]
			if not POSITIONS.has(to):
				continue
			var from_pos: Vector2 = POSITIONS[source] + offset
			var to_pos: Vector2 = POSITIONS[to] + offset
			_draw_arrow(from_pos, to_pos, ACCENT if edge["type"] == WorldGraph.SECRET else ROUTE_COLOR)
	var font := get_theme_default_font()
	var current: Variant = _context.get("biome_id", "")
	var completed: Variant = _context.get("completed_biomes", [])
	var final_enabled := WorldGraph.final_enabled(_context)
	var final_open := false
	if current is String or current is StringName:
		final_open = WorldGraph.can_travel(StringName(current), WorldGraph.FINAL_ID, _context)
	for id: StringName in POSITIONS:
		var center: Vector2 = POSITIONS[id] + offset
		var rect := Rect2(center - NODE_SIZE * 0.5, NODE_SIZE)
		var is_current := (current is String or current is StringName) and StringName(current) == id
		var color := ACCENT if is_current else ROUTE_COLOR
		_diagram.draw_rect(rect, Color(0.09, 0.11, 0.16))
		_diagram.draw_rect(rect, color, false)
		var title: String = TITLES[id]
		var status := ""
		if is_current:
			status = "Vous êtes ici"
		elif completed is Array and String(id) in completed:
			status = "Franchi"
		elif id == WorldGraph.FINAL_ID and final_enabled:
			status = "Ouverte" if final_open else "Verrouillée"
		elif not WorldGraph.destination_available(id, _experimental_biomes, _public_cretes, _public_foret):
			status = "À venir"
		var pos := Vector2(rect.position.x + 7, center.y + (4 if status.is_empty() else -2))
		_diagram.draw_string(font, pos, title, HORIZONTAL_ALIGNMENT_LEFT, -1, GameSettings.font(12), color)
		if not status.is_empty():
			_diagram.draw_string(font, pos + Vector2(0, 14), status,
				HORIZONTAL_ALIGNMENT_LEFT, -1, GameSettings.font(10), color)


func _draw_arrow(from: Vector2, to: Vector2, color: Color) -> void:
	var direction := (to - from).normalized()
	var trim := minf(NODE_SIZE.x * 0.5 / maxf(absf(direction.x), 0.001),
		NODE_SIZE.y * 0.5 / maxf(absf(direction.y), 0.001))
	# Les liaisons inverses sont dessinées côte à côte.
	var side := direction.orthogonal() * 4.0
	var start := from + direction * trim + side
	var tip := to - direction * trim + side
	_diagram.draw_line(start, tip, color, 1.0, true)
	var tail := tip - direction * 6.0
	_diagram.draw_line(tail + side, tip, color, 1.0, true)
	_diagram.draw_line(tail - side, tip, color, 1.0, true)
