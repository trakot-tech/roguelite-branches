class_name GuideCards
extends CanvasLayer
## Début guidé, E0 (DEBUT_GUIDE.md) : trois cartons de présentation sur le lointain du Refuge, avant de jouer.
## Un appui neuf avance d'un carton ; pause/retour permet de tout passer. Rien ne progresse au temps.
## Les cartons consomment les entrées avant l'arrivée au Refuge (aucun héros dessous).
## Le menu neutralise l'entrée de fermeture jusqu'à son relâchement.

signal finished

const NEXT_ACTIONS: Array[StringName] = [&"ui_accept", &"jump", &"attack"]
const SKIP_ACTIONS: Array[StringName] = [&"pause", &"ui_cancel"]
const TRIGGER_PRESS: float = 0.6
const TRIGGER_RELEASE: float = 0.3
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
## Verrou par commande physique, non par action : Espace et Entrée ne se relâchent pas mutuellement.
var _held_inputs: Dictionary = {}
var _focused: bool = true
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
	_seed_held_inputs(true)
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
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


## Un relâchement peut avoir eu lieu hors fenêtre. À la reprise, seules les commandes
## encore physiquement enfoncées bloquent un nouveau front. Aucun carton n'avance ici.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_focused = false
		_held_inputs.clear()
	elif what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		_focused = true
		if is_node_ready() and not _done:
			_seed_held_inputs()


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if connected:
		return
	var button_prefix := "pad:%d:" % device
	var axis_prefix := "axis:%d:" % device
	for token: String in _held_inputs.keys():
		if token.begins_with(button_prefix) or token.begins_with(axis_prefix):
			_held_inputs.erase(token)


func _seed_held_inputs(include_actions: bool = false) -> void:
	_held_inputs.clear()
	var pads := Input.get_connected_joypads()
	for action: StringName in SKIP_ACTIONS + NEXT_ACTIONS:
		# Au montage, conserver aussi un éventuel appui virtuel qui a ouvert le guide.
		if include_actions and Input.is_action_pressed(action):
			_held_inputs["action:%s" % action] = true
		for binding: InputEvent in InputMap.action_get_events(action):
			if binding is InputEventKey:
				var k := binding as InputEventKey
				var pressed := Input.is_physical_key_pressed(k.physical_keycode) if k.physical_keycode != 0 else Input.is_key_pressed(k.keycode)
				if pressed:
					_held_inputs[_input_token(k)] = true
			elif binding is InputEventJoypadButton:
				var j := binding as InputEventJoypadButton
				for d: int in pads:
					if (j.device < 0 or j.device == d) and Input.is_joy_button_pressed(d, j.button_index):
						_held_inputs["pad:%d:%d" % [d, j.button_index]] = true
			elif InputRemap.trigger_code(binding) != 0:
				var axis := (binding as InputEventJoypadMotion).axis
				for d: int in pads:
					if (binding.device < 0 or binding.device == d) and Input.get_joy_axis(d, axis) > TRIGGER_RELEASE:
						_held_inputs["axis:%d:%d" % [d, axis]] = true


func _input_token(event: InputEvent) -> String:
	if event is InputEventKey:
		var k := event as InputEventKey
		return "key:%d" % (k.physical_keycode if k.physical_keycode != 0 else k.keycode)
	if event is InputEventJoypadButton:
		return "pad:%d:%d" % [event.device, (event as InputEventJoypadButton).button_index]
	if InputRemap.trigger_code(event) != 0:
		return "axis:%d:%d" % [event.device, (event as InputEventJoypadMotion).axis]
	if event is InputEventAction:
		return "action:%s" % (event as InputEventAction).action
	return ""


func _input(event: InputEvent) -> void:
	if _done or not read_events:
		return
	# Le menu dessous ne reçoit pas non plus les répétitions ou contacts hors commande.
	get_viewport().set_input_as_handled()
	if not _focused or event.is_echo():
		return
	InputHints.note_event(event)
	var token := _input_token(event)
	if token.is_empty():
		return
	if event is InputEventJoypadMotion:
		var value := (event as InputEventJoypadMotion).axis_value
		if value <= TRIGGER_RELEASE:
			_held_inputs.erase(token)
			return
		if value < TRIGGER_PRESS:
			return
	elif not event.is_pressed():
		_held_inputs.erase(token)
		return
	if _held_inputs.has(token):
		return
	for action: StringName in SKIP_ACTIONS + NEXT_ACTIONS:
		if not event.is_action_pressed(action):
			continue
		_held_inputs[token] = true
		closing_action = action
		if action in SKIP_ACTIONS:
			skip_all()
		else:
			next()
		return
