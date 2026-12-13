class_name RemapPanel
extends VBoxContainer
## Écran « Commandes » (unité 6) : réassigner clavier et manette, conflits (échange), « Par défaut ».
## Entièrement utilisable au clavier et à la manette : sélectionner une case + valider, puis appuyer sur
## la nouvelle commande. Échap / Start annulent l'attente ; elle s'annule aussi seule après quelques secondes.

signal closed

const LISTEN_TIMEOUT: float = 6.0

var _grid: GridContainer
var _scroll: ScrollContainer
var _status: Label
var _reset: Button
var _back: Button
var _buttons: Dictionary = {}  # "id|k" ou "id|p" -> Button
var _listen_id: StringName = &""
var _listen_pad: bool = false
var _listen_device: int = -1
var _listen_left: float = 0.0
var _listen_seconds: int = 0
var _stick: Button
var _preset: Button
## Gâchettes déjà enfoncées au début de l'attente (« manette|code ») : ignorées jusqu'à leur relâchement.
var _held_triggers: Dictionary = {}


func _ready() -> void:
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	add_theme_constant_override("separation", 4)
	var title := _label("Commandes", GameSettings.FONT_ENLARGED)
	title.add_theme_font_override("font", GameSettings.TITLE_FONT)
	add_child(title)
	var hint := _label("Choisissez une case, puis la nouvelle commande. Échap et Start (Options) sont fixes : la pause reste toujours accessible. Pendant l’attente, ils annulent.", 12)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(430, 0)
	add_child(hint)
	_status = _label("", 12)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(430, 0)
	add_child(_status)
	var pad_row := HBoxContainer.new()
	pad_row.add_theme_constant_override("separation", 8)
	add_child(pad_row)
	_preset = _button("", func() -> void:
		cancel_listening()
		InputRemap.use_preset(InputRemap.next_preset())
		refresh()
		_save_and_report("Boutons de la manette : %s. Clavier inchangé." % PadPresets.LABELS[InputRemap.current_preset()]))
	pad_row.add_child(_preset)
	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(450, 130 if GameSettings.large_text else 190)
	_scroll.follow_focus = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 2)
	_scroll.add_child(_grid)
	var head_a := _label("Action", 12)
	head_a.custom_minimum_size = Vector2(140, 0)
	_grid.add_child(head_a)
	_grid.add_child(_label("Clavier", 12))
	_grid.add_child(_label("Manette", 12))
	for a: Dictionary in InputRemap.ACTIONS:
		var id: StringName = a["id"]
		var action_label := _label(a["label"], 12)
		action_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_grid.add_child(action_label)
		_buttons["%s|k" % id] = _cell(id, false)
		_buttons["%s|p" % id] = _cell(id, true)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	_reset = _button("Par défaut", func() -> void:
		cancel_listening()
		InputRemap.reset_all()
		refresh()
		_save_and_report("Commandes par défaut rétablies."))
	row.add_child(_reset)
	_stick = _button("", func() -> void:
		cancel_listening()
		InputRemap.move_right_stick = not InputRemap.move_right_stick
		InputRemap.apply()
		refresh()
		_save_and_report("Déplacement manette : stick %s. Menus : stick gauche ou croix." % ("droit" if InputRemap.move_right_stick else "gauche")))
	pad_row.add_child(_stick)
	_back = _button("Retour", func() -> void:
		Sfx.play(&"ui_ok")
		closed.emit())
	row.add_child(_back)
	refresh()


func focus_first() -> void:
	var b: Button = _buttons.get("%s|k" % InputRemap.ACTIONS[0]["id"])
	if b != null:
		b.grab_focus()


func _cell(id: StringName, pad: bool) -> Button:
	var b := _button("", func() -> void: _start_listening(id, pad))
	b.custom_minimum_size = Vector2(130, 0)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if pad and not InputRemap.pad_remappable(id):
		b.disabled = true
		b.focus_mode = Control.FOCUS_NONE
	_grid.add_child(b)
	return b


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", GameSettings.font(12))
	b.pressed.connect(cb)
	b.focus_entered.connect(func() -> void: Sfx.play(&"ui_move"))
	return b


func _label(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", GameSettings.font(size))
	return l


func refresh() -> void:
	_preset.text = "Manette : %s" % PadPresets.LABELS[InputRemap.current_preset()]
	_stick.text = "Stick : droit" if InputRemap.move_right_stick else "Stick : gauche"
	for a: Dictionary in InputRemap.ACTIONS:
		var id: StringName = a["id"]
		(_buttons["%s|k" % id] as Button).text = InputRemap.keys_text(id)
		(_buttons["%s|p" % id] as Button).text = InputRemap.pad_text(id)


func _say(text: String) -> void:
	_status.text = text


func _save_and_report(success: String) -> void:
	if GameSettings.save_settings() == OK:
		_say(success)
		Sfx.play(&"ui_ok")
	else:
		_say(GameSettings.SAVE_ERROR_MESSAGE)
		Sfx.play(&"ui_move")


func is_listening() -> bool:
	return _listen_id != &""


func _start_listening(id: StringName, pad: bool, device: int = -1) -> void:
	_listen_id = id
	_listen_pad = pad
	_listen_device = device
	_listen_left = LISTEN_TIMEOUT
	_listen_seconds = 0
	_held_triggers.clear()
	for d: int in Input.get_connected_joypads():
		for axis: JoyAxis in [JOY_AXIS_TRIGGER_LEFT, JOY_AXIS_TRIGGER_RIGHT]:
			if Input.get_joy_axis(d, axis) > 0.3:
				_held_triggers["%d|%d" % [d, InputRemap.PAD_AXIS_BASE + axis]] = true
	var b: Button = _buttons["%s|%s" % [id, "p" if pad else "k"]]
	b.text = "Appuyez sur…"
	_show_countdown()


func _show_countdown() -> void:
	var seconds := ceili(_listen_left)
	if seconds == _listen_seconds:
		return
	_listen_seconds = seconds
	_say("%s : appuyez sur %s · %d s." % [InputRemap.label_of(_listen_id), "un bouton ou une gâchette" if _listen_pad else "une touche", seconds])


func cancel_listening() -> void:
	if is_listening():
		var cell: Button = _buttons["%s|%s" % [_listen_id, "p" if _listen_pad else "k"]]
		_listen_id = &""
		_listen_device = -1
		_say("Attente annulée. Commande inchangée.")
		refresh()
		if is_visible_in_tree():
			cell.grab_focus()


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if not connected and is_listening() and device == _listen_device:
		cancel_listening()
		_say("Manette déconnectée. Commande inchangée.")


func _process(delta: float) -> void:
	if is_listening():
		_listen_left -= delta
		if _listen_left <= 0.0:
			cancel_listening()
			_say("Temps écoulé. Commande inchangée.")
		else:
			_show_countdown()


## Applique la commande captée (appelée par _input ; publique pour les tests).
func commit(code: int) -> void:
	if not is_listening():
		return
	var id: StringName = _listen_id
	var pad: bool = _listen_pad
	_listen_id = &""
	_listen_device = -1
	var res: Dictionary = InputRemap.rebind(id, code, pad)
	var cell: Button = _buttons["%s|%s" % [id, "p" if pad else "k"]]
	if res["ok"]:
		var nm: String = InputRemap.pad_name(code) if pad else InputRemap.key_name(code)
		if res["swapped"] != &"":
			_save_and_report("%s attribué à « %s » ; « %s » prend l'ancienne commande (échange)." % [nm, InputRemap.label_of(id), InputRemap.label_of(res["swapped"])])
		else:
			_save_and_report("%s attribué à « %s »." % [nm, InputRemap.label_of(id)])
	else:
		_say(res["error"])
		Sfx.play(&"ui_move")
	refresh()
	cell.grab_focus()  # le focus revient à la case remappée


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if not is_listening():
		# Button.pressed ne transmet pas la manette à l'origine de la validation.
		if event is InputEventJoypadButton and event.is_action_pressed("ui_accept"):
			var cell: Variant = _buttons.find_key(get_viewport().gui_get_focus_owner())
			if cell != null:
				var parts := str(cell).split("|")
				get_viewport().set_input_as_handled()
				_start_listening(StringName(parts[0]), parts[1] == "p", event.device)
		return
	if (event is InputEventJoypadButton or event is InputEventJoypadMotion) \
			and _listen_device != -1 and event.device != _listen_device:
		get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadMotion or event is InputEventMouseButton:
		# Pendant la capture, le stick ne déplace pas le focus (la case reste armée).
		get_viewport().set_input_as_handled()
		var trigger: int = InputRemap.trigger_code(event)
		if trigger != 0 and _listen_pad:
			var held: String = "%d|%d" % [event.device, trigger]
			var value: float = (event as InputEventJoypadMotion).axis_value
			if value <= 0.3:
				_held_triggers.erase(held)
			elif value > 0.6 and not _held_triggers.has(held):
				commit(trigger)
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return
		get_viewport().set_input_as_handled()
		if k.physical_keycode == KEY_ESCAPE:
			cancel_listening()
		elif not _listen_pad:
			commit(int(k.physical_keycode))
	elif event is InputEventJoypadButton:
		var j := event as InputEventJoypadButton
		if not j.pressed:
			return
		get_viewport().set_input_as_handled()
		if j.button_index == JOY_BUTTON_START:
			cancel_listening()
		elif _listen_pad:
			commit(int(j.button_index))


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and not is_listening() and event.is_action_pressed("ui_cancel"):
		closed.emit()
		get_viewport().set_input_as_handled()
