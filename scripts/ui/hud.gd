class_name Hud
extends CanvasLayer
## HUD de prototype. Polices internes >= 12 px (= 36 px à l'écran en plein écran 1080p, x3).
## Le bas de l'écran reste libre (sol et pieds des personnages toujours visibles) :
## l'aide est un panneau en haut, masquable (F1) et qui se replie seul.

const STATUS_FONT_SIZE: int = 14
const HELP_FONT_SIZE: int = 12
const HELP_AUTO_HIDE: float = 12.0
## Début guidé, E8 : taille de l'invite « prendre » / « boire » renforcée (au lieu de HELP_FONT_SIZE).
const GUIDE_EMPHASIS_FONT_SIZE: int = 14
const HELP_TEXT := "Flèches/ZQSD : bouger · Espace : saut · Bas + Espace : descendre\nJ ou X : attaque · K ou C : zone · L, V ou Maj : esquive · E : prendre / relever\nÉchap : pause (aide, options) · Tab : héros (refuge) · F1 : aide\nManette : A saut · X attaque · Y zone · B esquive · LB interagir · Start pause"
const BOSS_BAR_WIDTH: float = 190.0
const BOSS_BAR_X: float = 236.0

@export var hero: Hero
## Partenaire en coop (null en solo).
var partner: Hero
## Consigne de passage (sorties), état d'expédition et aller-retour réseau (invité).
var gate_hint: String = ""
var run_info: Dictionary = {}
var ping_ms: float = -1.0

var encounter_name: String = ""
var banner: String = ""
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
var _hint: Label
var _run: Label
var _encounter: Label
var _help_panel: PanelContainer
var _help_timer: float = HELP_AUTO_HIDE
var _boss_bar: Control
var _boss_label: Label
var _banner: Label
## J5-b : équipement de l'expédition et panneau de récompense.
var _loadout: Label
var _reward: Label
## Bilan d'expédition (panneau modal au refuge), null si fermé.
var report_panel: ExpeditionReport


func _ready() -> void:
	# Blocs à position fixe (statut, coop, secteur) : taille de base, pour ne jamais se chevaucher
	# en « texte agrandi » ; les textes centraux (consignes, bandeau, récompenses) suivent le réglage.
	_status = _make_label(STATUS_FONT_SIZE, false)
	_status.position = Vector2(8, 4)
	_encounter = _make_label(STATUS_FONT_SIZE, false)
	_encounter.add_theme_font_override("font", GameSettings.TITLE_FONT)
	_encounter.position = Vector2(440, 4)
	_encounter.size = Vector2(192, 20)
	_encounter.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_coop = _make_label(HELP_FONT_SIZE, false)
	_coop.position = Vector2(8, 42)
	_hint = _make_label(HELP_FONT_SIZE)
	_hint.position = Vector2(0, 128)
	_hint.position = Vector2(20, 128)
	_hint.size = Vector2(600, 18)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.add_theme_color_override("font_color", Color(0.6, 1.0, 0.8))
	_run = _make_label(HELP_FONT_SIZE, false)
	_run.position = Vector2(440, 24)
	_run.size = Vector2(192, 18)
	_run.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_build_help()
	_build_boss_bar()
	_banner = _make_label(STATUS_FONT_SIZE)
	_banner.add_theme_font_override("font", GameSettings.TITLE_FONT)
	_banner.position = Vector2(0, 150)
	_banner.position = Vector2(20, 150)
	_banner.size = Vector2(600, 20)
	_banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loadout = _make_label(HELP_FONT_SIZE, false)
	_loadout.position = Vector2(232, 42)  # en haut à droite : jamais sur la bande du sol
	_loadout.size = Vector2(400, 34)
	_loadout.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_reward = _make_label(HELP_FONT_SIZE)
	_reward.position = Vector2(60, 180)
	_reward.size = Vector2(520, 90)
	_reward.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reward.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_reward.add_theme_color_override("font_color", Color(1.0, 0.92, 0.7))


func _make_label(font_size: int, scalable: bool = true) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", GameSettings.font(font_size, scalable))
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 3)
	add_child(label)
	return label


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
	label.text = help_text()
	_help_label = label
	label.add_theme_font_size_override("font_size", GameSettings.font(HELP_FONT_SIZE))
	_help_panel.add_child(label)
	add_child(_help_panel)


func _build_boss_bar() -> void:
	_boss_bar = Control.new()
	_boss_bar.position = Vector2(BOSS_BAR_X, 8)
	_boss_bar.draw.connect(_draw_boss_bar)
	add_child(_boss_bar)
	_boss_label = _make_label(HELP_FONT_SIZE)
	_boss_label.position = Vector2(BOSS_BAR_X, 14)


## Affiche le bilan d'expédition (remplace la bannière tant qu'il est ouvert).
func show_report(report: Dictionary) -> void:
	if report_panel != null and is_instance_valid(report_panel):
		report_panel.queue_free()
	_help_panel.visible = false
	report_panel = ExpeditionReport.new()
	report_panel.setup(report)
	add_child(report_panel)


func is_help_visible() -> bool:
	return _help_panel.visible


## Aide des commandes : texte d'origine tant que rien n'est remappé, sinon les commandes réelles.
static func help_text() -> String:
	if not InputRemap.is_custom():
		if not InputHints.playstation():
			return HELP_TEXT
		return HELP_TEXT.get_slice("\nManette", 0) + "\nManette PS : Croix saut · Carré attaque · Triangle zone · Rond/R1 esquive · L1 interagir · Options pause"
	var mv: String = "/".join([InputRemap.keys_text(&"move_left"), InputRemap.keys_text(&"move_right")])
	return "Bouger : %s · Saut : %s · Descendre : %s\nAttaque : %s · Zone : %s · Esquive : %s · Interagir : %s\nÉchap : pause (aide, options) · Héros (refuge) : %s · F1 : aide\nManette : %s saut · %s attaque · %s zone · %s esquive · %s interagir · %s pause" % [
		mv, InputRemap.keys_text(&"jump"), InputRemap.keys_text(&"move_down"),
		InputRemap.keys_text(&"attack"), InputRemap.keys_text(&"zone"), InputRemap.keys_text(&"dodge"), InputRemap.keys_text(&"interact"),
		InputRemap.keys_text(&"swap_hero"),
		InputRemap.pad_text(&"jump"), InputRemap.pad_text(&"attack"), InputRemap.pad_text(&"zone"), InputRemap.pad_text(&"dodge"), InputRemap.pad_text(&"interact"), InputRemap.pad_name(JOY_BUTTON_START)]


func toggle_help() -> void:
	if _help_label != null:
		_help_label.text = help_text()
	_help_panel.visible = not _help_panel.visible
	_help_timer = INF


func _input(event: InputEvent) -> void:
	InputHints.note_event(event)  # invites adaptées au dernier appareil utilisé


func _unhandled_input(event: InputEvent) -> void:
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
	_help_timer -= delta
	if _help_timer <= 0.0 and _help_panel.visible:
		_help_panel.visible = false
	_encounter.text = encounter_name
	_hint.text = gate_hint
	var parts: Array[String] = []
	if String(run_info.get("route", "")) != "":
		parts.append("Route %s" % run_info["route"])
	if hero != null and run_info.has("trouvailles"):
		var t: Dictionary = run_info["trouvailles"]
		var mine: int = int(t.get(hero.player_slot, 0))
		if mine > 0:
			parts.append("Trouvailles : %d" % mine)
	if ping_ms >= 0.0:
		parts.append("Ping ~%d ms" % roundi(ping_ms))
	_run.text = "   ".join(parts)
	_banner.text = banner
	_banner.visible = report_panel == null or not is_instance_valid(report_panel)
	var boss := _boss()
	_boss_bar.visible = boss != null
	_boss_label.visible = boss != null
	if boss != null:
		var title: String = boss.boss_title() if boss.has_method("boss_title") else "Boss provisoire"
		_boss_label.text = "%s%s" % [title, "  —  phase 2" if int(boss.get("boss_phase")) == 2 else ""]
		_boss_bar.queue_redraw()
	if hero == null or hero.data == null:
		_status.text = ""
		_coop.text = ""
		return
	var tag: String = ("J%d · " % hero.player_slot) if partner != null and is_instance_valid(partner) else ""
	_status.text = "%s%s   PV %d/%d\nZone : %s     Esquive : %s" % [
		tag, hero.data.display_name, hero.health.hp, hero.health.max_hp,
		_cd_text(hero.zone_cd), _cd_text(hero.dodge_cd)]
	_coop.text = _coop_text()
	_loadout.text = _loadout_text()
	var reward: String = _reward_text()
	var big: bool = (guide_take_pending and reward.contains(InputHints.hold(&"interact", "prendre"))) \
		or (guide_drink_pending and reward.begins_with("Source"))
	if big and guide_drink_pending and reward.contains("PV sont au maximum"):
		reward += "\n" + GuideTexts.text("guide.invite.vasque.plein")
	_reward.text = reward
	_reward.add_theme_font_size_override("font_size", GameSettings.font(GUIDE_EMPHASIS_FONT_SIZE if big else HELP_FONT_SIZE))
	_reward.visible = not dialogue_open


## Ligne coop : état du partenaire et consigne de réanimation (vide en solo).
func _coop_text() -> String:
	if partner == null or not is_instance_valid(partner) or partner.data == null:
		return ""
	var line: String
	if partner.absent:
		line = "J%d (%s) : déconnecté" % [partner.player_slot, partner.data.display_name]
	elif partner.is_dead():
		line = "J%d (%s) : À TERRE" % [partner.player_slot, partner.data.display_name]
	else:
		line = "J%d (%s) : PV %d/%d" % [partner.player_slot, partner.data.display_name, partner.health.hp, partner.health.max_hp]
	if hero.is_dead():
		line += "\nVous êtes à terre — votre partenaire peut vous relever"
		if hero.revive_progress > 0.0:
			line += " (relève : %d %%)" % int(100.0 * hero.revive_progress / Hero.REVIVE_TIME)
	elif hero.is_reviving():
		line += "\nRelève de J%d : %d %% — ne bougez pas" % [partner.player_slot, int(100.0 * partner.revive_progress / Hero.REVIVE_TIME)]
	elif partner.is_dead() and not partner.absent:
		line += "\nMaintenez %s près de J%d pour le relever — vous serez sans défense" % [InputHints.key(&"interact"), partner.player_slot]
	return line


func _draw_boss_bar() -> void:
	var boss := _boss()
	if boss == null:
		return
	var ratio: float = float(boss.health.hp) / float(boss.health.max_hp)
	_boss_bar.draw_rect(Rect2(0, 0, BOSS_BAR_WIDTH, 6), Color(0, 0, 0, 0.75))
	_boss_bar.draw_rect(Rect2(1, 1, (BOSS_BAR_WIDTH - 2.0) * ratio, 4), Color(0.75, 0.3, 0.8))
	_boss_bar.draw_rect(Rect2(BOSS_BAR_WIDTH / 2.0, 0, 1, 6), Color(1, 1, 1, 0.6))


func _cd_text(cd: Cooldown) -> String:
	return "prête" if cd.is_ready() else "%.1f s" % cd.remaining


## Reliques portées (5 emplacements [T]) et technique équipée pour l'expédition.
func _loadout_text() -> String:
	var lo: Loadout = hero.loadout
	if lo.relics.is_empty() and lo.technique == &"":
		return ""
	var names: Array[String] = []
	for id: StringName in lo.relics:
		names.append(RelicDefs.short_name(id))
	var line := "Reliques %d/%d : %s" % [lo.relics.size(), RelicDefs.SLOTS, " · ".join(names) if not names.is_empty() else "—"]
	if lo.technique != &"":
		line += "
Technique : %s" % TechniqueDefs.display_name(lo.technique)
	return line


## Debout sur SON piédestal : offre, puis (emplacements pleins) choix explicite de la relique à
## détruire et confirmation. Rien n'est jamais remplacé sans ce choix.
func _reward_text() -> String:
	for node: Node in get_tree().get_nodes_in_group(&"pedestals"):
		var p := node as RewardPedestal
		if p == null or p.owner_slot != hero.player_slot or not p.is_on_it(hero):
			continue
		var kind: String = "Technique" if p.offer_kind == &"technique" else "Relique"
		var text := "%s : %s\n%s" % [kind, p.offer_name(), p.offer_desc()]
		if p.refused:
			return text + "\nCette récompense était destinée à un autre héros : elle ne peut pas être prise"
		if p.offer_kind == &"technique" and hero.loadout.technique != &"" and hero.loadout.technique != p.offer_id:
			text += "\n(remplace la technique « %s », qui reste au catalogue)" % TechniqueDefs.display_name(hero.loadout.technique)
		if not p.selecting:
			return text + "\n" + InputHints.hold(&"interact", "prendre")
		text += "\nEmplacements pleins — %s : choisir la relique à DÉTRUIRE" % InputHints.key(&"up_down")
		if p.selection >= 0 and p.selection < hero.loadout.relics.size():
			text += "\nDétruire « %s » ? %s (définitif)" % [RelicDefs.display_name(hero.loadout.relics[p.selection]), InputHints.hold(&"interact", "confirmer")]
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
		return "%s : changer de héros (ici seulement)\nDeux départs : en hauteur à gauche, ou au sol à droite" % InputHints.key(&"swap_hero")
	return ""
