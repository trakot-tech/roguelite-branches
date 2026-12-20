class_name MainMenu
extends Control

const P04_PREVIEW := preload("res://scripts/core/production04_preview.gd")
const G09 = preload("res://scripts/progression/p04_g09_profile_migration.gd")
## Menu principal (J7) : entièrement utilisable au clavier, à la manette ou à la souris.
## Écrans : présentation de la démo (au premier lancement, puis sur demande), menu, rejoindre,
## options, nouveau monde (avec confirmation ; l'ancien monde est ARCHIVÉ, jamais effacé).
## Pilotable en ligne de commande (après « -- ») pour les tests à deux instances :
##   --solo | --host | --join=ADRESSE   --port=N  --hero=sabreur|mage  --token=XYZ
##   --bind=IP  --encounter=refuge|training|grunts|boss  --net-test=SCENARIO  --stay
##   --lag=MS  --loss=0.05   (conditions réseau SIMULÉES, tests uniquement)
##   --save-dir=DOSSIER  --resume | --abandon   --dev (arènes de test)  --no-journal
##   --fumee (CI : quitte avec 0 une fois au refuge, voir FumeeExport)
##   --no-guide (sans début guidé ; il est aussi absent des scénarios --net-test)
##   --legacy-flow (communautés en solo) | --biome-rooms (salles expérimentales, sauvegarde séparée)
##   --generated / --legacy-routes (J8 : routes A et B générées ; J7 par défaut tant que J8-b n est pas validé)

signal launch_requested(cfg: Dictionary)

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const TOKEN_PATH: String = "user://net_token.txt"
const TOKEN_WRITE_REFUSAL := "Connexion annulée : le jeton de reconnexion ne peut pas être enregistré. Vérifiez que le dossier du jeu est accessible en écriture, puis réessayez."
const NET_TEST_DRIVER: String = "res://tests/net_test_driver.gd"
const SAVE_DIR: String = "user://save"
const ABOUT_TEXT: String = """Cette démo ne contient pas le jeu complet. Les graphismes et les sons sont provisoires.

%s

%s

%s"""

## Message laissé par l'arène lors d'un retour au menu (déconnexion, refus…).
static var last_message: String = ""

## Tests : n'ouvre pas réellement la partie, émet launch_requested.
var dry_run: bool = false
var save_dir: String = SAVE_DIR
var experimental_rooms: bool = _experimental_rooms()
var hero_id: StringName = &"sabreur"
## J8-b u12 : essai du terrain creusé depuis le menu (désactivé par défaut tant que la recette humaine n'est pas faite).
## Terrain creusé (sans plateformes flottantes) par défaut : décision [V] du joueur du 30/11. Le terrain classique à
## plateformes n'est plus proposé au joueur ; il reste accessible aux tests par --legacy-routes.
var terrain_dug: bool = true

var _screens: Dictionary = {}
var _hero_button: Button
var _solo_button: Button
var _terrain_button: Button
var _address: LineEdit
var _port: LineEdit
## Pavé de chiffres (manette) : champ en cours de saisie et boutons.
var _pad_target: LineEdit
var _pad_keys: Dictionary = {}
var _status: Label
var _first_focus: Dictionary = {}
var _howto_text: Label
var _howto_scroll: ScrollContainer
var _join_error: Label
var _silent_focus: bool = false
var _veil: ColorRect
var _pending_room_switch: Dictionary = {}
var _puits_smoke: Dictionary = {}
var _pending_session_lease: SaveSessionLease
const LAST_ADDRESS_PATH: String = "user://derniere_adresse.txt"


# Une sortie protégée doit vraiment afficher le menu, même depuis un
# lancement direct en ligne de commande. L’option n’est consommée qu’une fois.
static var suppress_direct_launch_once: bool = false


const Backdrop := preload("res://scripts/visual/refuge_backdrop.gd")
const WORDMARK := preload("res://art/refuge/branches_wordmark_epique.png")
const ZOOM_SECONDS := 1.6
enum Phase { MENU, APPEARING, TITLE, ZOOM, TRANSFER }
var _phase := Phase.MENU
var _refuge: Backdrop
var _logo: TextureRect
var _title_menu_button: Button
var _transition_time := 0.0
var _departure: Dictionary


func _ready() -> void:
	if OS.get_cmdline_user_args().has("--bench-organica-bloc") or ParcoursWeb.url_param("bench-organica-bloc") == "1":
		var script := load("res://scripts/bench/organica_block_bench.gd") as GDScript
		var bench: Node = script.new()
		add_child(bench)
		bench.call_deferred("launch")
		return
	get_tree().auto_accept_quit = true
	var suppress_launch := suppress_direct_launch_once
	suppress_direct_launch_once = false
	GameSettings.ensure_loaded()
	CombatPreview.apply()
	var cfg := _parse_args()
	if not OS.has_feature("web") and (OS.get_cmdline_user_args().has("--organica-bloc") or cfg.get(ORGANICA_SPRITE_KEY, false)) \
			and cfg.get("mode", "solo") == "solo" and not suppress_launch:
		var block := _organica_block_config()
		if cfg.has("hero"):
			block["hero"] = cfg["hero"]
		if cfg.get(ORGANICA_SPRITE_KEY, false):
			block[ORGANICA_SPRITE_KEY] = true
			block["save_dir"] = ORGANICA_SPRITE_SAVE_DIR
		cfg = block
	if not OS.has_feature("web") and not String(cfg.get("save_dir", "")).is_empty():
		save_dir = cfg["save_dir"]  # garde le même profil après un retour au menu
	var trial_return: bool = cfg.get("coop_biomes_trial", false) and cfg.get("mode", "") == "client" and last_message != ""
	if not suppress_launch and cfg.has("mode") and not trial_return and not (cfg.get("coop_biomes_trial", false) and cfg["mode"] == "host"
			and not cfg.has("recovery") and not cfg.has("net_test")
			and SaveStore.recovery_exists(_coop_host_recovery_dir(cfg))):
		GameSettings.apply()  # lancement direct (raccourcis .bat) : volume et plein écran respectés
		_launch.call_deferred(cfg)
		return
	GameSettings.apply()
	_puits_smoke = _puits_smoke_options()
	if not _puits_smoke.is_empty() and not _prepare_puits_smoke():
		return
	add_child(Sfx.new())
	var show_version_refusal := _has_version_refusal() or last_message == TOKEN_WRITE_REFUSAL or _has_block_recovery_refusal()
	_build_ui()
	var first := &"main" if show_version_refusal or GameSettings.intro_seen or suppress_launch \
			or not _puits_smoke.is_empty() else &"about"
	# Une première connexion incompatible doit afficher le correctif avant l'écran « À propos » : pas de titre animé.
	if dry_run or dry_run_after_cards or DisplayServer.get_name() == "headless" or suppress_launch \
			or trial_return or not _puits_smoke.is_empty() or cfg.get("dev", false) or cfg.has("net_test") \
			or not ParcoursWeb.requested_mode().is_empty() or not _status.text.is_empty() or show_version_refusal:
		show_screen(first)
	else:
		_begin_title()
	if not _puits_smoke.is_empty():
		_start_puits_smoke.call_deferred()


func _puits_smoke_options() -> Dictionary:
	var args := OS.get_cmdline_user_args()
	var web := ParcoursWeb.url_param("fumee_puits") == "1"
	if not web and not args.has("--fumee-puits"):
		return {}
	var seed_value := 51803
	var smoke_hero: StringName = &"sabreur"
	var detour := false
	var phase := ""
	if web:
		seed_value = int(ParcoursWeb.url_param("graine"))
		smoke_hero = &"mage" if ParcoursWeb.url_param("heros") == "mage" else &"sabreur"
		detour = ParcoursWeb.url_param("detour") == "1"
		phase = ParcoursWeb.url_param("phase")
	else:
		smoke_hero = &"mage" if _parse_args().get("hero", &"") == &"mage" else &"sabreur"
		detour = args.has("--fumee-detour")
		for arg: String in args:
			if arg.begins_with("--fumee-graine="):
				seed_value = int(arg.get_slice("=", 1))
	return {"seed": seed_value, "hero": smoke_hero, "detour": detour, "phase": phase,
		"cretes": ParcoursWeb.url_param("biome") == "cretes" if web else args.has("--fumee-cretes"),
		"foret": ParcoursWeb.url_param("biome") == "foret" if web else args.has("--fumee-foret"),
		"final": ParcoursWeb.url_param("biome") == "final" if web else args.has("--fumee-final"),
		"release": not web and args.size() == 1}


func _prepare_puits_smoke() -> bool:
	var phase: String = _puits_smoke.get("phase", "")
	var seed_value: int = _puits_smoke.get("seed", 51803)
	var smoke_hero: StringName = _puits_smoke.get("hero", &"sabreur")
	if phase in ["checkpoint", "resume"]:
		save_dir = "user://fumee_puits_reprise_%d_%s" % [seed_value, smoke_hero]
	else:
		save_dir = "user://fumee_puits_%d" % Time.get_ticks_usec()
	if not OS.has_feature("web") and phase != "resume":
		_pending_session_lease = SaveSessionLease.new()
		if not _pending_session_lease.acquire([save_dir]):
			_refuse_save_session()
			return false
	if phase == "resume":
		if SaveStore.read(SaveStore.recovery_path(save_dir), "reprise").has("biome_layout"):
			return true
	elif SaveStore.write(SaveStore.world_path(save_dir), "monde", {"world": {"world_seed": seed_value}}):
		return true
	var issue := "impossible de préparer le monde ou de lire le seuil sauvegardé"
	print("FUMEE PUITS ECHEC : " + issue)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__fumee_puits = " + JSON.stringify({"ok": false, "issue": issue}), true)
	else:
		get_tree().quit(1)
	return false


func _start_puits_smoke() -> void:
	if _puits_smoke.get("hero", &"sabreur") == &"mage":
		_hero_button.pressed.emit()
	if _puits_smoke.get("phase", "") == "resume":
		(_first_focus[&"main"] as Button).pressed.emit()
	elif P04_PREVIEW.available() and not _puits_smoke.get("final", false):
		_launch_production04_web()
	else:
		_solo_button.pressed.emit()


# --- Construction -------------------------------------------------------------

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.08, 0.11)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var title_tex: Texture2D = load("res://art/environment/title.png") if ResourceLoader.exists("res://art/environment/title.png") else null
	if title_tex != null:
		var art := TextureRect.new()
		art.texture = title_tex
		art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_SCALE
		art.set_anchors_preset(Control.PRESET_FULL_RECT)
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(art)
	# Voile sous les boutons : lisibilité du texte sur l'illustration.
	_veil = ColorRect.new()
	_veil.color = Color(0.05, 0.04, 0.07, 0.62)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_veil)
	_build_main()
	_build_join()
	_build_options()
	_build_new_world()
	_build_room_switch()
	_build_about()


## Chaque écran défile si son contenu dépasse (texte agrandi) ; le défilement suit le focus.
func _screen(id: StringName) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	var width: float = 560.0 if GameSettings.large_text else (500.0 if id == &"options" else 380.0)
	scroll.position = Vector2((640.0 - width) * 0.5, 11)
	scroll.size = Vector2(width, 344)
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.visible = false
	add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 4)
	scroll.add_child(box)
	_screens[id] = scroll
	return box


func _build_main() -> void:
	var box := _screen(&"main")
	box.add_child(_title("Branches"))  # même nom que le logo de l'écran titre
	box.add_child(_label("Démo jouable", 12))
	_hero_button = _button("Héros : Sabreur   (changer)", _toggle_hero)
	box.add_child(_hero_button)
	_first_focus[&"main"] = _hero_button
	var args := _parse_args()
	var trial: bool = args.get("coop_biomes_trial", false) and coop_available()
	var recovery_dir := _coop_host_recovery_dir(args) if trial else _menu_save_dir()
	var snap := SaveStore.read(SaveStore.recovery_path(recovery_dir), "reprise")
	if trial and snap.is_empty() and SaveStore.recovery_exists(recovery_dir):
		box.add_child(_label("Point de reprise de l’essai illisible : " + SaveStore.last_error, 11))
	if not snap.is_empty():
		var sector := StringName(String(snap.get("sector", "")))
		var title: String = SectorDefs.SECTORS[sector]["title"] if SectorDefs.SECTORS.has(sector) else "?"
		var threshold: String = "entrée de la dernière salle" if snap.has("biome_layout") \
			else "début du secteur « %s »" % title
		var was_host: bool = String(snap.get("mode", "solo")) == "host" and coop_available()
		box.add_child(_label("Expédition interrompue par une panne — " + threshold, 11))
		var resume := _button("Reprendre l'expédition", func() -> void:
			var cfg: Dictionary = args.duplicate() if trial else {}
			cfg.merge({"mode": "host" if trial or was_host else "solo", "recovery": "resume",
				"resume_menu_rooms": snap.has("biome_layout") and not trial}, true)
			_launch(cfg))
		resume.name = &"ResumeExpedition"
		box.add_child(resume)
		_first_focus[&"main"] = resume
		box.add_child(_label("(Commencer sans reprendre compte comme un abandon)", 11))
	_solo_button = _button("Jouer en solo", func() -> void:
		_launch({"mode": "solo"}))
	box.add_child(_solo_button)
	if coop_available():
		box.add_child(_button("Héberger une partie (coop)", func() -> void: _launch({"mode": "host"})))
		box.add_child(_button("Rejoindre une partie (coop)…", func() -> void: show_screen(&"join")))
	elif OS.has_feature("web"):
		box.add_child(_label("Navigateur : jeu en solo uniquement. La coop à deux se joue sur PC.", 11))
	# Placé après la coop pour ne pas décaler la navigation au clavier des boutons existants.
	box.add_child(_button("Essayer la Faucheuse (entraînement)", func() -> void: _launch(TRIAL_CONFIG.duplicate())))
	# Refonte V4 (essai, solo) : Refuge → les Puits → boss du biome, sans communautés. Sauvegarde À PART : la partie
	# normale n'est jamais touchée. Placé en dernier des modes de jeu pour ne pas décaler la navigation existante.
	var try_puits := _button("Essayer les Puits (solo)", func() -> void: _launch(refonte_config()))
	try_puits.name = &"TryPuits"
	box.add_child(try_puits)
	if organica_web_available():
		var try_organica := _button("Essayer Organica (solo, essai)", _launch_organica_web)
		try_organica.name = &"TryOrganicaWeb"
		box.add_child(try_organica)
	if P04_PREVIEW.available():
		var try_p04 := _button("Essayer les nouveautés (solo)", _launch_production04_web)
		try_p04.name = &"TryProduction04Web"
		box.add_child(try_p04)
	if not storage_persistent():
		var warn := _label(STORAGE_WARNING, 11)
		warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		warn.custom_minimum_size = Vector2(340, 0)
		warn.add_theme_color_override("font_color", Color(1.0, 0.75, 0.45))
		box.add_child(warn)
	box.add_child(_button("Comment jouer", func() -> void: show_screen(&"howto")))
	box.add_child(_button("Options…", func() -> void: show_screen(&"options")))
	box.add_child(_button("Nouveau monde…", func() -> void: show_screen(&"new_world")))
	box.add_child(_button("À propos de cette démo", func() -> void: show_screen(&"about")))
	if not OS.has_feature("web"):
		box.add_child(_button("Quitter", func() -> void: get_tree().quit()))
	_status = _label(last_message, 11)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size = Vector2(340, 0)
	box.add_child(_status)
	if _has_version_refusal() or _has_block_recovery_refusal() or last_message in [SaveSessionLease.REFUSAL, TOKEN_WRITE_REFUSAL]:
		box.move_child(_status, 1)  # sous le titre, visible sans défiler
	last_message = ""


static func _has_block_recovery_refusal() -> bool:
	return last_message in [OrganicaBlockRecovery.INCOMPATIBLE, OrganicaBlockRecovery.NEEDS_OPTION,
		TestArena.BLOCK_RECOVERY_UNSAFE]


func _has_version_refusal() -> bool:
	return last_message.begins_with("Refusé : " + NetSync.VERSION_REFUSAL_PREFIX)


func _build_join() -> void:
	var box := _screen(&"join")
	box.add_child(_title("Rejoindre une partie"))
	var same := _button("Rejoindre sur CE PC (deux fenêtres, 127.0.0.1)", func() -> void: _join("127.0.0.1"))
	box.add_child(same)
	_first_focus[&"join"] = same
	# Manette : la dernière adresse saisie est mémorisée et rejoignable sans clavier.
	var last: String = _load_last_address()
	if last != "":
		box.add_child(_button("Rejoindre la dernière adresse : %s" % last, func() -> void: _join(last)))
	box.add_child(_label("Ou saisir (clavier ou chiffres ci-dessous) l'adresse IPv4 LOCALE affichée chez l'hôte :", 11))
	_address = LineEdit.new()
	_address.placeholder_text = "ex. 192.168.1.20"
	_address.add_theme_font_size_override("font_size", GameSettings.font(12))
	box.add_child(_address)
	box.add_child(_label("Port :", 11))
	_port = LineEdit.new()
	_port.text = str(NetSync.DEFAULT_PORT)
	_port.add_theme_font_size_override("font_size", GameSettings.font(12))
	box.add_child(_port)
	_build_keypad(box)
	_join_error = _label("", 11)
	_join_error.add_theme_color_override("font_color", Color(1.0, 0.6, 0.5))
	box.add_child(_join_error)
	box.add_child(_button("Rejoindre cette adresse", func() -> void:
		var a: String = _address.text.strip_edges()
		if a.count(".") != 3:
			_join_error.text = "Saisissez une adresse IPv4 (quatre nombres séparés par des points)."
			return
		_join(a, true)))
	var net_note := _label("Par Internet : adresse PUBLIQUE de la box de l'hôte et port UDP %d ouvert chez lui — non testé à ce jour." % NetSync.DEFAULT_PORT, 11)
	net_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	net_note.custom_minimum_size = Vector2(350, 0)
	box.add_child(net_note)
	box.add_child(_button("Retour", func() -> void: show_screen(&"main")))


## Saisie de l'adresse et du port sans clavier.
func _build_keypad(box: VBoxContainer) -> void:
	_pad_target = _address
	_pad_keys.clear()
	var field := _button("", func() -> void: pass)
	var label := func() -> void: field.text = "Chiffres pour : %s   (changer)" % ("le port" if _pad_target == _port else "l'adresse")
	field.pressed.connect(func() -> void:
		_pad_target = _address if _pad_target == _port else _port
		label.call())
	label.call()
	_pad_keys["champ"] = field
	box.add_child(field)
	for line: String in ["12345", "67890"]:
		var row := HBoxContainer.new()
		box.add_child(row)
		for ch: String in line:
			row.add_child(_pad_key(ch, ch))
		row.add_child(_pad_key("." if line == "12345" else "<", "." if line == "12345" else "Effacer"))


func _pad_key(code: String, text: String) -> Button:
	var b := _button(text, func() -> void:
		if code == "<":
			_pad_target.text = _pad_target.text.left(-1)
		elif (code != "." or _pad_target == _address) and _pad_target.text.length() < (15 if _pad_target == _address else 5):
			_pad_target.text += code)
	b.autowrap_mode = TextServer.AUTOWRAP_OFF
	b.custom_minimum_size = Vector2(44, 0)
	_pad_keys[code] = b
	return b


func _build_options() -> void:
	var box := _screen(&"options")
	var panel := OptionsPanel.new()
	box.add_child(panel)
	panel.closed.connect(func() -> void: show_screen(&"main"))
	_first_focus[&"options"] = panel


func _build_new_world() -> void:
	var box := _screen(&"new_world")
	box.add_child(_title("Commencer un nouveau monde ?"))
	var t := _label("Le monde actuel (communautés, découvertes, expédition interrompue éventuelle) sera ARCHIVÉ — jamais effacé — puis un monde neuf commencera, avec une première expédition sans surnaturel. Votre profil (techniques déjà débloquées, statistiques) est conservé.", 11)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size = Vector2(340, 0)
	box.add_child(t)
	var cancel := _button("Annuler", func() -> void: show_screen(&"main"))
	box.add_child(cancel)
	_first_focus[&"new_world"] = cancel  # la validation par défaut ANNULE
	box.add_child(_button("Archiver ce monde et en commencer un nouveau",
		_archive_current_world.bind(OS.get_cmdline_user_args().has("--p04-g09"))))


func _archive_current_world(g09_enabled: bool) -> void:
	var dir := _menu_save_dir()
	var lease := SaveSessionLease.new()
	if not lease.acquire([dir]):
		_refuse_save_session()
		return
	var status := G09.prepare_native(PlayerProfile.path_for(dir), g09_enabled, lease)
	if status not in [G09.Result.OFF, G09.Result.ABSENT, G09.Result.ALREADY, G09.Result.MIGRATED]:
		last_message = "Migration G09 reportée (%s). Archivage du monde refusé." % G09.Result.keys()[status]
		_rebuild()
		return
	if not PlayerProfile.secure_before_archive(dir):
		last_message = "Profil impossible à sécuriser (%s) : l'ancien monde est CONSERVÉ, rien n'a changé." % SaveStore.last_error
		_rebuild()
		return
	var archived: String = SaveStore.archive(dir)
	if archived == "" and SaveStore.last_error != "":
		last_message = "Archivage impossible (%s) : l'ancien monde est CONSERVÉ, rien n'a changé." % SaveStore.last_error
	elif archived != "":
		last_message = "Nouveau monde prêt. Ancien monde archivé dans : %s%s" % [ProjectSettings.globalize_path(archived), (" — attention : " + SaveStore.last_error) if SaveStore.last_error != "" else ""]
	else:
		last_message = "Nouveau monde prêt (aucun monde précédent à archiver)."
	_rebuild()


func _build_room_switch() -> void:
	var box := _screen(&"room_switch")
	box.add_child(_title("Expédition interrompue"))
	var message := _label("Reprenez l’expédition ou confirmez l’abandon avant de changer de mode.", 12)
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(message)
	var resume := _button("Reprendre l’expédition", func() -> void:
		var cfg := _pending_room_switch.duplicate()
		var dir: String = cfg.get("save_dir", _menu_save_dir())
		var snap := SaveStore.read(SaveStore.recovery_path(dir), "reprise")
		var mode := "host" if TestArena._is_coop_recovery(snap) and coop_available() else "solo"
		cfg.merge({"mode": mode, "recovery": "resume", "biomes": true, "biome_rooms": true, "resolved_room_dir": true}, true)
		_launch(cfg))
	box.add_child(resume)
	_first_focus[&"room_switch"] = resume
	box.add_child(_button("Clore l’expédition et changer de mode", func() -> void:
		var cfg := _pending_room_switch.duplicate()
		cfg["recovery"] = "abandon"
		_launch(cfg)))
	box.add_child(_button("Annuler", func() -> void: show_screen(&"main")))


func _build_about() -> void:
	var box := _screen(&"about")
	box.add_child(_title("À propos de cette démo"))
	var log_line := "" if OS.has_feature("web") else "\n\nJournal de session (sur cet ordinateur uniquement) : " + ProjectSettings.globalize_path(SessionLog.DIR)
	var t := _label((ABOUT_TEXT % [HowToPlay.ROUTE, HowToPlay.HEROES, HowToPlay.platform_text(OS.has_feature("web"))])
		+ "\n\nCommandes modifiables dans Options → Commandes. « Comment jouer » détaille le clavier et la manette."
		+ log_line, 11)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size = Vector2(350, 0)
	box.add_child(t)
	var ok := _button("Compris", _close_about)
	box.add_child(ok)
	_first_focus[&"about"] = ok
	# Comment jouer : contenu adapté au dernier appareil utilisé (reconstruit à chaque ouverture).
	var how := _screen(&"howto")
	how.add_child(_title("Comment jouer"))
	var outer := _screens[&"howto"] as ScrollContainer
	outer.follow_focus = false
	_howto_scroll = HowToPlay.reading_pane(262.0)
	how.add_child(_howto_scroll)
	_howto_text = _label("", 11)
	_howto_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_howto_text.custom_minimum_size = Vector2(310, 0)
	_howto_scroll.add_child(_howto_text)
	var back := _button("Retour", func() -> void: show_screen(&"main"))
	how.add_child(back)
	_first_focus[&"howto"] = back


## La présentation compte comme vue dès qu'on la quitte (bouton ou Retour/B).
func _close_about() -> void:
	GameSettings.intro_seen = true
	GameSettings.save_settings()
	show_screen(&"main")


func _load_last_address() -> String:
	if not FileAccess.file_exists(LAST_ADDRESS_PATH):
		return ""
	var a: String = FileAccess.get_file_as_string(LAST_ADDRESS_PATH).strip_edges()
	return a if a.count(".") == 3 and a.length() <= 15 else ""


func _save_last_address(a: String) -> void:
	var f := FileAccess.open(LAST_ADDRESS_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(a)


func _rebuild() -> void:
	for c: Node in get_children():
		if not (c is Sfx) and c != _refuge and c != _logo:
			remove_child(c)
			c.queue_free()
	_screens.clear()
	_first_focus.clear()
	_build_ui()
	if is_instance_valid(_refuge):
		move_child(_refuge, _veil.get_index() - 1)
	show_screen(&"main")


# --- Navigation ---------------------------------------------------------------

func show_screen(id: StringName) -> void:
	if id == &"howto" and _howto_text != null:
		_howto_text.text = HowToPlay.text()
		_howto_scroll.scroll_vertical = 0
	for k: StringName in _screens:
		(_screens[k] as Control).visible = k == id
	if _veil != null and _screens.has(id):
		# Le voile couvre la zone de lecture de l'écran affiché.
		var scroll := _screens[id] as ScrollContainer
		_veil.position = scroll.position - Vector2(4, 5)
		_veil.size = scroll.size + Vector2(8, 4)
	var f: Variant = _first_focus.get(id)
	_silent_focus = true  # focus donné par le programme : pas de son de déplacement
	if f is OptionsPanel:
		(f as OptionsPanel).focus_first()
	elif f is Control:
		(f as Control).grab_focus()
	_silent_focus = false


func current_screen() -> StringName:
	for k: StringName in _screens:
		if (_screens[k] as Control).visible:
			return k
	return &""


func _begin_title() -> void:
	for screen: Control in _screens.values():
		screen.hide()
	_veil.hide()
	_refuge = Backdrop.new()
	_refuge.z_index = 0
	_refuge.title_left = 287.0
	_refuge.title_zoom = 0.94
	_refuge.expedition_lumiere = 1.0 if ExpeditionCloche.day_at_start(_menu_save_dir()) else 0.0
	_refuge.effects_enabled = GameSettings.effects_scale() > 0.0
	add_child(_refuge)
	move_child(_refuge, _veil.get_index())
	_logo = TextureRect.new()
	_logo.texture = WORDMARK
	_logo.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_logo.position = Vector2(165, 6)
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_logo)
	_title_menu_button = _button("Menu", _show_title_menu)
	_title_menu_button.name = &"TitleMenu"
	_title_menu_button.position = Vector2(554, 325)
	_title_menu_button.custom_minimum_size = Vector2(80, 24)
	_title_menu_button.focus_mode = Control.FOCUS_NONE
	_title_menu_button.tooltip_text = "Menu : coop, reprise et options (Échap / retour)"
	add_child(_title_menu_button)
	_phase = Phase.APPEARING if _refuge.effects_enabled else Phase.TITLE
	_logo.modulate.a = 0.0 if _phase == Phase.APPEARING else 1.0


func _process(delta: float) -> void:
	if not is_instance_valid(_refuge):
		return
	_refuge.effects_enabled = GameSettings.effects_scale() > 0.0
	if _phase == Phase.APPEARING:
		_transition_time += delta
		_logo.modulate.a = smoothstep(0.0, 0.4, _transition_time)
		if _transition_time >= 0.4:
			_phase = Phase.TITLE
	elif _phase == Phase.ZOOM:
		_transition_time += delta
		var progress := smoothstep(0.0, ZOOM_SECONDS, _transition_time)
		_refuge.title_left = lerpf(287.0, _refuge.camera_origin_for(720.0), progress)
		_refuge.title_zoom = lerpf(0.94, 1.0, progress)
		# Continuité demandée par le joueur (18/12) : aucun fondu au noir ; « Branches » remonte et sort du cadre
		# pendant que la caméra rejoint le cadrage exact du jeu (héros au Refuge, zoom 1).
		if is_instance_valid(_logo):
			_logo.show()
			_logo.position.y = lerpf(6.0, -float(WORDMARK.get_height()) - 8.0, smoothstep(0.0, ZOOM_SECONDS * 0.8, _transition_time))
			_logo.modulate.a = 1.0 - smoothstep(ZOOM_SECONDS * 0.5, ZOOM_SECONDS * 0.8, _transition_time)
		if _transition_time >= ZOOM_SECONDS:
			_phase = Phase.TRANSFER
			_continue_launch(_departure)


func _input(event: InputEvent) -> void:
	InputHints.note_event(event)
	if _phase in [Phase.MENU, Phase.TRANSFER]:
		if is_instance_valid(_howto_scroll) and _howto_scroll.is_visible_in_tree() and HowToPlay.scroll_input(_howto_scroll, event):
			get_viewport().set_input_as_handled()
		return
	# Laisser le bouton traiter le cycle complet, y compris le relâchement.
	if _phase == Phase.TITLE and (event is InputEventMouseButton or event is InputEventScreenTouch) \
			and is_instance_valid(_title_menu_button) \
			and (_title_menu_button.button_pressed or _title_menu_button.get_global_rect().has_point(event.position)):
		return
	get_viewport().set_input_as_handled()
	if _phase != Phase.TITLE or not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("ui_cancel"):
		_show_title_menu()
		return
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventScreenTouch \
			or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		# Un nouveau lancement ne doit pas abandonner silencieusement une reprise.
		if SaveStore.recovery_exists(_menu_save_dir()):
			_show_title_menu()
			return
		_phase = Phase.MENU
		_title_menu_button.hide()
		# Le guide contextuel reste en jeu, pas les cartons avant le zoom.
		_launch({"mode": "solo", "cards_shown": true})


func _show_title_menu() -> void:
	if _phase != Phase.TITLE:
		return
	_phase = Phase.MENU
	_title_menu_button.hide()
	_logo.hide()
	_veil.show()
	show_screen(&"main")

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and current_screen() != &"main" and current_screen() != &"options":
		if current_screen() == &"about":
			_close_about()
		else:
			show_screen(&"main")
		get_viewport().set_input_as_handled()


func _terrain_text() -> String:
	return "Terrain : %s   (changer)" % ("creusé (essai J8)" if terrain_dug else "classique")


func _toggle_terrain() -> void:
	terrain_dug = not terrain_dug
	_terrain_button.text = _terrain_text()


func _toggle_hero() -> void:
	hero_id = &"mage" if hero_id == &"sabreur" else &"sabreur"
	_hero_button.text = "Héros : %s   (changer)" % ("Mage" if hero_id == &"mage" else "Sabreur")


func _join(address: String, remember: bool = false) -> void:
	var cfg := {"mode": "client", "address": address,
		"port": int(_port.text) if _port.text.is_valid_int() else NetSync.DEFAULT_PORT}
	if remember:
		cfg["remember_address"] = true
	_launch(cfg)


func _title(text: String) -> Label:
	var l := _label(text, GameSettings.FONT_ENLARGED)
	l.add_theme_font_override("font", GameSettings.TITLE_FONT)
	return l


func _label(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", GameSettings.font(size))
	return l


func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.add_theme_font_size_override("font_size", GameSettings.font(13))
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(func() -> void:
		Sfx.play(&"ui_ok")
		action.call())
	b.focus_entered.connect(func() -> void:
		if not _silent_focus:
			Sfx.play(&"ui_move"))
	return b


# --- Lancement ----------------------------------------------------------------

## Mode essai de la Faucheuse : solo, secteurs d'essai (touches 1/2/3), aucune sauvegarde lue ni écrite, sans début guidé.
## Refonte V4 (essai) : nouveau déroulé en solo, dans son propre dossier de sauvegarde.
const REFONTE_SAVE_DIR: String = "user://refonte_v4"
## L’essai ne modifie pas l’avancement du début guidé du jeu normal.
const REFONTE_CONFIG: Dictionary = {
	"mode": "solo", "biomes": true, "biome_rooms": false, "save_dir": REFONTE_SAVE_DIR, "guide": false,
}
const TRIAL_CONFIG: Dictionary = {"mode": "solo", "dev": true, "encounter": &"training", "biomes": false, "hero": &"faucheuse", "save_dir": "", "guide": false}


## Lancement de l'essai de la refonte : reprend automatiquement une expédition interrompue par une panne
## (sa reprise vit dans le dossier de la refonte, jamais dans la sauvegarde principale).
static func refonte_config() -> Dictionary:
	var cfg: Dictionary = REFONTE_CONFIG.duplicate()
	if not SaveStore.read(SaveStore.recovery_path(_flow_save_dir(REFONTE_SAVE_DIR, _experimental_rooms())), "reprise").is_empty():
		cfg["recovery"] = "resume"
	return cfg


## Coop en ligne (ENet) indisponible dans le navigateur ; « --no-coop » simule ce cas pour les tests.
## Ne change pas le mode de la partie normale. Le forçage ne sert qu’aux recettes du menu.
static var force_organica_web: bool = false
static var test_organica_web_dir: String = ""  # dossier temporaire, hors Web uniquement


static func organica_web_available() -> bool:
	return OS.has_feature("web") or force_organica_web


static func organica_web_save_dir() -> String:
	if not OS.has_feature("web") and force_organica_web and test_organica_web_dir.begins_with("user://test_organica_web_"):
		return test_organica_web_dir
	return TestArena.ORGANICA_WEB_SAVE_DIR


const ORGANICA_BLOCK_SAVE_DIR := "user://organica_bloc"
static var test_organica_block_dir: String = ""


static func organica_block_save_dir() -> String:
	if not OS.has_feature("web") and test_organica_block_dir.begins_with("user://test_organica_block_"):
		return test_organica_block_dir
	return ORGANICA_BLOCK_SAVE_DIR


const ORGANICA_SPRITE_FLAG := "--organica-sprite-pilot"
const ORGANICA_SPRITE_KEY := "organica_sprite_pilot"
const ORGANICA_SPRITE_SAVE_DIR := "user://organica_sprite_cb49"

static func is_organica_sprite_pilot(cfg: Dictionary) -> bool:
	return not OS.has_feature("web") and cfg.get(ORGANICA_SPRITE_KEY) == true \
		and cfg.get("organica_block") == true and cfg.get("organica_web_trial") == true \
		and cfg.get("mode") == "solo" and not cfg.get("dev", false) \
		and cfg.get("save_dir") == ORGANICA_SPRITE_SAVE_DIR

static func is_organica_web_launch(cfg: Dictionary) -> bool:
	if is_organica_sprite_pilot(cfg):
		return true
	var block: bool = cfg.get("organica_block", false) == true
	return ((organica_web_available() or block) and cfg.get("organica_web_trial") == true and cfg.get("mode") == "solo"
		and cfg.get("save_dir") == (organica_block_save_dir() if block else organica_web_save_dir()) and not cfg.get("dev", false))


static func _organica_block_config() -> Dictionary:
	return {"mode": "solo", "organica_block": true, "organica_web_trial": true, "dev": false,
		"biomes": true, "biome_rooms": true, "resolved_room_dir": true,
		"save_dir": organica_block_save_dir(), "recovery": "resume",
		"guide": false, "no_journal": true}


func _launch_organica_web() -> void:
	if not organica_web_available():
		return
	if ParcoursWeb.url_param("organica-bloc") == "1":
		_launch(_organica_block_config())
		return
	_launch({"mode": "solo", "organica_web_trial": true, "dev": false,
		"biomes": true, "biome_rooms": true, "resolved_room_dir": true,
		"save_dir": organica_web_save_dir(), "recovery": "resume",
		"guide": false, "no_journal": true})


func _launch_production04_web() -> void:
	if P04_PREVIEW.available():
		_launch({"mode": "solo", P04_PREVIEW.KEY: true})


static var force_no_coop: bool = false  # tests : simule la version navigateur
static var force_storage_volatile: bool = false  # tests : simule un navigateur sans stockage persistant
const STORAGE_WARNING: String = "Attention : ce navigateur ne conserve pas les sauvegardes (navigation privée ou stockage bloqué). La partie sera perdue en fermant la page."


## Faux dans un navigateur dont le stockage local (IndexedDB) n'est pas persistant.
static func storage_persistent() -> bool:
	return not force_storage_volatile and OS.is_userfs_persistent()


static func coop_available() -> bool:
	return not (force_no_coop or OS.has_feature("web") or OS.get_cmdline_user_args().has("--no-coop"))


func _parse_args() -> Dictionary:
	var cfg := {}
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--solo":
			cfg["mode"] = "solo"
		elif arg == "--host":
			cfg["mode"] = "host"
		elif arg.begins_with("--join="):
			cfg["mode"] = "client"
			cfg["address"] = arg.get_slice("=", 1)
		elif arg.begins_with("--port="):
			cfg["port"] = int(arg.get_slice("=", 1))
		elif arg.begins_with("--hero="):
			cfg["hero"] = StringName(arg.get_slice("=", 1))
		elif arg.begins_with("--token="):
			cfg["token"] = arg.get_slice("=", 1)
		elif arg.begins_with("--bind="):
			cfg["bind"] = arg.get_slice("=", 1)
		elif arg.begins_with("--encounter="):
			cfg["encounter"] = StringName(arg.get_slice("=", 1))
		elif arg.begins_with("--net-test="):
			cfg["net_test"] = arg.get_slice("=", 1)
		elif arg.begins_with("--lag="):
			cfg["lag"] = int(arg.get_slice("=", 1))
		elif arg.begins_with("--loss="):
			cfg["loss"] = float(arg.get_slice("=", 1))
		elif arg == "--cloche-duo":
			cfg["cloche_duo"] = true
		elif arg == "--net-test-legacy-coop":
			cfg["net_test_legacy_coop"] = true
		elif arg == "--p04-g04-puits":
			cfg[P04Troncon.FLAG] = true
		elif arg == "--p04-g10-hud":
			cfg["p04_g10_hud"] = true
		elif arg == ORGANICA_SPRITE_FLAG:
			cfg[ORGANICA_SPRITE_KEY] = true
		elif arg == "--organica-bloc":
			cfg["organica_block"] = true
		elif arg == "--organica-trial":
			cfg["organica_trial"] = true
		elif arg == "--organica-split-trial":
			cfg["organica_split_trial"] = true
		elif arg == "--organica-mirror-trial":
			cfg["organica_mirror_trial"] = true
		elif arg == "--coop-rescue-trial":
			cfg["coop_rescue_trial"] = true
		elif arg == "--coop-biomes-trial":
			cfg["coop_biomes_trial"] = true
		elif arg == "--no-predict":
			cfg["predict"] = false
		elif arg == "--stay":
			cfg["stay_on_disconnect"] = true
		elif arg.begins_with("--save-dir="):
			cfg["save_dir"] = arg.get_slice("=", 1)
		elif arg == "--resume":
			cfg["recovery"] = "resume"
		elif arg == "--abandon":
			cfg["recovery"] = "abandon"
		elif arg == "--dev":
			cfg["dev"] = true
		elif arg == "--legacy-flow":
			cfg["biomes"] = false
		elif arg == "--generated":
			cfg["generated"] = true
		elif arg == "--legacy-routes":
			cfg["generated"] = false
		elif arg == "--no-journal":
			cfg["no_journal"] = true
		elif arg == "--no-guide":
			cfg["guide"] = false
		elif arg == "--fumee":
			cfg["fumee"] = true  # fumée de la version exportée (CI) : voir FumeeExport
	return cfg


static func _coop_trial_dir(cfg: Dictionary, mode: String) -> String:
	var dir: String = cfg.get("save_dir", "")
	if dir.is_empty() and not cfg.has("net_test"):
		return "user://coop_biomes_trial".path_join(mode)
	return dir


## Les entrées du menu et le démarrage ciblent exactement le même dossier.
static func _organica_save_dir(dir: String) -> String:
	return "user://organica_trial" if dir.is_empty() else dir + "_organica"


static func _coop_host_uses_organica(cfg: Dictionary) -> bool:
	return cfg.get("organica_trial", false) == true and cfg.get("dev", false) == true \
		and cfg.get("coop_biomes_trial", false) == true


static func _coop_host_recovery_dir(cfg: Dictionary) -> String:
	var dir := _coop_trial_dir(cfg, "host")
	return _organica_save_dir(dir) if _coop_host_uses_organica(cfg) else dir


func _launch(cfg: Dictionary) -> void:
	if _phase != Phase.MENU:
		return
	if not OS.has_feature("web") and OS.get_cmdline_user_args().has("--p04-g09"):
		cfg["p04_g09"] = true
	var play_solo: bool = cfg.get("mode") == "solo" and not cfg.has("save_dir") and not cfg.has("recovery") \
			and not cfg.has(P04_PREVIEW.KEY)
	if OS.get_cmdline_user_args().has("--coop-biomes-trial") and cfg.get("mode", "solo") != "solo":
		cfg.merge(_parse_args(), false)
	if not _puits_smoke.is_empty():
		cfg.merge({"fumee_puits": _puits_smoke, "guide": false, "no_journal": true})
	if not is_organica_web_launch(cfg) and ParcoursWeb.terrain_override() == "creuse":
		terrain_dug = true  # parcours automatique de la CI : terrain creusé demandé par l'URL
	if cfg.get("mode", "solo") != "solo" and not coop_available():
		cfg["mode"] = "solo"
	if cfg.get("organica_block", false) == true and cfg.get("mode", "solo") in ["host", "client"]:
		cfg["coop_biomes_trial"] = true
		cfg["dev"] = true
		cfg["organica_trial"] = cfg["mode"] == "host"
		cfg.erase("organica_split_trial")
		cfg.erase("organica_mirror_trial")
		var trial_root: String = cfg.get("save_dir", "")
		cfg["save_dir"] = "user://organica_bloc_duo" if trial_root.is_empty() else trial_root + "_bloc_duo"
	if cfg.get("mode", "solo") == "solo":
		cfg.erase("coop_biomes_trial")
	elif cfg.get("coop_biomes_trial", false):
		var mode: String = cfg["mode"]
		var trial_dir := _coop_trial_dir(cfg, mode)
		if not trial_dir.is_empty():
			cfg["coop_profile_path"] = trial_dir.path_join("profil_coop_v4.sav")
		cfg.merge({"save_dir": trial_dir if mode == "host" else "", "guide": false, "no_journal": true}, true)
		if mode == "client" and not cfg.has("token"):
			if P04Troncon.duo_requested(cfg):
				cfg["g04_native_token_path"] = trial_dir.path_join("jeton.txt") if not trial_dir.is_empty() else ""
			else:
				cfg["deferred_token_path"] = trial_dir.path_join("jeton.txt") if not trial_dir.is_empty() else ""
	if not is_organica_web_launch(cfg) and not cfg.has("hero") and ParcoursWeb.hero_override() != &"":
		cfg["hero"] = ParcoursWeb.hero_override()  # parcours automatique de la CI : héros demandé par l'URL (?heros=mage)
	if not cfg.has("hero"):
		cfg["hero"] = hero_id if _hero_button != null else (&"mage" if cfg["mode"] == "client" else &"sabreur")
	# Choix du menu : seulement pour une partie locale ou hébergée, jamais dans un scénario de test ;
	# un argument --generated/--legacy-routes garde la priorité. L'invité suit toujours l'hôte.
	if terrain_dug and not cfg.has("generated") and not cfg.has("net_test") and cfg["mode"] != "client":
		cfg["generated"] = true
	if cfg["mode"] == "client" and not cfg.has("token") and not P04Troncon.duo_requested(cfg):
		cfg.get_or_add("deferred_token_path", TOKEN_PATH)
	# Sauvegardes : dossier normal pour le jeu ; les scénarios de test n'écrivent que si on leur
	# donne explicitement un dossier (--save-dir), pour ne jamais toucher la vraie sauvegarde.
	if not cfg.has("save_dir") and not cfg.has("net_test"):
		cfg["save_dir"] = save_dir
	if bool(cfg.get("resume_menu_rooms", false)):
		cfg.merge({"biomes": true, "biome_rooms": true}, true)
	if cfg.get("organica_trial", false) == true:
		var trial_host: bool = cfg.get("mode", "") == "host" and _coop_host_uses_organica(cfg)
		if (cfg.get("dev", false) == true and cfg.get("mode", "") == "solo") or trial_host:
			var trial_dir: String = cfg.get("save_dir", "")
			cfg["save_dir"] = _organica_save_dir(trial_dir)
			if trial_host:
				cfg["coop_profile_path"] = String(cfg["save_dir"]).path_join("profil_coop_v4.sav")
			cfg.get_or_add("recovery", "resume")
		else:
			cfg.erase("organica_trial")
	if P04Troncon.duo_requested(cfg):
		if cfg["mode"] == "host":
			var g04_dir := P04Troncon.duo_dir("host")
			cfg.merge({"save_dir": g04_dir, "coop_profile_path": g04_dir.path_join("profil_coop_v4.sav"),
				"guide": false, "no_journal": true}, true)
			cfg.get_or_add("recovery", "resume")
		# L'invité garde la configuration normale sans l'ouvrir ; ENet tranche avant le join.
	elif P04Troncon.requested(cfg):
		cfg.merge({"save_dir": P04Troncon.save_dir(), "biomes": true, "biome_rooms": true,
			"resolved_room_dir": true, "guide": false}, true)
		cfg.get_or_add("recovery", "resume")
	else:
		cfg.erase(P04Troncon.FLAG)
	P04_PREVIEW.configure(cfg)
	var configured := cfg.duplicate()
	_configure_flow(configured, experimental_rooms and not bool(cfg.get("resolved_room_dir", false)))
	if not dry_run and not dry_run_after_cards and not _reserve_launch_save(configured):
		_refuse_save_session()
		return
	var dir: String = configured.get("save_dir", "")
	if (dir != "" and configured.get("mode", "solo") != "client" and not configured.get("coop_biomes_trial", false)
			and not is_organica_web_launch(configured)):
		var snap := SaveStore.read(SaveStore.recovery_path(dir), "reprise")
		if snap.has("biome_layout") and (TestArena._is_coop_recovery(snap) != bool(configured.get("coop_biomes", false))
				or not (configured.get("biome_rooms", false) or configured.get("coop_biomes", false))):
			if cfg.get("recovery", "") == "abandon":
				configured["close_room_recovery"] = true
			else:
				# Aucun jeu ne s’ouvre tant que le choix n’est pas fait. Le choix reprendra le verrou.
				if _pending_session_lease != null:
					_pending_session_lease.release()
					_pending_session_lease = null
				if not _screens.has(&"room_switch"):
					_build_ui()
				_pending_room_switch = cfg.duplicate()
				show_screen(&"room_switch")
				return
	cfg.merge(configured, true)
	if play_solo and is_instance_valid(_refuge) and GameSettings.effects_scale() > 0.0 \
			and not cfg.get("dev", false) and not cfg.has("net_test"):
		_departure = cfg
		_veil.hide()
		for screen: Control in _screens.values():
			screen.hide()
		if _cards_needed(cfg):
			# Premier lancement : les cartons passent avant le zoom, sur le titre ; le zoom mène ensuite droit au jeu.
			cfg["cards_shown"] = true
			_play_cards(cfg, true)
			return
		_start_zoom()
		return
	_continue_launch(cfg)


func _start_zoom() -> void:
	_transition_time = 0.0
	_phase = Phase.ZOOM


func _cards_needed(cfg: Dictionary) -> bool:
	return bool(cfg.get("guide", not cfg.has("net_test"))) and not GameSettings.guide_done and not cfg.has("net_test") \
		and guide_cards_enabled and not cfg.get("cards_shown", false)


func _continue_launch(cfg: Dictionary) -> void:
	if dry_run:
		launch_requested.emit(cfg)
		return
	# Début guidé : jeu réel seulement (jamais dans un scénario de test réseau) ; chaque appareil suit son réglage.
	# La clé est toujours posée en jeu réel : faux = pas de guide LOCAL, mais l'hôte arbitre quand même pantin et sac
	# pour un invité débutant.
	if not cfg.has("guide"):
		cfg["guide"] = not cfg.has("net_test")
	# E0 : les cartons passent AVANT l'arrivée au Refuge (entre « Jouer » et l'arène), jamais par-dessus le jeu.
	if bool(cfg["guide"]) and not GameSettings.guide_done and not cfg.has("net_test") and guide_cards_enabled \
			and not cfg.get("cards_shown", false):
		_play_cards(cfg)
		return
	_start_arena(cfg)


## Tests : après les cartons, émettre launch_requested au lieu de créer l'arène.
var dry_run_after_cards: bool = false
## Cartons E0 avant l'arrivée au Refuge (désactivables par les tests).
var guide_cards_enabled: bool = true
var guide_cards: GuideCards
## Entrée qui a fermé le dernier carton : neutralisée jusqu'à son relâchement (elle ne passe pas dans le jeu).
var _cards_release_action: StringName = &""


func _reveal(target: Node) -> void:
	if _phase != Phase.TRANSFER:
		return
	var layer := CanvasLayer.new()
	layer.layer = 100
	target.add_child(layer)
	# Depuis le zoom du titre : la dernière image du Refuge (même cadrage que la caméra du jeu) s'efface au-dessus du
	# jeu ; seuls le héros et l'interface apparaissent, sans écran noir ni coupe.
	var last: Image = null
	if target is TestArena and is_instance_valid(_refuge) and DisplayServer.get_name() != "headless":
		last = get_viewport().get_texture().get_image()
	if last != null and not last.is_empty():
		var still := TextureRect.new()
		still.texture = ImageTexture.create_from_image(last)
		still.mouse_filter = Control.MOUSE_FILTER_IGNORE
		still.set_anchors_preset(Control.PRESET_FULL_RECT)
		still.stretch_mode = TextureRect.STRETCH_SCALE
		layer.add_child(still)
		var fade := layer.create_tween()
		fade.tween_property(still, "modulate:a", 0.0, 0.35)
		fade.tween_callback(layer.queue_free)
		return
	var shade := ColorRect.new()
	shade.color = Color.BLACK
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(shade)
	var tween := layer.create_tween()
	tween.tween_property(shade, "modulate:a", 0.0, 0.22)
	tween.tween_callback(layer.queue_free)


func _play_cards(cfg: Dictionary, then_zoom: bool = false) -> void:
	guide_cards = GuideCards.new()
	guide_cards.biomes = bool(cfg.get("biomes", false))
	var dir: String = cfg.get("save_dir", "")
	if cfg.get("recovery", "") == "resume" and dir != "":
		var snap := SaveStore.read(SaveStore.recovery_path(dir), "reprise")
		if not snap.is_empty():
			guide_cards.biomes = TestArena.recovery_flow(snap) == "biomes"
	add_child(guide_cards)
	_reveal(guide_cards)
	guide_cards.finished.connect(func() -> void: _after_cards(cfg, then_zoom))


## Attend le relâchement de la seule entrée qui a fermé les cartons, puis lance (aucun délai fixe : un nouvel appui
## n'est jamais avalé, une attaque maintenue pour fermer ne tire pas en arrivant).
func _after_cards(cfg: Dictionary, then_zoom: bool = false) -> void:
	_cards_release_action = guide_cards.closing_action if guide_cards != null else &""
	while _cards_release_action != &"" and InputMap.has_action(_cards_release_action) and Input.is_action_pressed(_cards_release_action) \
			and is_inside_tree():
		await get_tree().process_frame
	_cards_release_action = &""
	if not is_inside_tree():
		return
	if then_zoom:
		if is_instance_valid(guide_cards):
			guide_cards.queue_free()
		guide_cards = null
		_start_zoom()
		return
	_start_arena(cfg)


static func _experimental_rooms() -> bool:
	return OS.get_cmdline_user_args().has("--biome-rooms")


func _menu_save_dir() -> String:
	return _flow_save_dir(save_dir, experimental_rooms)


static func _flow_save_dir(dir: String, experimental: bool) -> String:
	return dir + "_salles" if experimental and dir != "" else dir


static func _configure_flow(cfg: Dictionary, experimental: bool) -> void:
	var normal_solo: bool = not cfg.has("encounter") and not cfg.has("net_test") \
		and ParcoursWeb.url_param("historique") != "1"
	var solo: bool = cfg.get("mode", "solo") == "solo"
	var coop: bool = cfg.get("mode", "solo") == "host" and (cfg.get("coop_biomes_trial", false)
		or not (cfg.has("net_test") and cfg.get("net_test_legacy_coop", false)))
	cfg["coop_biomes"] = coop
	var use_biomes: bool = solo and bool(cfg.get("biomes", normal_solo))
	var use_rooms: bool = use_biomes and (experimental or bool(cfg.get("biome_rooms", true)))
	cfg["biomes"] = use_biomes or coop
	cfg["biome_rooms"] = use_rooms
	cfg["experimental_biomes"] = use_rooms and experimental
	if cfg["experimental_biomes"]:
		cfg["save_dir"] = _flow_save_dir(String(cfg.get("save_dir", "")), true)


func _refuse_save_session() -> void:
	last_message = SaveSessionLease.REFUSAL
	if DisplayServer.get_name() == "headless":
		print(last_message)
	_rebuild()


func _reserve_launch_save(cfg: Dictionary) -> bool:
	if OS.has_feature("web"):
		return true
	var lease := _pending_session_lease if _pending_session_lease != null else SaveSessionLease.new()
	var dirs: Array[String] = [String(cfg.get("save_dir", ""))]
	var profile_file := String(cfg.get("coop_profile_path", ""))
	if not profile_file.is_empty():
		dirs.append(profile_file.get_base_dir())
	if cfg["mode"] == "client" and P04Troncon.duo_requested(cfg):
		# L'identité offerte par l’hôte peut choisir le profil pilote ou le profil courant.
		dirs.append(P04Troncon.duo_dir("client"))
	if not lease.acquire(dirs):
		_pending_session_lease = null
		return false
	_pending_session_lease = lease
	return true


func _start_arena(cfg: Dictionary) -> void:
	if dry_run_after_cards:
		launch_requested.emit(cfg)
		return
	if cfg.has("deferred_token_path"):
		var token_path: String = cfg["deferred_token_path"]
		cfg.erase("deferred_token_path")
		var token := resolve_guest_token(token_path, cfg.has("net_test"))
		if token.is_empty():
			if _pending_session_lease != null:
				_pending_session_lease.release()
				_pending_session_lease = null
			last_message = TOKEN_WRITE_REFUSAL
			if DisplayServer.get_name() == "headless":
				print(last_message)
			_rebuild()
			return
		cfg["token"] = token
	if cfg.erase("remember_address"):
		_save_last_address(cfg["address"])
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.save_session_lease = _pending_session_lease
	_pending_session_lease = null
	arena.net_config = cfg
	# Relecture GPT de Floz (11/12) : l'essai solo (--dev) passe aussi la salle d'attente.
	var organica_host: bool = cfg.get("mode", "") == "host" and cfg.get("coop_biomes_trial", false) == true
	var organica_solo: bool = cfg.get("mode", "") == "solo" and cfg.get("dev", false) == true
	var organica_web: bool = is_organica_web_launch(cfg)
	if not organica_web:
		arena.net_config.erase("organica_web_trial")
	arena.organica_rooms = organica_web or (cfg.get("organica_trial", false) == true and (organica_host or organica_solo))
	arena.organica_split_trial = organica_host and arena.organica_rooms and cfg.get("dev", false) == true \
		and cfg.get("organica_split_trial", false) == true
	arena.organica_mirror_trial = arena.organica_split_trial and cfg.get("organica_mirror_trial", false) == true
	arena.start_encounter = cfg.get("encounter", SectorDefs.START)
	# J8 : routes générées sur demande (--generated) ; par défaut et dans les scénarios de test, on garde
	# la géométrie J7 tant que J8-b n est pas validé. L invité suit toujours la géométrie de l hôte.
	arena.generated_routes = bool(cfg.get("generated", false))
	arena.biome_mode = bool(cfg.get("biomes", false))
	# Refuge « bourg » : jeu normal en mode biomes (solo, hôte) ; l'invité suit l'hôte par l'instantané.
	# Même décision que le parcours des Puits : robots réseau et fumées gardent l'ancien Refuge et l'ancien plan,
	# le jeu normal a la carte bourg ET la chute vers Cloisons (jamais un puits sans destination).
	# Seulement quand le puits mène vraiment aux Cloisons : solo avec salles de biome, ou hôte coop. L'essai « Puits (solo) »
	# sans salles garde l'ancien Refuge et sa porte (sinon puits refusé et portes fermées : joueur coincé).
	var bourg_mode: String = String(cfg.get("mode", "solo"))
	# Recette réseau de la première expédition : parcours réel (Refuge bourg, Cloisons) imposé aux deux instances.
	var cloche_duo_test: bool = cfg.get("cloche_duo", false) == true
	if cloche_duo_test:
		arena.cloisons_route = TestArena.ROUTE_CLOISONS
	arena.refuge_bourg = arena.cloisons_route_on() and ((bourg_mode == "solo" and arena.biome_mode and bool(cfg.get("biome_rooms", false))) \
		or (bourg_mode == "host" and (cfg.get("coop_biomes_trial", false) == true or cfg.get("coop_biomes", false) == true)))
	arena.biome_rooms_enabled = bool(cfg.get("biome_rooms", false))
	# Première expédition (décision du joueur, 19/12) : début normal de la partie solo au Refuge bourg.
	# À deux, l'hôte décide (cloche, Charognard, racines, jour) ; l'invité suit par l'instantané.
	arena.expedition_cloche_jeu = arena.refuge_bourg and bourg_mode in ["solo", "host"] and not arena.organica_rooms \
		and (not cfg.has("net_test") or cloche_duo_test) and not P04Troncon.requested(cfg) \
		and not P04Troncon.duo_requested(cfg) and cfg.get("dev", false) != true
	arena.experimental_biomes = bool(cfg.get("experimental_biomes", false))
	if cfg.has("net_test"):
		var driver: Node = load(NET_TEST_DRIVER).new()
		driver.name = "NetTestDriver"
		driver.set("scenario", cfg["net_test"])
		arena.add_child(driver)
	# Arène à la racine, au même chemin (/root/TestArena) sur les deux instances : requis par les RPC.
	var tree := get_tree()
	tree.root.add_child(arena)
	tree.current_scene = arena
	if guide_cards == null:
		_reveal(arena)
	if not organica_web:
		ParcoursWeb.attach_if_requested(arena)  # jamais de robot sur le bouton d'essai Organica
	if bool(cfg.get("fumee", false)) or cfg.has("fumee_puits"):
		var fumee := FumeeExport.new()
		fumee.name = "FumeeExport"
		fumee.arena = arena
		fumee.puits = cfg.get("fumee_puits", {})
		arena.add_child(fumee)
	queue_free()


## Sans chemin, seule une recette volontaire peut utiliser un jeton éphémère.
static func resolve_guest_token(path: String, net_test: bool) -> String:
	if path.is_empty():
		return "essai-v4-%08x%08x" % [randi(), randi()] if net_test else ""
	return _load_or_create_token(path)


static func _read_token(path: String) -> String:
	var token := FileAccess.get_file_as_string(path).strip_edges() if FileAccess.file_exists(path) else ""
	return token if (token.length() >= 8 if path == TOKEN_PATH else NetSync.is_valid_token(token)) else ""


## Jeton de reconnexion persistant. Un jeton généré n'est jamais utilisé avant
## écriture, fermeture, installation du fichier et relecture exacte.
static func _load_or_create_token(path: String = TOKEN_PATH) -> String:
	var token := _read_token(path)
	if not token.is_empty():
		return token
	# Deux save-dir CLI différents peuvent malgré tout partager le jeton natif.
	# La clef réservée à sa création n'entre pas en conflit avec le bail du profil.
	var creation := SaveSessionLease.new()
	if not creation.acquire([path + ".creation"]):
		return _read_token(path)  # une autre copie a éventuellement fini entre les deux lectures
	token = _read_token(path)
	if token.is_empty():
		token = _create_persistent_token(path)
	creation.release()
	return token


static func _create_persistent_token(path: String) -> String:
	var directory := path.get_base_dir()
	if not directory.is_empty() and not DirAccess.dir_exists_absolute(directory) \
			and DirAccess.make_dir_recursive_absolute(directory) != OK:
		return ""
	var token := "%08x%08x" % [randi(), randi()]
	var tmp := "%s.creation-%d-%d.tmp" % [path, OS.get_process_id(), Time.get_ticks_usec()]
	var writer := FileAccess.open(tmp, FileAccess.WRITE)
	if writer == null:
		return ""
	writer.store_string(token)
	writer.flush()
	var ok := writer.get_error() == OK
	writer.close()
	if not ok or FileAccess.get_file_as_string(tmp) != token or DirAccess.rename_absolute(tmp, path) != OK:
		DirAccess.remove_absolute(tmp)
		return ""
	return token if FileAccess.get_file_as_string(path) == token else ""
