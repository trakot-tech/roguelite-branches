class_name Hud
extends CanvasLayer
## HUD de prototype. Polices internes >= 12 px (= 36 px à l'écran en plein écran 1080p, x3).
## Les commandes de départ attendent un premier déplacement réel. F1 rouvre l'aide.

const STATUS_FONT_SIZE: int = 14
const HELP_FONT_SIZE: int = 12
## Début guidé, E8 : taille de l'invite « prendre » / « boire » renforcée (au lieu de HELP_FONT_SIZE).
const GUIDE_EMPHASIS_FONT_SIZE: int = 14
const HELP_TEXT := "Flèches/ZQSD : bouger · Espace : saut · Bas + Espace : descendre\nJ ou X : attaque · K ou C : zone · L, V ou Maj : esquive · E : prendre / relever\nSabreur / Mage : I lourde · U défense / bouclier · O percée / éclats · P ultime\nÉchap : pause (aide, options) · Tab : héros (refuge) · F1 : aide\nManette : A saut · X attaque · Y lourde · B zone · RB esquive · LB interagir · Start pause\nSabreur / Mage : LT défense · clic stick G rapide · clic stick D ultime · stick D : visée du Mage"
const BOSS_BAR_WIDTH: float = 190.0
const RIGHT_X: float = 332.0
const RIGHT_WIDTH: float = 300.0
const TEAM_WIDTH: float = 310.0
const HEALTH_BAR_HEIGHT: float = 7.0
const MASTERY_NOTICE_TIME: float = 2.2
const RunMastery = Hero.RunMastery

signal rescue_abandon_confirmed
signal rescue_menu_requested

var _rescue_panel: PanelContainer
var _rescue_message: Label
var _rescue_prompt: Label
var _rescue_start: Button
var _rescue_menu: Button
var _rescue_cancel: Button
var _rescue_confirm: Button
var _rescue_confirmation: HBoxContainer


@export var hero: Hero
## Partenaire en coop (null en solo).
var partner: Hero
## Consigne de passage (sorties), état d'expédition et aller-retour réseau (invité).
var gate_hint: String = ""
var run_info: Dictionary = {}
var corruption_text: String = ""
var ping_ms: float = -1.0

var encounter_name: String = ""
## G10 : test natif volontaire. Le HUD historique ne change pas sans le flag.
var p04_readability_trial: bool = false
var banner: String = ""
## Message de CE joueur seulement (jamais envoyé à l'autre joueur), affiché sous la bannière.
var local_notice: String = ""
## État du profil de CE joueur, indépendant des messages de visite ou de connexion.
var profile_notice: String = ""
## Conversation avec un PNJ ouverte (NpcTalk) : les consignes centrales s'effacent sous la boîte de dialogue.
var dialogue_open: bool = false
## Début guidé (DebutGuide) : guide du Refuge en cours ; E8 = invites « prendre » / « boire » renforcées (plus grandes)
## jusqu'au premier geste, pendant la 1re expédition.
var guide_active: bool = false
var guide_take_pending: bool = false
var guide_drink_pending: bool = false

var _status: Label
var _help_label: Label
var _coop: Label
var _revive: Label
var _hero_hp: ProgressBar
var _partner_hp: ProgressBar
var _hint: Label
var _run: Label
var _encounter: Label
var _help_panel: PanelContainer
var _help_requested: bool = true
var _intro_help: bool = true
var _help_hero: Hero
var _help_encounter: String = ""
var _help_motion_x: float = 0.0
var _help_walked: float = 0.0
var _boss_bar: Control
var _boss_label: Label
var _banner: Label
var _mastery_notice: Label
var _mastery_hero: Hero
var _mastery_hero_id: StringName
var _mastery_tiers: Array[int] = [0, 0, 0]
var _mastery_queue: Array[String] = []
var _mastery_timer: float = 0.0
## J5-b : équipement de l'expédition et panneau de récompense.
var _loadout: RichTextLabel
var _reward: RichTextLabel
## Minimap passive, créée uniquement lors du premier passage dans l'essai Organica.
var organica_minimap: OrganicaMinimap
## Bilan d'expédition (panneau modal au refuge), null si fermé.
var report_panel: ExpeditionReport
var final_carton: ExpeditionReport


func _ready() -> void:
	# La marche d’entrée est observée après le pas du héros, pas après un rendu.
	process_physics_priority = Combat.PRIORITY_HERO + 1
	_status = _make_label(STATUS_FONT_SIZE)
	_status.position = Vector2(8, 4)
	_configure_team_label(_status, TEAM_WIDTH)
	_hero_hp = _make_health_bar(Color(0.4, 0.9, 0.65))
	_encounter = _make_label(STATUS_FONT_SIZE)
	_encounter.add_theme_font_override("font", GameSettings.TITLE_FONT)
	_encounter.position = Vector2(RIGHT_X, 4)
	_configure_right_label(_encounter)
	_coop = _make_label(HELP_FONT_SIZE)
	_configure_team_label(_coop, TEAM_WIDTH)
	_partner_hp = _make_health_bar(Color(0.45, 0.8, 1.0))
	_revive = _make_label(HELP_FONT_SIZE)
	_configure_team_label(_revive, 620.0)
	_hint = _make_label(HELP_FONT_SIZE)
	_hint.position = Vector2(20, 128)
	_hint.size = Vector2(600, 18)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_color_override("font_color", Color(0.6, 1.0, 0.8))
	_run = _make_label(HELP_FONT_SIZE)
	_configure_right_label(_run)
	_build_help()
	_build_boss_bar()
	_banner = _make_label(STATUS_FONT_SIZE)
	_banner.add_theme_font_override("font", GameSettings.TITLE_FONT)
	_banner.position = Vector2(20, 150)
	_banner.size = Vector2(600, 20)
	_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mastery_notice = _make_label(HELP_FONT_SIZE)
	_mastery_notice.add_theme_font_override("font", GameSettings.BODY_FONT)
	_mastery_notice.add_theme_color_override("font_color", Color(0.6, 1.0, 0.8))
	_configure_right_label(_mastery_notice)
	_mastery_notice.hide()
	_loadout = _make_icon_label(HORIZONTAL_ALIGNMENT_RIGHT, GameSettings.font(HELP_FONT_SIZE))
	_loadout.position.x = RIGHT_X
	_loadout.size.x = RIGHT_WIDTH
	_reward = _make_icon_label(HORIZONTAL_ALIGNMENT_CENTER, GameSettings.font(HELP_FONT_SIZE))
	_reward.position = Vector2(20, 180)
	_reward.size.x = 600
	_reward.add_theme_color_override("default_color", Color(1.0, 0.92, 0.7))


func show_rescue_panel(message: String) -> void:
	if _rescue_panel == null:
		_build_rescue_panel()
	_rescue_message.text = message
	if not _rescue_panel.visible:
		_rescue_panel.show()
		_set_rescue_confirmation(false)


func hide_rescue_panel() -> void:
	if _rescue_panel != null:
		_rescue_panel.hide()


func focus_rescue_panel() -> void:
	if is_instance_valid(_rescue_panel) and _rescue_panel.visible:
		(_rescue_cancel if _rescue_confirmation.visible else _rescue_start).grab_focus()


func _rescue_label(text: String, size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_override("font", GameSettings.BODY_FONT)
	label.add_theme_font_size_override("font_size", GameSettings.font(size))
	label.add_theme_color_override("font_color", Color.WHITE)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


func _rescue_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 25.0
	button.add_theme_font_size_override("font_size", GameSettings.font(14))
	return button


func _build_rescue_panel() -> void:
	_rescue_panel = PanelContainer.new()
	_rescue_panel.name = "CoopRescue"
	_rescue_panel.position = Vector2(88, 154)
	_rescue_panel.custom_minimum_size.x = 464
	_rescue_panel.hide()
	var frame := StyleBoxFlat.new()
	frame.bg_color = Color(0.07, 0.07, 0.07)
	frame.border_color = Color(0.82, 0.82, 0.82)
	frame.set_border_width_all(2)
	frame.set_content_margin_all(10.0)
	_rescue_panel.add_theme_stylebox_override("panel", frame)
	add_child(_rescue_panel)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 6)
	_rescue_panel.add_child(rows)
	var header := HBoxContainer.new()
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	header.add_theme_constant_override("separation", 7)
	rows.add_child(header)
	# Pictogramme indépendant de la couleur, toujours lisible sans teinte.
	var badge := PanelContainer.new()
	badge.custom_minimum_size = Vector2(24, 24)
	var ink := StyleBoxFlat.new()
	ink.bg_color = Color(0.88, 0.88, 0.88)
	ink.set_corner_radius_all(3)
	badge.add_theme_stylebox_override("panel", ink)
	header.add_child(badge)
	var icon := _rescue_label("!", 18)
	icon.add_theme_color_override("font_color", Color(0.05, 0.05, 0.05))
	badge.add_child(icon)
	_rescue_message = _rescue_label("", 16)
	header.add_child(_rescue_message)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 8)
	rows.add_child(actions)
	_rescue_start = _rescue_button("Abandonner")
	actions.add_child(_rescue_start)
	_rescue_start.pressed.connect(func() -> void: _set_rescue_confirmation(true))
	_rescue_menu = _rescue_button("Retour au menu…")
	actions.add_child(_rescue_menu)
	_rescue_menu.pressed.connect(func() -> void: rescue_menu_requested.emit())
	_rescue_prompt = _rescue_label("L’expédition comptera comme un échec.", 14)
	rows.add_child(_rescue_prompt)
	_rescue_confirmation = HBoxContainer.new()
	_rescue_confirmation.alignment = BoxContainer.ALIGNMENT_CENTER
	_rescue_confirmation.add_theme_constant_override("separation", 8)
	rows.add_child(_rescue_confirmation)
	_rescue_cancel = _rescue_button("Annuler")
	_rescue_confirm = _rescue_button("Confirmer l’abandon")
	_rescue_confirmation.add_child(_rescue_cancel)
	_rescue_confirmation.add_child(_rescue_confirm)
	_rescue_cancel.pressed.connect(func() -> void: _set_rescue_confirmation(false))
	_rescue_confirm.pressed.connect(func() -> void:
		if _rescue_panel.visible and _rescue_confirmation.visible:
			rescue_abandon_confirmed.emit())


func _set_rescue_confirmation(active: bool) -> void:
	_rescue_start.visible = not active
	_rescue_menu.visible = not active
	_rescue_prompt.visible = active
	_rescue_confirmation.visible = active
	focus_rescue_panel()


func _make_label(font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", GameSettings.font(font_size))
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 3)
	add_child(label)
	return label


var _coop_bell_objective_alpha := 0.0


func show_coop_bell_objective(alpha: float) -> void:
	_coop_bell_objective_alpha = alpha


func _make_icon_label(alignment: HorizontalAlignment, font_size: int) -> RichTextLabel:
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.scroll_active = false
	label.horizontal_alignment = alignment
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.focus_mode = Control.FOCUS_NONE
	label.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	label.add_theme_font_size_override("normal_font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 3)
	add_child(label)
	return label


func _set_icon_text(label: RichTextLabel, text: String) -> void:
	if label.text != text:
		label.text = text


func _configure_team_label(label: Label, width: float) -> void:
	label.size.x = width
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.hide()


func _configure_right_label(label: Label) -> void:
	label.position.x = RIGHT_X
	label.size.x = RIGHT_WIDTH
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func set_organica_minimap(active: bool, projection: Dictionary) -> void:
	if not active:
		if is_instance_valid(organica_minimap):
			organica_minimap.hide()
		return
	if not is_instance_valid(organica_minimap):
		organica_minimap = OrganicaMinimap.new()
		organica_minimap.name = "OrganicaMinimap"
		add_child(organica_minimap)
		organica_minimap.size = OrganicaMinimap.PANEL_SIZE
	_place_organica_minimap()
	organica_minimap.set_projection(projection)
	organica_minimap.show()


func _place_organica_minimap() -> void:
	organica_minimap.position = Vector2(maxf(8.0, get_viewport().get_visible_rect().size.x
		- organica_minimap.size.x - 8.0), 4.0)


func _organica_minimap_open() -> bool:
	return is_instance_valid(organica_minimap) and organica_minimap.visible


func _right_column_width() -> float:
	if not _organica_minimap_open():
		return RIGHT_WIDTH
	return clampf(organica_minimap.position.x - RIGHT_X - 6.0, 40.0, RIGHT_WIDTH)


func _make_health_bar(fill: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.05, 0.05, 0.08, 0.9)
	track.border_color = Color(0.7, 0.75, 0.8)
	track.set_border_width_all(1)
	var foreground := StyleBoxFlat.new()
	foreground.bg_color = fill
	foreground.set_content_margin_all(1)
	bar.add_theme_stylebox_override("background", track)
	bar.add_theme_stylebox_override("fill", foreground)
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.size = Vector2(120, HEALTH_BAR_HEIGHT)
	bar.hide()
	add_child(bar)
	return bar


func _build_help() -> void:
	_help_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.05, 0.08, 0.78)
	style.set_content_margin_all(6)
	_help_panel.add_theme_stylebox_override("panel", style)
	_help_panel.position = Vector2(8, 80)
	var label := Label.new()
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_help_panel.size.x = 624
	label.text = _commands_help_text()
	_help_label = label
	label.add_theme_font_size_override("font_size", GameSettings.font(HELP_FONT_SIZE))
	_help_panel.add_child(label)
	add_child(_help_panel)
	_help_requested = GameSettings.help_at_start
	_intro_help = _help_requested
	_help_panel.visible = _help_requested


func _build_boss_bar() -> void:
	_boss_bar = Control.new()
	_boss_bar.draw.connect(_draw_boss_bar)
	add_child(_boss_bar)
	_boss_label = _make_label(HELP_FONT_SIZE)
	_configure_right_label(_boss_label)


## Affiche le bilan d'expédition (remplace la bannière tant qu'il est ouvert).
func show_report(report: Dictionary) -> void:
	if report_panel != null and is_instance_valid(report_panel):
		report_panel.queue_free()
	_help_requested = false
	_help_panel.hide()
	report_panel = ExpeditionReport.new()
	report_panel.setup(report)
	add_child(report_panel)
	if is_instance_valid(final_carton):
		move_child(final_carton, -1)
		final_carton.button.grab_focus.call_deferred()


func show_final_carton() -> ExpeditionReport:
	if is_instance_valid(final_carton):
		return final_carton
	final_carton = ExpeditionReport.new()
	final_carton.setup({"win": true, "title": "Hautcreux traversé. Fin de la démo.", "carton": true})
	add_child(final_carton)
	final_carton.closed.connect(_on_final_carton_closed)
	return final_carton


func _on_final_carton_closed() -> void:
	final_carton = null
	if is_instance_valid(report_panel):
		report_panel.button.grab_focus.call_deferred()


func is_help_visible() -> bool:
	return _help_panel.visible


## Aide des commandes : texte d'origine tant que rien n'est remappé, sinon les commandes réelles.
static func help_text() -> String:
	if not InputRemap.is_custom():
		if not InputHints.playstation():
			return HELP_TEXT
		return HELP_TEXT.get_slice("\nManette", 0) + "\nManette PS : Croix saut · Carré attaque · Triangle lourde · Rond zone · R1 esquive · L1 interagir · Options pause\nSabreur / Mage : L2 défense · L3 rapide · R3 ultime"
	var mv: String = "/".join([InputRemap.keys_text(&"move_left"), InputRemap.keys_text(&"move_right")])
	return "Bouger : %s · Saut : %s · Descendre : %s\nAttaque : %s · Zone : %s · Esquive : %s · Interagir : %s\nSabreur / Mage : %s lourde · %s défense · %s technique rapide · %s ultime\nÉchap : pause (aide, options) · Héros (refuge) : %s · F1 : aide\nManette : %s saut · %s attaque · %s zone · %s esquive · %s interagir · %s pause\nSabreur / Mage : %s lourde · %s défense · %s rapide · %s ultime" % [
		mv, InputRemap.keys_text(&"jump"), InputRemap.keys_text(&"move_down"),
		InputRemap.keys_text(&"attack"), InputRemap.keys_text(&"zone"), InputRemap.keys_text(&"dodge"), InputRemap.keys_text(&"interact"),
		InputRemap.keys_text(&"heavy"), InputRemap.keys_text(&"guard"), InputRemap.keys_text(&"tech"), InputRemap.keys_text(&"ultimate"),
		InputRemap.keys_text(&"swap_hero"),
		InputRemap.pad_text(&"jump"), InputRemap.pad_text(&"attack"), InputRemap.pad_text(&"zone"), InputRemap.pad_text(&"dodge"), InputRemap.pad_text(&"interact"), InputRemap.pad_name(JOY_BUTTON_START),
		InputRemap.pad_text(&"heavy"), InputRemap.pad_text(&"guard"), InputRemap.pad_text(&"tech"), InputRemap.pad_text(&"ultimate")]


func _commands_help_text() -> String:
	if _intro_help:
		return "%s : bouger · %s : sauter\nAide complète : %s → Comment jouer" % [
			InputHints.key(&"move"), InputHints.key(&"jump"), InputHints.key(&"pause")]
	if GameSettings.large_text:
		# La liste complète est déroulante dans « Comment jouer » ; en jeu,
		# l'aide agrandie tient au-dessus du terrain, sans rapetisser les lettres.
		return "%s bouger · %s sauter · %s esquiver\n%s attaque · %s lourde · %s zone\n%s défense · %s interagir · %s aide complète" % [
			InputHints.key(&"move"), InputHints.key(&"jump"), InputHints.key(&"dodge"),
			InputHints.key(&"attack"), InputHints.key(&"heavy"), InputHints.key(&"zone"),
			InputHints.key(&"guard"), InputHints.key(&"interact"), InputHints.key(&"pause")]
	var lines := help_text().split("\n")
	return "\n".join(lines.slice(4) if InputHints.using_pad else lines.slice(0, 4))


func _refresh_help() -> void:
	var controls := _commands_help_text()
	if _help_label.text != controls:
		_help_label.text = controls
	var size := GameSettings.font(HELP_FONT_SIZE)
	if _help_label.get_theme_font_size("font_size") != size:
		_help_label.add_theme_font_size_override("font_size", size)
	_help_panel.size.y = _help_panel.get_combined_minimum_size().y


func show_commands_help() -> void:
	_intro_help = false
	_help_requested = true
	_refresh_help()


func toggle_help() -> void:
	if _help_requested:
		_intro_help = false
		_help_requested = false
		_help_panel.hide()
	else:
		show_commands_help()


func _help_confirm_movement() -> void:
	if _intro_help:
		_intro_help = false
		_help_requested = false
		_help_panel.hide()


func _physics_process(_delta: float) -> void:
	if not _intro_help or not _help_requested or not is_instance_valid(hero):
		return
	if _help_hero != hero or _help_encounter != encounter_name:
		_help_hero = hero
		_help_encounter = encounter_name
		_help_motion_x = hero.global_position.x
		_help_walked = 0.0
		return
	var dx := hero.global_position.x - _help_motion_x
	_help_motion_x = hero.global_position.x
	# Le saut, une touche contre un mur, un recul et un déplacement de secteur ne sont pas une marche.
	if hero.state == Hero.State.NORMAL and hero.is_on_floor() and absf(hero.intent.move) > 0.3 \
			and signf(dx) == signf(hero.intent.move) and absf(dx) <= 16.0:
		_help_walked += absf(dx)
	else:
		_help_walked = 0.0
	if _help_walked >= 8.0:
		_help_confirm_movement()


func _input(event: InputEvent) -> void:
	InputHints.note_event(event)  # invites adaptées au dernier appareil utilisé


func _unhandled_input(event: InputEvent) -> void:
	if (event.is_action_pressed("ui_cancel") and is_instance_valid(_rescue_panel) and _rescue_panel.visible
			and _rescue_confirmation.visible):
		var focus := get_viewport().gui_get_focus_owner()
		if focus != null and _rescue_panel.is_ancestor_of(focus):
			_set_rescue_confirmation(false)
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("toggle_help"):
		toggle_help()
		get_viewport().set_input_as_handled()


func _boss() -> Enemy:
	for node: Node in get_tree().get_nodes_in_group(&"boss"):
		var b := node as Enemy  # boss provisoire (test) ou chef de faction (repaire)
		if b != null and b.is_alive():
			return b
	return null


func _process(delta: float) -> void:
	if _help_requested:
		_refresh_help()
	_encounter.text = encounter_name
	# Le rappel ne prend jamais la place d'une vraie invite d'action.
	var bell_reminder := _coop_bell_objective_alpha > 0.0 and gate_hint.is_empty() \
		and not dialogue_open and not is_instance_valid(report_panel) \
		and (not is_instance_valid(_rescue_panel) or not _rescue_panel.visible)
	_hint.text = "Sonner la cloche" if bell_reminder else gate_hint
	_hint.modulate.a = _coop_bell_objective_alpha if bell_reminder else 1.0
	var parts: Array[String] = []
	if String(run_info.get("route", "")) != "":
		parts.append("Route %s" % run_info["route"])
	if is_instance_valid(hero) and run_info.has("trouvailles"):
		var t: Dictionary = run_info["trouvailles"]
		var mine: int = int(t.get(hero.player_slot, 0))
		if mine > 0:
			parts.append("Trouvailles : %d" % mine)
	if ping_ms >= 0.0:
		parts.append("Ping ~%d ms" % roundi(ping_ms))
	_run.text = "   ".join(parts)
	if not corruption_text.is_empty():
		_run.text += ("\n" if not _run.text.is_empty() else "") + corruption_text
	var notices := PackedStringArray()
	for message: String in [banner, local_notice, profile_notice]:
		if not message.is_empty():
			notices.append(message)
	_banner.text = "\n".join(notices)
	var boss := _boss()
	_boss_bar.visible = boss != null
	_boss_label.visible = boss != null
	if boss != null:
		var title: String = boss.boss_title() if boss.has_method("boss_title") else "Boss provisoire"
		_boss_label.text = boss_label_text(boss, title)
		# Le libellé près de la barre conserve le nom et la phase du boss.
		if p04_readability_trial and title == _encounter.text:
			_encounter.text = ""
		_boss_bar.queue_redraw()
	_encounter.visible = not p04_readability_trial or not _encounter.text.is_empty()
	_set_icon_text(_loadout, _loadout_text() if is_instance_valid(hero) and hero.data != null else "")
	_update_mastery(delta)
	var bottom := _update_team(_layout_right())
	var reward := _reward_text() if _status.visible else ""
	var big: bool = (guide_take_pending and reward.contains(InputHints.hold(&"interact", "prendre"))) \
		or (guide_drink_pending and reward.begins_with("Source"))
	if big and guide_drink_pending and reward.contains("PV sont au maximum"):
		reward += "\n" + GuideTexts.text("guide.invite.vasque.plein")
	var reward_font := GameSettings.font(GUIDE_EMPHASIS_FONT_SIZE if big else HELP_FONT_SIZE)
	if _reward.get_theme_font_size("normal_font_size") != reward_font:
		_reward.add_theme_font_size_override("normal_font_size", reward_font)
	_set_icon_text(_reward, reward)
	_layout_messages(bottom)


func _layout_messages(bottom: float) -> void:
	_reward.visible = not dialogue_open and not _reward.text.is_empty()
	_reward.size.y = _reward.get_content_height()
	if p04_readability_trial and _reward.visible and bottom + 4.0 + _reward.size.y > 350.0:
		var compact := _reward_text(true)
		_set_icon_text(_reward, compact)
		_reward.size.y = _reward.get_content_height()
	_reward.position.y = maxf(bottom + 4.0, minf(180.0, 350.0 - _reward.size.y))
	if _reward.visible and _reward.text.begins_with(REFUGE_IDLE_MARK):
		_reward.position.y = maxf(bottom + 4.0, 350.0 - _reward.size.y)
	var limit := _reward.position.y - 4.0 if _reward.visible else 350.0

	_hint.position.y = maxf(128.0, bottom + 4.0)
	var hint_bottom := _hint.position.y + _hint.get_minimum_size().y
	_hint.visible = not dialogue_open and not _hint.text.is_empty() and hint_bottom <= limit
	if _hint.visible:
		bottom = hint_bottom

	_banner.position.y = maxf(150.0, bottom + 4.0)
	var banner_bottom := _banner.position.y + _banner.get_minimum_size().y
	_banner.visible = (not _banner.text.is_empty() and not is_instance_valid(report_panel) and banner_bottom <= limit
		and (not is_instance_valid(_rescue_panel) or not _rescue_panel.visible))
	if _banner.visible:
		bottom = banner_bottom

	var help_top := 80.0
	if _organica_minimap_open():
		help_top = maxf(help_top, organica_minimap.get_rect().end.y + 4.0)
	_help_panel.position.y = maxf(help_top, bottom + 4.0)
	_help_panel.size.y = _help_panel.get_combined_minimum_size().y
	_help_panel.visible = _help_requested and not dialogue_open \
		and _help_panel.get_rect().end.y <= limit


func _layout_right() -> float:
	if _organica_minimap_open():
		_place_organica_minimap()
	var column_width := _right_column_width()
	for label: Control in [_encounter, _run, _boss_label, _loadout, _mastery_notice]:
		if label.size.x != column_width:
			label.size.x = column_width
	var bottom := _encounter.position.y + _encounter.get_minimum_size().y
	if not _run.text.is_empty():
		_run.position.y = bottom + 2.0
		bottom = _run.position.y + _run.get_minimum_size().y
	if _boss_label.visible:
		var bar_width := minf(BOSS_BAR_WIDTH, column_width)
		_boss_bar.position = Vector2(RIGHT_X + column_width - bar_width, bottom + 4.0)
		_boss_label.position.y = _boss_bar.position.y + 6.0
		bottom = _boss_label.position.y + _boss_label.get_minimum_size().y
	_loadout.visible = not _loadout.text.is_empty()
	if _loadout.visible:
		_loadout.position.y = bottom + 2.0
		_loadout.size.y = _loadout.get_content_height()
		bottom = _loadout.get_rect().end.y
	if _mastery_notice.visible:
		_mastery_notice.position.y = bottom + 4.0
		_mastery_notice.size.y = _mastery_notice.get_minimum_size().y
		bottom = _mastery_notice.get_rect().end.y
	return bottom


func _update_team(right_bottom: float) -> float:
	var local_visible := is_instance_valid(hero) and hero.data != null
	var coop_visible := local_visible and is_instance_valid(partner) and partner.data != null
	_status.visible = local_visible
	_hero_hp.visible = local_visible
	_coop.visible = coop_visible
	_partner_hp.visible = coop_visible
	_revive.hide()
	var bottom := 4.0
	if local_visible:
		var tag := "J%d · " % hero.player_slot if coop_visible else ""
		_status.text = "%s%s · PV %d/%d\n%s" % [
			tag, hero.member_label(), hero.health.hp, hero.health.max_hp, _cooldowns(hero, hero.mastery_active) + _techniques(hero) + " · " + ultimate_short(hero)]
		var souls: SoulGauge = hero.kit.soul_gauge() if hero.kit != null else null
		if souls != null:
			_status.text += "\n" + soul_line(souls)
			if hero.kit is FaucheuseKit:
				var fk := hero.kit as FaucheuseKit
				_status.text += " · Serviteurs %d/%d" % [fk.places_used(hero), fk.capacity(hero)]
		if hero.mastery_active:
			var action := "Tir" if hero.data.kind == HeroData.Kind.MAGE else "Attaque"
			_status.text += "\n%s [%d/3]" % [action, _mastery_tiers[RunMastery.Track.PRIMARY]]
		_status.size.y = _status.get_minimum_size().y
		bottom = _place_health_bar(_hero_hp, hero.health, bottom + _status.size.y)
	if coop_visible:
		var state := "PV %d/%d" % [partner.health.hp, partner.health.max_hp]
		if partner.absent:
			state = "Déconnecté"
		elif partner.is_dead():
			state = "À TERRE"
		_coop.text = "J%d · %s · %s" % [partner.player_slot, partner.member_label(), state]
		if not partner.absent and not partner.is_dead():
			_coop.text += "\n" + _cooldowns(partner)
			# Partenaire : seulement quand son ultime est prêt (une ligne trop longue passerait à la ligne).
			if ultimate_short(partner) == ULTIMATE_READY:
				_coop.text += " · " + ULTIMATE_READY
		_coop.position = Vector2(8, bottom + 3.0)
		_coop.size.y = _coop.get_minimum_size().y
		bottom = _place_health_bar(_partner_hp, partner.health, _coop.position.y + _coop.size.y)
		_revive.text = _revive_text()
		_revive.visible = not _revive.text.is_empty()
		if _revive.visible:
			_revive.size.x = maxf(40.0, organica_minimap.position.x - 14.0) if _organica_minimap_open() else 620.0
			_revive.position = Vector2(8, maxf(bottom, right_bottom) + 2.0)
			bottom = _revive.position.y + _revive.get_minimum_size().y
	return maxf(bottom, right_bottom)


func _place_health_bar(bar: ProgressBar, health: Health, y: float) -> float:
	bar.position = Vector2(8, y)
	bar.max_value = maxi(1, health.max_hp)
	bar.value = health.hp
	return bar.get_rect().end.y


func _cooldowns(h: Hero, show_mastery: bool = false) -> String:
	var zone := _cd_text(h.zone_cd)
	var dodge := _cd_text(h.dodge_cd)
	if show_mastery:
		zone += " [%d/3]" % _mastery_tiers[RunMastery.Track.ZONE]
		dodge += " [%d/3]" % _mastery_tiers[RunMastery.Track.DODGE]
	return "Zone : %s · Esquive : %s" % [zone, dodge]


## Recharges V2 du joueur local.
func _techniques(h: Hero) -> String:
	var line: String = "\nDéfense : %s · Rapide : %s" % [_cd_text(h.guard_cd), _cd_text(h.tech_cd)]
	return line + _voie_text(h)


const ULTIMATE_READY: String = "Ultime\u00a0:\u00a0prête"


static func ultimate_line(h: Hero) -> String:
	var equipped := h.displayed_ultimate()
	var charge: float = equipped.get("charge", 0.0)
	var left: float = equipped.get("remaining", 0.0)
	var label := Hero.ultimate_name(equipped.get("id", &""))
	var status := " · Prêt" if charge >= Hero.ULTIMATE_CHARGE_MAX and left <= 0.0 else ""
	return "✦ %s %d/100 · %.1f s%s" % [label, floori(charge), ceilf(left * 10.0) / 10.0, status]


## Version courte, ajoutée à la ligne des recharges (joueur et partenaire) : le bloc en haut à gauche reste compact.
## Le nom de l'ultime équipé se choisit et se lit au Refuge (menu pause).
static func ultimate_short(h: Hero) -> String:
	var equipped := h.displayed_ultimate()
	var charge: float = equipped.get("charge", 0.0)
	var left: float = equipped.get("remaining", 0.0)
	if charge >= Hero.ULTIMATE_CHARGE_MAX and left <= 0.0:
		return ULTIMATE_READY
	# Pas de « ✦ » ici : ce signe vient d'une police de secours plus haute, qui grandissait le bloc.
	# Espaces insécables : si la ligne est trop longue, « Ultime » et sa valeur passent ensemble à la ligne.
	var text := "Ultime\u00a0:\u00a0%d/100" % floori(charge)
	if left > 0.0:
		text += "\u00a0·\u00a0%.1f\u00a0s" % (ceilf(left * 10.0) / 10.0)
	return text


## V3.4b : compétence du bouton de voie (Faucheuse avec une compétence de rang 8 ou 9) et sa recharge.
func _voie_text(h: Hero) -> String:
	var k := h.kit as FaucheuseKit
	if k == null:
		return ""
	var parts: Array[String] = []
	var seen: Array[StringName] = []
	for high: bool in [false, true]:
		var id := k.voie_skill(h, high)
		if id == &"" or id in seen:
			continue
		seen.append(id)
		var cd: float = k.voie_cooldown(id)
		var label: String = str(ProgressDefs.node(&"faucheuse", id).get("label", id))
		parts.append("%s%s : %s" % ["haut + " if high else "", label, "prête" if cd <= 0.0 else "%.1f s" % cd])
	if parts.is_empty():
		return ""
	return "\nVoie (%s) : %s" % [InputRemap.keys_text(&"voie"), " · ".join(parts)]


func _update_mastery(delta: float) -> void:
	if not is_instance_valid(hero) or hero.data == null or not hero.mastery_active:
		_mastery_hero = null
		_mastery_timer = 0.0
		_mastery_queue.clear()
		_mastery_notice.hide()
		return
	var same_hero: bool = _mastery_hero == hero and _mastery_hero_id == hero.data.hero_id
	if not same_hero:
		_mastery_timer = 0.0
		_mastery_queue.clear()
	_mastery_hero = hero
	_mastery_hero_id = hero.data.hero_id
	for track: int in RunMastery.TRACKS:
		var tier: int = hero.mastery_tier(track)
		if same_hero and tier > _mastery_tiers[track]:
			var primary: String = "Tir maîtrisé" if hero.data.kind == HeroData.Kind.MAGE else "Attaque maîtrisée"
			var names: Array[String] = [primary, "Zone maîtrisée", "Esquive maîtrisée"]
			_mastery_queue.append("%s · palier %d" % [names[track], tier])
		_mastery_tiers[track] = tier
	_mastery_timer = maxf(_mastery_timer - delta, 0.0)
	if _mastery_timer <= 0.0 and not _mastery_queue.is_empty():
		_mastery_notice.text = _mastery_queue.pop_front()
		_mastery_timer = MASTERY_NOTICE_TIME
	_mastery_notice.visible = _mastery_timer > 0.0 and not dialogue_open and not is_instance_valid(report_panel)


func _revive_text() -> String:
	if hero.is_dead():
		var line := "Vous êtes à terre — votre partenaire peut vous relever"
		if hero.revive_progress > 0.0:
			line += " (relève : %d %%)" % int(100.0 * hero.revive_progress / Hero.REVIVE_TIME)
		return line
	if hero.is_reviving():
		return "Relève de J%d : %d %% — ne bougez pas" % [partner.player_slot, int(100.0 * partner.revive_progress / Hero.REVIVE_TIME)]
	if partner.is_dead() and not partner.absent:
		return "Maintenez %s près de J%d pour le relever — vous serez sans défense" % [InputHints.key(&"interact"), partner.player_slot]
	return ""


## Nom du boss et sa phase. Un boss peut donner son propre texte avec phase_label().
static func boss_label_text(boss: Enemy, title: String) -> String:
	if boss.has_method("phase_label"):
		var own: String = boss.phase_label()
		return title if own.is_empty() else "%s  —  %s" % [title, own]
	return "%s%s" % [title, "  —  phase 2" if int(boss.get("boss_phase")) == 2 else ""]


## Traits sur la barre de vie aux seuils de phase (mi-vie par défaut).
static func boss_bar_marks(boss: Enemy) -> Array[float]:
	var marks: Array[float] = [0.5]
	if boss.has_method("phase_marks"):
		marks.assign(boss.phase_marks())
	return marks


func _draw_boss_bar() -> void:
	var bar_width := minf(BOSS_BAR_WIDTH, _right_column_width())
	var boss := _boss()
	if boss == null:
		return
	var ratio: float = float(boss.health.hp) / float(boss.health.max_hp)
	_boss_bar.draw_rect(Rect2(0, 0, bar_width, 6), Color(0, 0, 0, 0.75))
	_boss_bar.draw_rect(Rect2(1, 1, (bar_width - 2.0) * ratio, 4), Color(0.75, 0.3, 0.8))
	for mark: float in boss_bar_marks(boss):
		_boss_bar.draw_rect(Rect2(bar_width * mark, 0, 1, 6), Color(1, 1, 1, 0.6))


func _cd_text(cd: Cooldown) -> String:
	return "prête" if cd.is_ready() else "%.1f s" % cd.remaining


## Reliques portées (5 emplacements [T]) et technique équipée pour l'expédition.
func _loadout_text() -> String:
	var lo: Loadout = hero.loadout
	var lines: Array[String] = []
	if not hero.stat_relics.is_empty():
		var simple: Array[String] = []
		for id: StringName in hero.stat_relics:
			simple.append(String(RelicStats.definition(id).get("name", id)))
		lines.append("Reliques %d/%d : %s" % [simple.size(), RelicDefs.SLOTS, " · ".join(simple)])
	elif not lo.relics.is_empty() or (lo.technique != &"" and lo.weapon_upgrades.is_empty()):
		var names: Array[String] = []
		for id: StringName in lo.relics:
			names.append(LoadoutIcons.badge(id) + RelicDefs.short_name(id))
		lines.append("Reliques %d/%d : %s" % [lo.relics.size(), RelicDefs.SLOTS, " · ".join(names) if not names.is_empty() else "—"])
	if lo.technique != &"":
		lines.append("Technique : %s%s" % [LoadoutIcons.badge(lo.technique), TechniqueDefs.display_name(lo.technique)])
	for id: StringName in lo.weapon_upgrades:
		var upgrade: Dictionary = WeaponUpgrades.ALL[id]
		lines.append("%s — %s" % [upgrade["name"], upgrade["desc"]])
	return "\n".join(lines)


## Debout sur SON piédestal : offre, puis (emplacements pleins) choix explicite de la relique à
## détruire et confirmation. Rien n'est jamais remplacé sans ce choix.
## Marque (invisible) du simple rappel du Refuge : il se pose en bas de l'écran pour ne pas couper la zone de jeu (18/12).
const REFUGE_IDLE_MARK := "\u200b"


func _reward_text(compact: bool = false) -> String:
	for node: Node in get_tree().get_nodes_in_group(&"pedestals"):
		var p := node as RewardPedestal
		if p == null or (p.owner_slot != hero.player_slot and p.owner_slot != RewardPedestal.FREE_SLOT) or not p.is_on_it(hero):
			continue
		if p.offer_kind == &"coffre":
			return "%s\n%s" % [p.offer_name(), InputHints.hold(&"interact", "ouvrir")]
		var kind: String = "Technique" if p.offer_kind == &"technique" else "Relique"
		if p.offer_kind == &"arme":
			kind = "Amélioration d'arme"
		var text := "%s%s : %s\n%s" % [LoadoutIcons.badge(p.offer_id), kind, p.offer_name(), p.offer_desc()]
		if p.refused:
			return text + "\nCette récompense était destinée à un autre héros : elle ne peut pas être prise"
		if p.offer_kind == &"technique" and hero.loadout.technique != &"" and hero.loadout.technique != p.offer_id:
			text += "\n%s(remplace la technique « %s », qui reste au catalogue)" % [
				LoadoutIcons.badge(hero.loadout.technique), TechniqueDefs.display_name(hero.loadout.technique)]
		if not p.selecting:
			return text + "\n" + InputHints.hold(&"interact", "prendre")
		if compact and p.selection >= 0 and p.selection < hero.loadout.relics.size():
			var selected: StringName = hero.loadout.relics[p.selection]
			return "Relique proposée : %s\n%s : choisir · Détruire : %s\n%s (définitif)" % [
				p.offer_name(), InputHints.key(&"up_down"), RelicDefs.display_name(selected),
				InputHints.hold(&"interact", "confirmer")]
		text += "\nEmplacements pleins — %s : choisir la relique à DÉTRUIRE" % InputHints.key(&"up_down")
		if p.selection >= 0 and p.selection < hero.loadout.relics.size():
			var id: StringName = hero.loadout.relics[p.selection]
			text += "\n%sRelique à détruire : %s\n%s\n%s (définitif)" % [
				LoadoutIcons.badge(id), RelicDefs.display_name(id), RelicDefs.description(id), InputHints.hold(&"interact", "confirmer")]
		return text
	# J7 : source de soin rare.
	for node: Node in get_tree().get_nodes_in_group(&"heal_sources"):
		var s := node as HealSource
		if s == null or not s.is_on_it(hero):
			continue
		if s.used_by.has(hero.player_slot):
			return "Source : déjà utilisée par ce héros (une seule fois par expédition)"
		if hero.health.hp >= hero.health.max_hp or s.full_hp_notice.has(hero.player_slot):
			return "Source : soin de %d %% des PV — vos PV sont au maximum (rien n'est consommé)" % int(HealSource.HEAL_RATIO * 100.0)
		return "Source : soin de %d %% des PV, une seule fois\n%s" % [int(HealSource.HEAL_RATIO * 100.0), InputHints.hold(&"interact", "boire")]
	# J7 : au refuge, rappeler le choix du héros et les deux départs (sans guider vers les secrets).
	if encounter_name == "Refuge" and gate_hint == "" and not guide_active:  # le début guidé a ses propres invites
		var depart: String = "Le départ : saute dans le puits" if TestArena.refuge_bourg_active else "Deux départs : en hauteur à gauche, ou au sol à droite"
		return REFUGE_IDLE_MARK + "%s : changer de héros (ici seulement) · %s : choisir l’ultime\n%s" % [InputHints.key(&"swap_hero"), InputHints.key(&"pause"), depart]
	return ""


## V3.2 — ligne de la jauge d'âmes (provisoire ; la jauge dessinée arrive en V3.8).
## Le repère 75 est écrit, et l'état est en toutes lettres (pas seulement une couleur).
static func soul_line(g: SoulGauge) -> String:
	var line := "Âmes %d/100 · %s" % [floori(g.value), SoulGauge.stage_label(g.stage())]
	if g.awakened:
		line += " (reste éveillée au-dessus de 75)"
	return line
