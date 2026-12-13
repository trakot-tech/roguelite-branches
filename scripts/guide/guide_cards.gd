class_name GuideCards
extends CanvasLayer
## Début guidé, E0 (DEBUT_GUIDE.md) : trois cartons de présentation sur le lointain du Refuge, avant de jouer.
## Un appui neuf avance d'un carton ; pause/retour permet de tout passer. Rien ne progresse au temps.
## Les cartons consomment les entrées avant l'arrivée au Refuge (aucun héros dessous).
## Le menu neutralise l'entrée de fermeture jusqu'à son relâchement.

signal finished

const NEXT_ACTIONS: Array[StringName] = [&"ui_accept", &"jump", &"attack"]
const SKIP_ACTIONS: Array[StringName] = [&"pause", &"ui_cancel"]
const KEYS: Array[String] = ["guide.carton.1", "guide.carton.2", "guide.carton.3"]

var biomes: bool = false
var index: int = 0
## Action qui a fermé le dernier carton (ou les a passés) ; &"" = fermeture programmatique.
var closing_action: StringName = &""
## Tests : désactive la lecture des événements réels (les tests appellent next() / skip_all()).
var read_events: bool = true

var _text: Label
var _skip: Label
var _continue: Label
var _held_actions: Dictionary = {}
var _done: bool = false


func _init() -> void:
	layer = 55


func _ready() -> void:
	var bg_col := ColorRect.new()
	bg_col.color = Color(0.04, 0.04, 0.06)
	bg_col.size = Vector2(640, 360)
	add_child(bg_col)
	var far: Texture2D = SectorDecor.texture(&"refuge", "far")
	if far != null:
		var tr := TextureRect.new()
		tr.texture = far
		tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.size = Vector2(640, 360)
		add_child(tr)
	var veil := ColorRect.new()
	veil.color = Color(0, 0, 0, 0.5)
	veil.size = Vector2(640, 360)
	add_child(veil)
	_text = Label.new()
	_text.position = Vector2(20, 90)
	_text.size = Vector2(600, 160)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.add_theme_font_override("font", GameSettings.TITLE_FONT)
	_text.add_theme_font_size_override("font_size", GameSettings.FONT_ENLARGED)
	_text.add_theme_color_override("font_color", Color(0.95, 0.92, 0.85))
	_text.add_theme_color_override("font_outline_color", Color.BLACK)
	_text.add_theme_constant_override("outline_size", 4)
	add_child(_text)
	_continue = _make_hint(282.0)
	_skip = _make_hint(320.0)
	for action: StringName in SKIP_ACTIONS + NEXT_ACTIONS:
		if Input.is_action_pressed(action):
			_held_actions[action] = true
	_refresh()


func _make_hint(y: float) -> Label:
	var label := Label.new()
	label.position = Vector2(20, y)
	label.size = Vector2(600, 20)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", GameSettings.font(12))
	label.add_theme_color_override("font_color", Color(0.8, 0.78, 0.72))
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 3)
	add_child(label)
	return label


func current_text() -> String:
	return _text.text if _text != null else ""


func skip_text() -> String:
	return _skip.text if _skip != null else ""


func is_done() -> bool:
	return _done


func _refresh() -> void:
	if _text == null or _done:
		return
	_text.text = GuideTexts.text(KEYS[index] + ".biomes" if biomes and index > 0 else KEYS[index])
	_refresh_hints()


func _refresh_hints() -> void:
	_continue.text = "%s : %s (%d/%d)" % [
		InputHints.key(&"accept"), "jouer" if index == KEYS.size() - 1 else "suite",
		index + 1, KEYS.size()]
	_skip.text = GuideTexts.shown("guide.carton.passer")


func continue_text() -> String:
	return _continue.text if _continue != null else ""


func _process(_delta: float) -> void:
	if not _done:
		_refresh_hints()  # changement d'appareil sans avancer le carton


func next() -> void:
	if _done:
		return
	if index + 1 < KEYS.size():
		closing_action = &""  # seul compte l'appui qui ferme le DERNIER carton
	index += 1
	if index >= KEYS.size():
		skip_all()
		return
	_refresh()


func skip_all() -> void:
	if _done:
		return
	_done = true
	visible = false
	finished.emit()
	queue_free()


func _input(event: InputEvent) -> void:
	if _done or not read_events:
		return
	# Le menu dessous ne reçoit pas non plus les répétitions ou contacts hors commande.
	get_viewport().set_input_as_handled()
	if event.is_echo():
		return
	InputHints.note_event(event)
	if not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventAction):
		return
	var fresh: StringName = &""
	for action: StringName in SKIP_ACTIONS + NEXT_ACTIONS:
		if event.is_action_released(action):
			_held_actions.erase(action)
		if event.is_action_pressed(action):
			if fresh == &"" and not _held_actions.has(action):
				fresh = action
			_held_actions[action] = true
	if fresh == &"":
		return
	closing_action = fresh
	if fresh in SKIP_ACTIONS:
		skip_all()
	else:
		next()
