class_name PauseMenu
extends CanvasLayer
## Pause et fermeture volontaire (stabilisation J6, arbitrage du joueur) :
## - la PAUSE n'est jamais un abandon (solo : le jeu s'arrête ; coop en ligne : la partie continue,
##   le menu masque seulement les commandes du joueur local) ;
## - QUITTER pendant une expédition (hôte ou solo) est un ABANDON : avertissement clair, annulable ;
##   s'il est confirmé, l'expédition compte comme un échec, le monde est sauvegardé, puis le jeu se ferme ;
## - la fermeture de la fenêtre (croix, Alt+F4) passe par la même confirmation ;
## - l'invité qui quitte ne fait pas abandonner l'hôte : sa place lui reste réservée.
## Une panne brutale (plantage, processus tué, coupure de courant) ne passe par AUCUN de ces chemins :
## elle reste éligible à la reprise technique (on ne peut pas la distinguer d'un plantage réel).

signal resume_requested
signal quit_confirmed
signal menu_confirmed

const PANEL_COLOR := Color(0.05, 0.05, 0.08, 0.9)

var arena: TestArena
var confirming: bool = false
var _confirmed_quit_effect: StringName = &""

var _panel: PanelContainer
var _title: Label
var _text: Label
var _help_scroll: ScrollContainer
var _help_actions: HBoxContainer
var _help_back: Button
var _text_index: int
var _btn_a: Button
var _btn_b: Button
var _btn_opt: Button
var _btn_help: Button
var _btn_hud_help: Button
var _btn_menu: Button
## « Passer le guide » : seulement pendant le début guidé (DEBUT_GUIDE.md §5).
var _btn_guide: Button
## « Changer de héros » : seulement au refuge (et en rencontre de test), comme la touche Tab.
var _btn_swap: Button
var _ultimate_buttons: Array[Button] = []
## Écran courant : aide affichée ; confirmation de retour au menu (plutôt que de quitter le jeu).
var helping: bool = false
var to_menu: bool = false
var _options: OptionsPanel
## V2.5 : talents, voie et arme (au refuge seulement, comme le changement de héros).
var _progress: ProgressPanel
var _btn_prog: Button
var _box: VBoxContainer
var _btn_map: Button
var _biome_map: BiomeMap
var _btn_teleport: Button
var _btn_world_map: Button
var _btn_carnet: Button
var _world_map: WorldMap
var _map_visit: int = -1
var _coop_maps: Dictionary = {}
var _travel_error: Label


func _init() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false


func _ready() -> void:
	var root := CenterContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_COLOR
	style.set_content_margin_all(10)
	_panel.add_theme_stylebox_override("panel", style)
	_panel.custom_minimum_size = Vector2(360, 0)
	root.add_child(_panel)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(520, 310)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	_title = Label.new()
	_title.add_theme_font_override("font", GameSettings.TITLE_FONT)
	_title.add_theme_font_size_override("font_size", GameSettings.FONT_ENLARGED)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_title)
	_btn_hud_help = Button.new()
	_btn_hud_help.text = "Afficher l’aide à l’écran"
	_btn_hud_help.focus_entered.connect(func() -> void: Sfx.play(&"ui_move"))
	_btn_hud_help.pressed.connect(func() -> void:
		if arena != null and arena.hud != null:
			arena.hud.show_commands_help()
			close())
	_text = Label.new()
	_text.add_theme_font_size_override("font_size", GameSettings.font(11))
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(340, 0)
	box.add_child(_text)
	_text_index = _text.get_index()
	_help_scroll = HowToPlay.reading_pane(196.0)
	_help_scroll.hide()
	box.add_child(_help_scroll)
	_help_actions = HBoxContainer.new()
	_help_actions.hide()
	box.add_child(_help_actions)
	_btn_hud_help.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_help_actions.add_child(_btn_hud_help)
	_help_back = Button.new()
	_help_back.text = "Retour"
	_help_back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_help_back.pressed.connect(_on_a)
	_help_back.focus_entered.connect(func() -> void: Sfx.play(&"ui_move"))
	_help_actions.add_child(_help_back)
	_btn_hud_help.focus_neighbor_right = _btn_hud_help.get_path_to(_help_back)
	_help_back.focus_neighbor_left = _help_back.get_path_to(_btn_hud_help)
	_btn_a = Button.new()
	_btn_opt = Button.new()
	_btn_help = Button.new()
	_btn_menu = Button.new()
	_btn_guide = Button.new()
	_btn_swap = Button.new()
	_btn_b = Button.new()
	_btn_prog = Button.new()
	for b: Button in [_btn_a, _btn_swap, _btn_prog, _btn_guide, _btn_opt, _btn_help, _btn_menu, _btn_b]:
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.add_theme_font_size_override("font_size", GameSettings.font(12))
		b.focus_entered.connect(func() -> void: Sfx.play(&"ui_move"))
		box.add_child(b)
	for index: int in 2:
		var choice := Button.new()
		choice.add_theme_font_size_override("font_size", GameSettings.font(12))
		choice.focus_entered.connect(func() -> void: Sfx.play(&"ui_move"))
		choice.pressed.connect(_choose_ultimate.bind(index))
		box.add_child(choice)
		box.move_child(choice, _btn_swap.get_index() + 1 + index)
		choice.hide()
		_ultimate_buttons.append(choice)
	_btn_opt.text = "Options…"
	_btn_help.text = "Comment jouer"
	_btn_menu.text = "Menu principal…"
	_btn_guide.text = "Passer le guide"
	_btn_guide.pressed.connect(skip_guide)
	_btn_prog.text = "Progression (talents, voie, arme)…"
	_btn_prog.pressed.connect(_show_progress)
	_btn_swap.text = "Changer de héros"
	_btn_swap.pressed.connect(func() -> void:
		close()
		arena.ask_swap_hero())
	_btn_a.pressed.connect(_on_a)
	_btn_b.pressed.connect(_on_b)
	_btn_opt.pressed.connect(_show_options)
	_btn_help.pressed.connect(_show_help)
	_btn_menu.pressed.connect(open_menu_confirmation)
	# Options (J7) : volume, son coupé, plein écran… sans quitter la partie.
	_options = OptionsPanel.new()
	_options.visible = false
	box.add_child(_options)
	_options.closed.connect(_show_pause)
	_progress = ProgressPanel.new()
	_progress.visible = false
	box.add_child(_progress)
	_progress.closed.connect(_show_pause)
	_box = box


## Ouvre la pause (ou directement la confirmation si l'on demande à quitter).
func open(ask_quit: bool) -> void:
	visible = true
	if ask_quit:
		_show_confirm()
	else:
		_show_pause()


func open_menu_confirmation() -> void:
	visible = true
	to_menu = true
	_show_confirm()


func confirms_checkpoint_exit() -> bool:
	return visible and confirming and _confirmed_quit_effect == &"checkpoint"


func close() -> void:
	_restore_pause_text()
	_btn_hud_help.hide()
	_hide_biome_map()
	_hide_world_map()
	visible = false
	confirming = false
	resume_requested.emit()


## Le début guidé est-il en cours pour le joueur local ?
func guide_running() -> bool:
	return arena != null and arena.guide != null and is_instance_valid(arena.guide) and arena.guide.active


## Passe le guide (mémorisé sur cet appareil) et reprend la partie.
func skip_guide() -> void:
	if guide_running():
		arena.guide.skip()
	close()


func _show_progress() -> void:
	if _btn_carnet != null:
		_btn_carnet.hide()
	_hide_ultimate_choices()
	_hide_world_map()
	if _btn_map != null:
		_btn_map.hide()
	_btn_guide.visible = false
	_btn_swap.visible = false
	_btn_prog.visible = false
	for c: Control in [_title, _text, _btn_a, _btn_opt, _btn_help, _btn_menu, _btn_b]:
		c.visible = false
	_progress.arena = arena
	_progress.visible = true
	_progress.open()


func _show_options() -> void:
	if _btn_carnet != null:
		_btn_carnet.hide()
	_hide_ultimate_choices()
	_hide_world_map()
	if _btn_map != null:
		_btn_map.hide()
	_btn_guide.visible = false
	_btn_swap.visible = false
	_btn_prog.visible = false
	for c: Control in [_title, _text, _btn_a, _btn_opt, _btn_help, _btn_menu, _btn_b]:
		c.visible = false
	_options.visible = true
	_options.focus_first()


## Carnet des repères (essai P04 G07) : même fonctionnement que l'aide, « Retour » ramène à la pause.
func _show_carnet() -> void:
	_restore_pause_text()
	_btn_hud_help.hide()
	_hide_ultimate_choices()
	_hide_world_map()
	if _btn_map != null:
		_btn_map.hide()
	helping = true
	_btn_guide.visible = false
	_btn_swap.visible = false
	_btn_prog.visible = false
	for c: Control in [_btn_opt, _btn_help, _btn_menu, _btn_b, _btn_carnet]:
		if c != null:
			c.visible = false
	_title.text = "Carnet"
	_text.text = arena.carnet_text()
	_btn_a.text = "Retour"
	_btn_a.grab_focus()


## Comment jouer (adapté au clavier ou à la manette) ; « Reprendre » ramène à la pause.
func _show_help() -> void:
	_hide_ultimate_choices()
	_hide_world_map()
	if _btn_map != null:
		_btn_map.hide()
	helping = true
	_btn_guide.visible = false
	_btn_swap.visible = false
	_btn_prog.visible = false
	for c: Control in [_btn_opt, _btn_help, _btn_menu, _btn_b, _btn_carnet]:
		if c != null:
			c.visible = false
	_title.text = "Comment jouer"
	if _text.get_parent() != _help_scroll:
		_text.reparent(_help_scroll, false)
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_help_scroll.show()
	_help_scroll.scroll_vertical = 0
	_text.text = HowToPlay.text(arena.local_hero() if is_instance_valid(arena) else null)
	_text.add_theme_font_size_override("font_size", GameSettings.font(12))
	_btn_hud_help.add_theme_font_size_override("font_size", GameSettings.font(12))
	_help_back.add_theme_font_size_override("font_size", GameSettings.font(12))
	_btn_hud_help.show()
	_help_actions.show()
	_btn_a.hide()
	_help_back.grab_focus()


func _restore_pause_text() -> void:
	if _text.get_parent() == _help_scroll:
		_text.reparent(_box, false)
		_box.move_child(_text, _text_index)
	_help_scroll.hide()
	_help_actions.hide()
	_btn_a.show()


func _show_pause() -> void:
	_restore_pause_text()
	_btn_hud_help.hide()
	_hide_biome_map()
	_hide_world_map()
	if arena != null and arena.can_view_biome_map():
		if _btn_map == null:
			_btn_map = Button.new()
			_btn_map.text = "Carte locale"
			_btn_map.add_theme_font_size_override("font_size", GameSettings.font(12))
			_btn_map.focus_entered.connect(func() -> void: Sfx.play(&"ui_move"))
			_btn_map.pressed.connect(_show_biome_map)
			_box.add_child(_btn_map)
			_box.move_child(_btn_map, _btn_a.get_index() + 1)
		_btn_map.show()
	if arena != null and arena.can_view_world_map():
		if _btn_world_map == null:
			_btn_world_map = Button.new()
			_btn_world_map.text = "Carte du monde"
			_btn_world_map.add_theme_font_size_override("font_size", GameSettings.font(12))
			_btn_world_map.focus_entered.connect(func() -> void: Sfx.play(&"ui_move"))
			_btn_world_map.pressed.connect(_show_world_map)
			_box.add_child(_btn_world_map)
			# Correctif CI : la carte du monde vient APRÈS la carte locale (Reprendre → Carte locale → Carte du monde).
			var after: Control = _btn_map if _btn_map != null else _btn_a
			_box.move_child(_btn_world_map, after.get_index() + 1)
		_btn_world_map.show()
	# P04 · G07, lot 2 (essai) : le carnet personnel des repères.
	if arena != null and arena.can_view_carnet():
		if _btn_carnet == null:
			_btn_carnet = Button.new()
			_btn_carnet.text = "Carnet"
			_btn_carnet.add_theme_font_size_override("font_size", GameSettings.font(12))
			_btn_carnet.focus_entered.connect(func() -> void: Sfx.play(&"ui_move"))
			_btn_carnet.pressed.connect(_show_carnet)
			_box.add_child(_btn_carnet)
			_box.move_child(_btn_carnet, _btn_help.get_index())
		_btn_carnet.show()
	elif _btn_carnet != null:
		_btn_carnet.hide()
	for c: Control in [_title, _text, _btn_a, _btn_opt, _btn_help, _btn_menu, _btn_b]:
		c.visible = true
	_btn_guide.visible = guide_running()
	_btn_swap.visible = arena != null and arena.can_swap_here()
	_btn_prog.visible = _btn_swap.visible
	_options.visible = false
	_progress.visible = false
	confirming = false
	helping = false
	to_menu = false
	_title.text = "Pause"
	_text.add_theme_font_size_override("font_size", GameSettings.font(11))
	_text.text = "La partie est arrêtée." if arena.pause_stops_world() else "Coop en ligne : la partie continue pendant que ce menu est ouvert."
	_refresh_ultimate_choices()
	_btn_a.text = "Reprendre"
	_btn_b.text = "Quitter le jeu…"
	_btn_a.grab_focus()


func _process(_delta: float) -> void:
	if not visible:
		return
	if arena != null and arena.coop_biomes_active and (_map_is_open() or _world_map_is_open()):
		if not _coop_map_visit_current():
			close()
			return
		var maps := arena.coop_maps()
		if maps != _coop_maps:
			if _map_is_open():
				_show_biome_map(false)
			else:
				_show_world_map(false)
	elif on_main_page():
		_refresh_ultimate_choices()


func _coop_map_visit_current() -> bool:
	return not arena.coop_biomes_active or (not arena._client_loading \
		and _map_visit == arena.coop_travel_visit() and arena._client_announced_visit <= _map_visit)


func _remember_coop_maps(focus_back: bool) -> void:
	if arena.coop_biomes_active:
		_map_visit = arena.coop_travel_visit()
		_coop_maps = arena.coop_maps()
	if focus_back:
		_btn_a.grab_focus()


func show_travel_error(reason: String) -> void:
	if _travel_error == null:
		_travel_error = Label.new()
		_travel_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_travel_error.add_theme_font_size_override("font_size", GameSettings.font(11))
		_box.add_child(_travel_error)
		_box.move_child(_travel_error, _text.get_index() + 1)
	_travel_error.text = reason
	_travel_error.show()


func _hide_ultimate_choices() -> void:
	for button: Button in _ultimate_buttons:
		button.hide()


func _refresh_ultimate_choices() -> void:
	var h: Hero = arena.local_hero() if arena != null and arena.encounter == SectorDefs.START else null
	var choices: Array[StringName] = []
	if h != null and not h.absent and not h.is_dead():
		choices = h.ultimate_choices()
	for index: int in _ultimate_buttons.size():
		var button := _ultimate_buttons[index]
		button.visible = index < choices.size()
		if button.visible:
			var id := choices[index]
			button.text = "%s · %s" % ["Équipé" if id == h.ultimate_id else "Équiper", Hero.ultimate_name(id)]


func _choose_ultimate(index: int) -> void:
	var h := arena.local_hero()
	if h != null:
		var choices := h.ultimate_choices()
		if index < choices.size():
			arena.ask_equip_ultimate(choices[index])
	_refresh_ultimate_choices()


func _show_biome_map(focus_back: bool = true) -> void:
	if arena == null:
		return
	var organica_chart := arena.organica_chart_view()
	var chart := arena.biome_map_chart() if organica_chart.is_empty() else organica_chart
	if chart.is_empty():
		return
	if _biome_map == null:
		_biome_map = BiomeMap.new()
		_box.add_child(_biome_map)
		_box.move_child(_biome_map, _btn_a.get_index())
	for c: Control in [_btn_swap, _btn_prog, _btn_guide, _btn_map, _btn_world_map, _btn_opt, _btn_help, _btn_menu, _btn_b, _btn_carnet]:
		if c != null:
			c.hide()
	_hide_ultimate_choices()
	var forest: bool = arena.run.get("biome", "") == String(BiomeLayout.FORET)
	_title.text = "Carte de la Forêt" if forest else "Carte des Puits"
	if arena.run.get("biome", "") == String(BiomeLayout.CRETES):
		_title.text = "Carte des Crêtes"
	_text.text = "En doré, votre salle actuelle."
	if arena.coop_biomes_active and not arena.biome_teleport_stations().is_empty():
		_text.text += " Pour voyager, rejoignez ensemble le repère d’une salle dégagée."
	if organica_chart.is_empty():
		_biome_map.show_chart(chart, arena.biome_teleport_stations())
	else:
		_title.text = "Carte personnelle d’Organica"
		_text.text = "Les salles et les passages restent tels que vous les avez observés."
		_biome_map.show_organica_chart(organica_chart)
	var destination := arena.biome_teleport_destination() if organica_chart.is_empty() else &""
	if destination != &"":
		if _btn_teleport == null:
			_btn_teleport = Button.new()
			_btn_teleport.add_theme_font_size_override("font_size", GameSettings.font(12))
			_btn_teleport.focus_entered.connect(func() -> void: Sfx.play(&"ui_move"))
			_btn_teleport.pressed.connect(_on_teleport)
			_box.add_child(_btn_teleport)
			_box.move_child(_btn_teleport, _btn_a.get_index() + 1)
		var travel_label := "Voyager par les racines" if forest else "Voyager vers la borne"
		_btn_teleport.text = "%s · %s" % [travel_label, BiomeMap.ROOMS[destination][1]]
		_btn_teleport.show()
	elif _btn_teleport != null:
		if _btn_teleport.has_focus():
			_btn_a.grab_focus()
		_btn_teleport.hide()
	_btn_a.text = "Retour"
	_remember_coop_maps(focus_back)


func _on_teleport() -> void:
	if arena != null and _map_is_open() and _coop_map_visit_current() \
			and arena.teleport_in_biome(arena.biome_teleport_destination()):
		close()


func _map_is_open() -> bool:
	return _biome_map != null and _biome_map.visible


func _hide_biome_map() -> void:
	if _travel_error != null:
		_travel_error.hide()
	if _btn_teleport != null:
		_btn_teleport.hide()
	if _btn_map != null:
		_btn_map.hide()
	if _biome_map != null:
		_biome_map.hide()


func _show_world_map(focus_back: bool = true) -> void:
	if arena == null or not arena.can_view_world_map():
		return
	if focus_back:
		_hide_biome_map()
		_hide_world_map()
	if _world_map == null:
		_world_map = WorldMap.new()
		_box.add_child(_world_map)
		_box.move_child(_world_map, _btn_a.get_index())
		_world_map.destination_requested.connect(_on_world_destination)
	for control: Control in [_btn_swap, _btn_prog, _btn_guide, _btn_opt, _btn_help, _btn_menu, _btn_b]:
		control.hide()
	if _btn_carnet != null:
		_btn_carnet.hide()
	var context := arena.world_map_context()
	_hide_ultimate_choices()
	_title.text = "Carte du monde"
	_text.text = "Choisissez votre départ en franchissant un seuil du Refuge." if context.is_empty() \
		else "Les départs s’ouvrent à la sortie du biome, après la victoire."
	if arena.coop_biomes_active and not context.is_empty():
		_text.text += " Réunissez les deux héros au repère de la sortie."
	var current: Variant = context.get("biome_id", "")
	if current is String or current is StringName:
		var missing := WorldGraph.missing_after_boss(StringName(current), context)
		if missing != &"":
			_text.text += "\nLa Retenue exige la victoire sur chaque biome à boss. Boss manquant : %s." % WorldGraph.biome(missing)["title"]
	_world_map.show_routes(context, arena.can_travel_world_map,
		arena.experimental_biomes or arena.coop_biomes_active, arena.public_cretes_enabled(), arena.public_foret_enabled())
	_world_map.show()
	_btn_a.text = "Retour"
	_remember_coop_maps(focus_back)
	if focus_back == false and get_viewport().gui_get_focus_owner() == null:
		_btn_a.grab_focus()


func _on_world_destination(destination: StringName) -> void:
	if _world_map_is_open() and arena != null and _coop_map_visit_current() and arena.travel_world_map(destination):
		close()


func _world_map_is_open() -> bool:
	return _world_map != null and _world_map.visible


func _hide_world_map() -> void:
	if _btn_world_map != null:
		_btn_world_map.hide()
	if _world_map != null:
		_world_map.hide()


## Message ajouté au-dessus du texte de pause.
func say(text: String) -> void:
	_text.text = text + "\n" + _text.text


func on_main_page() -> bool:
	return not confirming and not helping and not _options.visible and not _progress.visible and not _map_is_open() and not _world_map_is_open()


func _show_confirm() -> void:
	_restore_pause_text()
	_btn_hud_help.hide()
	_hide_ultimate_choices()
	# Relecture GPT de Floz : depuis le Carnet (ou l'aide) aussi, le bouton de confirmation revient,
	# et « Annuler » ne doit pas se croire encore sur la page précédente.
	_btn_b.show()
	helping = false
	_hide_biome_map()
	_hide_world_map()
	confirming = true
	_btn_guide.visible = false
	_btn_swap.visible = false
	_btn_prog.visible = false
	for c: Control in [_btn_opt, _btn_help, _btn_menu]:
		c.visible = false
	if _btn_carnet != null:
		_btn_carnet.hide()
	_title.text = "Revenir au menu ?" if to_menu else "Quitter ?"
	_confirmed_quit_effect = arena.quit_effect()
	_text.text = arena.quit_warning()
	_btn_a.text = "Annuler (continuer à jouer)"
	if _confirmed_quit_effect == &"checkpoint":
		_btn_b.text = "Conserver le seuil et revenir au menu" if to_menu else "Conserver le seuil et quitter"
	elif to_menu:
		_btn_b.text = "Abandonner l'expédition et revenir au menu" if _confirmed_quit_effect == &"abandon" else "Menu principal"
	else:
		_btn_b.text = "Quitter et abandonner l'expédition" if _confirmed_quit_effect == &"abandon" else "Quitter"
	_btn_a.grab_focus()  # la touche de validation par défaut ANNULE : pas d'abandon par réflexe


func _on_a() -> void:
	if _world_map_is_open():
		_show_pause()
		if _btn_world_map != null and _btn_world_map.visible:
			_btn_world_map.grab_focus()
		return
	if _map_is_open():
		_show_pause()
		_btn_map.grab_focus()
		return
	if helping or (confirming and to_menu):
		_show_pause()
		return
	close()


func _on_b() -> void:
	if not confirming:
		_show_confirm()  # toujours une confirmation avant de fermer
		return
	# En coop le monde continue ; la promesse affichée n’est plus valable
	# si le seuil commun ou la règle de sortie a changé entre-temps.
	if arena.quit_effect() != _confirmed_quit_effect:
		_show_confirm()
		say("La situation a changé. Vérifiez la nouvelle conséquence avant de confirmer.")
		return
	visible = false
	if to_menu:
		menu_confirmed.emit()
	else:
		quit_confirmed.emit()


func _input(event: InputEvent) -> void:
	if visible and is_instance_valid(_help_scroll) and _help_scroll.is_visible_in_tree() and HowToPlay.scroll_input(_help_scroll, event):
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		if _map_is_open() or _world_map_is_open():
			_on_a()
		elif confirming or helping or _progress.visible:
			_show_pause()
		else:
			close()
		get_viewport().set_input_as_handled()
