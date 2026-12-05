class_name GuideCards
extends CanvasLayer
## Début guidé, E0 (DEBUT_GUIDE.md) : trois cartons de présentation sur le lointain du Refuge, avant de jouer.
## Narration neutre. Chaque carton avance seul après 4 s, ou sur accept / saut / attaque ; pause (ou Échap / Rond)
## passe les trois d'un coup. 12 s au plus ; joueur pressé : un appui. Joués par le menu AVANT l'arrivée au Refuge
## (aucune arène, aucun héros dessous) : ils consomment toutes les entrées tant qu'ils sont affichés ; l'entrée qui
## les ferme est neutralisée par le menu jusqu'à son relâchement.

signal finished

const CARD_TIME: float = 4.0
const KEYS: Array[String] = ["guide.carton.1", "guide.carton.2", "guide.carton.3"]

var biomes: bool = false
var index: int = 0
## Action qui a fermé le dernier carton (ou les a passés) ; &"" = fin par le temps.
var closing_action: StringName = &""
var elapsed: float = 0.0
## Tests : désactive la lecture des événements réels (les tests appellent next() / skip_all()).
var read_events: bool = true

var _text: Label
var _skip: Label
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
	_skip = Label.new()
	_skip.position = Vector2(20, 320)
	_skip.size = Vector2(600, 20)
	_skip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_skip.add_theme_font_size_override("font_size", GameSettings.font(12))
	_skip.add_theme_color_override("font_color", Color(0.8, 0.78, 0.72))
	_skip.add_theme_color_override("font_outline_color", Color.BLACK)
	_skip.add_theme_constant_override("outline_size", 3)
	add_child(_skip)
	_refresh()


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
	_skip.text = GuideTexts.shown("guide.carton.passer")


func _process(delta: float) -> void:
	if _done:
		return
	elapsed += delta
	if elapsed >= CARD_TIME:
		closing_action = &""
		next()
	else:
		_skip.text = GuideTexts.shown("guide.carton.passer")  # appareil changé : mise à jour à la volée


func next() -> void:
	if _done:
		return
	if index + 1 < KEYS.size():
		closing_action = &""  # seul compte l'appui qui ferme le DERNIER carton
	index += 1
	elapsed = 0.0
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
	if _done or not read_events or event.is_echo():
		return
	InputHints.note_event(event)
	var closing: StringName = &""
	for a: StringName in [&"pause", &"ui_cancel"]:
		if event.is_action_pressed(a):
			closing = a
	if closing != &"":
		closing_action = closing
		skip_all()
	else:
		for a: StringName in [&"ui_accept", &"jump", &"attack"]:
			if event.is_action_pressed(a):
				closing_action = a
				next()
				break
	# Toutes les entrées s'arrêtent ici tant que les cartons sont affichés (Tab, menus, focus…).
	get_viewport().set_input_as_handled()
