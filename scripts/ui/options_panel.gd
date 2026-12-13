class_name OptionsPanel
extends VBoxContainer
## Options minimales (J7), utilisables au clavier, à la manette et à la souris ; conservées dans
## user://reglages.cfg. Partagé par le menu principal et le menu de pause.

signal closed

var _volume: HSlider
var _volume_label: Label
var _save_status: Label
var _mute: CheckButton
var _fullscreen: CheckButton
var _large: CheckButton
var _help: CheckButton
var _guide: CheckButton
var _back: Button
var _effects: Button
var _colorblind: Button
var _commands: Button
var _vibration: Button
var _remap: RemapPanel


func _ready() -> void:
	GameSettings.ensure_loaded()
	add_theme_constant_override("separation", 5)
	add_child(_title("Options"))
	_volume_label = _label("")
	add_child(_volume_label)
	_volume = HSlider.new()
	_volume.min_value = 0.0
	_volume.max_value = 1.0
	_volume.step = 0.05
	_volume.value = GameSettings.volume
	_volume.custom_minimum_size = Vector2(220, 16)
	_volume.focus_mode = Control.FOCUS_ALL
	_volume.value_changed.connect(func(v: float) -> void:
		GameSettings.volume = v
		_changed())
	add_child(_volume)
	_mute = _check("Couper les sons", GameSettings.muted, func(on: bool) -> void: GameSettings.muted = on)
	_fullscreen = _check("Plein écran (aussi F11)", GameSettings.fullscreen, func(on: bool) -> void: GameSettings.fullscreen = on)
	_large = _check("Texte agrandi (prend effet à la prochaine partie)", GameSettings.large_text, func(on: bool) -> void: GameSettings.large_text = on)
	_help = _check("Afficher l'aide des commandes au début de chaque partie", GameSettings.help_at_start, func(on: bool) -> void: GameSettings.help_at_start = on)
	# Début guidé (DEBUT_GUIDE.md §5) : réactivable pour un nouveau joueur sur cet appareil ; le désactiver pendant le
	# guide le termine aussitôt.
	_guide = _check("Début guidé (nouveau joueur sur cet appareil)", not GameSettings.guide_done, func(on: bool) -> void: GameSettings.guide_done = not on)
	_effects = _cycler("Secousses et flashs", GameSettings.EFFECTS_LABELS, GameSettings.effects_mode, func(i: int) -> void: GameSettings.effects_mode = i)
	_colorblind = _cycler("Aide daltonisme", GameSettings.COLORBLIND_LABELS, GameSettings.colorblind_mode, func(i: int) -> void: GameSettings.colorblind_mode = i)
	_cycler("Noms des boutons de manette", GameSettings.PAD_STYLE_LABELS, GameSettings.pad_style_mode, func(i: int) -> void: GameSettings.pad_style_mode = i)
	var steps: Array[String] = []
	for pct: int in range(0, 101, 10):
		steps.append("%d %%" % pct)
	_vibration = _cycler("Vibrations de la manette", steps, roundi(GameSettings.vibration / 10.0), func(i: int) -> void:
		GameSettings.vibration = i * 10
		Rumble.stop()
		Rumble.play(&"hurt"))  # aperçu de la force choisie
	_commands = Button.new()
	_commands.text = "Commandes (clavier et manette)…"
	_commands.add_theme_font_size_override("font_size", GameSettings.font(12))
	_commands.pressed.connect(_open_remap)
	_commands.focus_entered.connect(func() -> void: Sfx.play(&"ui_move"))
	add_child(_commands)
	_back = Button.new()
	_back.text = "Retour"
	_back.add_theme_font_size_override("font_size", GameSettings.font(12))
	_back.pressed.connect(func() -> void:
		Sfx.play(&"ui_ok")
		closed.emit())
	add_child(_back)
	_save_status = _label("")
	add_child(_save_status)
	_refresh_label()


## Cases resynchronisées avec les réglages à chaque ouverture (sans déclencher leur action) : ex. « Début guidé »
## décochée si le guide s'est terminé depuis la création du panneau.
func refresh_from_settings() -> void:
	if _guide != null:
		_guide.set_pressed_no_signal(not GameSettings.guide_done)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and is_visible_in_tree():
		refresh_from_settings()


func focus_first() -> void:
	refresh_from_settings()
	if _remap != null and _remap.visible:
		_remap.focus_first()
	else:
		_volume.grab_focus()


## Bouton qui fait défiler une liste de choix (valider = suivant ; fonctionne au clavier et à la manette).
func _cycler(title: String, labels: Array[String], index: int, setter: Callable) -> Button:
	var b := Button.new()
	b.add_theme_font_size_override("font_size", GameSettings.font(12))
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var state: Array[int] = [index]
	var refresh := func() -> void: b.text = "%s : %s" % [title, labels[state[0]]]
	b.tooltip_text = "Valider pour changer"
	refresh.call()
	b.pressed.connect(func() -> void:
		state[0] = (state[0] + 1) % labels.size()
		setter.call(state[0])
		refresh.call()
		_changed())
	b.focus_entered.connect(func() -> void: Sfx.play(&"ui_move"))
	add_child(b)
	return b


func _open_remap() -> void:
	if _remap == null:
		_remap = RemapPanel.new()
		_remap.closed.connect(_close_remap)
		add_child(_remap)
	for c: Node in get_children():
		if c is Control and c != _remap:
			(c as Control).visible = false
	_remap.visible = true
	_remap.refresh()
	_remap.focus_first()


func _close_remap() -> void:
	_remap.cancel_listening()
	_remap.visible = false
	for c: Node in get_children():
		if c is Control and c != _remap:
			(c as Control).visible = true
	_commands.grab_focus()


func _check(text: String, value: bool, setter: Callable) -> CheckButton:
	var c := CheckButton.new()
	c.text = text
	c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	c.button_pressed = value
	c.add_theme_font_size_override("font_size", GameSettings.font(12))
	c.toggled.connect(func(on: bool) -> void:
		setter.call(on)
		_changed())
	c.focus_entered.connect(func() -> void: Sfx.play(&"ui_move"))
	add_child(c)
	return c


func _changed() -> void:
	var error := GameSettings.save_settings()
	_save_status.text = "" if error == OK else GameSettings.SAVE_ERROR_MESSAGE
	GameSettings.apply()
	_refresh_label()
	Sfx.play(&"ui_move")


func _refresh_label() -> void:
	_volume_label.text = "Volume : %d %%%s   (gauche / droite pour régler)" % [int(round(GameSettings.volume * 100.0)), " — coupé" if GameSettings.muted else ""]


func _title(text: String) -> Label:
	var l := _label(text)
	l.add_theme_font_override("font", GameSettings.TITLE_FONT)
	l.add_theme_font_size_override("font_size", GameSettings.FONT_ENLARGED)
	return l


func _label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", GameSettings.font(12))
	return l


func _unhandled_input(event: InputEvent) -> void:
	if _remap != null and _remap.visible:
		return  # l'écran des commandes gère lui-même Échap / B
	# Le curseur de Godot ne réagit qu'aux flèches du clavier : la croix / le stick de la manette
	# sont traités ici quand le curseur de volume a le focus (menus 100 % jouables à la manette).
	if is_visible_in_tree() and _volume.has_focus() and not (event is InputEventKey):
		if event.is_action_pressed("ui_right", true):
			_volume.value = minf(_volume.value + _volume.step, _volume.max_value)
			get_viewport().set_input_as_handled()
			return
		if event.is_action_pressed("ui_left", true):
			_volume.value = maxf(_volume.value - _volume.step, _volume.min_value)
			get_viewport().set_input_as_handled()
			return
	if is_visible_in_tree() and event.is_action_pressed("ui_cancel"):
		closed.emit()
		get_viewport().set_input_as_handled()
