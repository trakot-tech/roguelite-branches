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
var _listen_left: float = 0.0


func _ready() -> void:
	add_theme_constant_override("separation", 4)
	var title := _label("Commandes", GameSettings.FONT_ENLARGED)
	title.add_theme_font_override("font", GameSettings.TITLE_FONT)
	add_child(title)
	var hint := _label("Choisir une case puis appuyer sur la nouvelle commande (Échap ou %s : annuler)." % InputRemap.pad_name(JOY_BUTTON_START), 12)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(430, 0)
	add_child(hint)
	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(450, 150 if GameSettings.large_text else 170)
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
	_status = _label("", 12)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(430, 0)
	add_child(_status)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	_reset = _button("Par défaut", func() -> void:
		cancel_listening()
		InputRemap.reset_all()
		GameSettings.save_settings()
		refresh()
		_say("Commandes par défaut rétablies.")
		Sfx.play(&"ui_ok"))
	row.add_child(_reset)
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
	for a: Dictionary in InputRemap.ACTIONS:
		var id: StringName = a["id"]
		(_buttons["%s|k" % id] as Button).text = InputRemap.keys_text(id)
		(_buttons["%s|p" % id] as Button).text = InputRemap.pad_text(id)


func _say(text: String) -> void:
	_status.text = text


func is_listening() -> bool:
	return _listen_id != &""


func _start_listening(id: StringName, pad: bool) -> void:
	_listen_id = id
	_listen_pad = pad
	_listen_left = LISTEN_TIMEOUT
	var b: Button = _buttons["%s|%s" % [id, "p" if pad else "k"]]
	b.text = "Appuyez sur…"
	_say("%s : appuyez sur %s (Échap ou %s : annuler)." % [InputRemap.label_of(id), "un bouton de la manette" if pad else "une touche", InputRemap.pad_name(JOY_BUTTON_START)])


func cancel_listening() -> void:
	if is_listening():
		var cell: Button = _buttons["%s|%s" % [_listen_id, "p" if _listen_pad else "k"]]
		_listen_id = &""
		refresh()
		if is_visible_in_tree():
			cell.grab_focus()


func _process(delta: float) -> void:
	if is_listening():
		_listen_left -= delta
		if _listen_left <= 0.0:
			cancel_listening()
			_say("Attente annulée.")


## Applique la commande captée (appelée par _input ; publique pour les tests).
func commit(code: int) -> void:
	var id: StringName = _listen_id
	var pad: bool = _listen_pad
	_listen_id = &""
	var res: Dictionary = InputRemap.rebind(id, code, pad)
	var cell: Button = _buttons["%s|%s" % [id, "p" if pad else "k"]]
	if res["ok"]:
		GameSettings.save_settings()
		var nm: String = InputRemap.pad_name(code) if pad else InputRemap.key_name(code)
		if res["swapped"] != &"":
			_say("%s attribué à « %s » ; « %s » prend l'ancienne commande (échange)." % [nm, InputRemap.label_of(id), InputRemap.label_of(res["swapped"])])
		else:
			_say("%s attribué à « %s »." % [nm, InputRemap.label_of(id)])
		Sfx.play(&"ui_ok")
	else:
		_say(res["error"])
		Sfx.play(&"ui_move")
	refresh()
	cell.grab_focus()  # le focus revient à la case remappée


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not is_listening():
		return
	if event is InputEventJoypadMotion or event is InputEventMouseButton:
		# Pendant la capture, le stick ne déplace pas le focus (la case reste armée).
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return
		get_viewport().set_input_as_handled()
		if k.physical_keycode == KEY_ESCAPE:
			cancel_listening()
			_say("Attente annulée.")
		elif not _listen_pad:
			commit(int(k.physical_keycode))
	elif event is InputEventJoypadButton:
		var j := event as InputEventJoypadButton
		if not j.pressed:
			return
		get_viewport().set_input_as_handled()
		if j.button_index == JOY_BUTTON_START:
			cancel_listening()
			_say("Attente annulée.")
		elif _listen_pad:
			commit(int(j.button_index))


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and not is_listening() and event.is_action_pressed("ui_cancel"):
		closed.emit()
		get_viewport().set_input_as_handled()
