class_name GameSettings
extends RefCounted
## Réglages du joueur (J7), conservés dans user://reglages.cfg (fichier texte lisible).
## Volume général, coupure du son, plein écran, taille du texte, aide au démarrage, présentation vue.

const LocalData = preload("res://scripts/core/local_data_reader.gd")

const PATH: String = "user://reglages.cfg"
const SAVE_ERROR_MESSAGE: String = "Enregistrement impossible. Les modifications restent actives pour cette session."
const FONT_NATIVE: int = 12
const FONT_ENLARGED: int = FONT_NATIVE * 2
const BODY_FONT: FontFile = preload("res://art/fonts/taille_deau_texte.ttf")
const TITLE_FONT: FontFile = preload("res://art/fonts/taille_deau_titres.ttf")
## Intensité des secousses et flashs : 0 normal, 1 réduit, 2 désactivé (unité 6).
const EFFECTS_IDS: Array[String] = ["normal", "reduit", "desactive"]
const EFFECTS_LABELS: Array[String] = ["Normal", "Réduit", "Désactivé"]
const EFFECTS_SCALES: Array[float] = [1.0, 0.4, 0.0]
## Aide daltonisme : 0 palette d'origine, 1 danger jaune + hachures (unité 6).
const COLORBLIND_IDS: Array[String] = ["aucune", "danger_contraste"]
const COLORBLIND_LABELS: Array[String] = ["Désactivée", "Danger jaune + hachures"]
## Noms des boutons de manette affichés : 0 automatique (manette Sony détectée -> PlayStation), 1 Xbox, 2 PlayStation.
const PAD_STYLE_IDS: Array[String] = ["auto", "xbox", "playstation"]
const PAD_STYLE_LABELS: Array[String] = ["Automatique", "Xbox (A, B, X, Y)", "PlayStation (Croix, Rond, Carré, Triangle)"]

static var volume: float = 0.8
static var muted: bool = false
static var fullscreen: bool = false
static var large_text: bool = false
static var help_at_start: bool = true
static var intro_seen: bool = false
## Début guidé terminé (ou passé) sur CET appareil : [jeu] guide_termine (jamais dans la sauvegarde du monde).
static var guide_done: bool = false
static var effects_mode: int = 0
static var colorblind_mode: int = 0
static var pad_style_mode: int = 0
## Force des vibrations, 0 à 100.
static var vibration: int = 100
static var _loaded: bool = false
## Tests : chemin de remplacement (ne touche jamais les réglages réels).
static var path_override: String = ""


static func path() -> String:
	return path_override if path_override != "" else PATH


static func _settings_source() -> String:
	var target := path()
	# Sur Windows, le dernier fichier valide peut être ici après une interruption du remplacement.
	if not FileAccess.file_exists(target) and FileAccess.file_exists(target + ".bak"):
		return target + ".bak"
	return target


static func _read_settings() -> ConfigFile:
	var file := LocalData.read_text(_settings_source(), LocalData.SETTINGS_LIMIT)
	return LocalData.settings(file["text"]) if file.has("text") else null


static func load_settings() -> void:
	var cfg := _read_settings()
	if cfg != null:
		var v: Variant = cfg.get_value("audio", "volume", 0.8)
		volume = clampf(float(v), 0.0, 1.0) if (v is float or v is int) else 0.8  # valeur éditée à la main : ignorée
		muted = cfg.get_value("audio", "muet", false) == true
		fullscreen = cfg.get_value("affichage", "plein_ecran", false) == true
		large_text = cfg.get_value("affichage", "grand_texte", false) == true
		help_at_start = cfg.get_value("jeu", "aide_au_demarrage", true) == true
		intro_seen = cfg.get_value("jeu", "presentation_vue", false) == true
		guide_done = cfg.get_value("jeu", "guide_termine", false) == true
		effects_mode = maxi(EFFECTS_IDS.find(str(cfg.get_value("accessibilite", "effets", "normal"))), 0)
		colorblind_mode = maxi(COLORBLIND_IDS.find(str(cfg.get_value("accessibilite", "daltonisme", "aucune"))), 0)
		pad_style_mode = maxi(PAD_STYLE_IDS.find(str(cfg.get_value("manette", "noms_boutons", "auto"))), 0)
		var vib: Variant = cfg.get_value("manette", "vibrations", 100)
		vibration = clampi(int(vib), 0, 100) if (vib is int or vib is float) else 100
		InputRemap.from_cfg(cfg)
	else:
		volume = 0.8
		muted = false
		fullscreen = false
		large_text = false
		help_at_start = true
		intro_seen = false
		guide_done = false
		effects_mode = 0
		colorblind_mode = 0
		pad_style_mode = 0
		vibration = 100
		InputRemap.custom.clear()
		InputRemap.move_right_stick = false
		InputRemap.saved_pad.clear()
	InputRemap.apply()
	_loaded = true


static func ensure_loaded() -> void:
	if not _loaded:
		load_settings()


static func save_settings() -> Error:
	# Un fichier refusé reste intact, y compris lors de l'autosauvegarde de la présentation.
	if FileAccess.file_exists(_settings_source()) and _read_settings() == null:
		return ERR_FILE_CORRUPT
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "volume", snappedf(volume, 0.05))
	cfg.set_value("audio", "muet", muted)
	cfg.set_value("affichage", "plein_ecran", fullscreen)
	cfg.set_value("affichage", "grand_texte", large_text)
	cfg.set_value("jeu", "aide_au_demarrage", help_at_start)
	cfg.set_value("jeu", "presentation_vue", intro_seen)
	cfg.set_value("jeu", "guide_termine", guide_done)
	cfg.set_value("accessibilite", "effets", EFFECTS_IDS[effects_mode])
	cfg.set_value("accessibilite", "daltonisme", COLORBLIND_IDS[colorblind_mode])
	cfg.set_value("manette", "noms_boutons", PAD_STYLE_IDS[pad_style_mode])
	cfg.set_value("manette", "vibrations", vibration)
	InputRemap.to_cfg(cfg)
	var tmp := path() + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var contents := cfg.encode_to_text()
	file.store_string(contents)
	file.flush()
	var error := file.get_error()
	file.close()
	if error == OK and FileAccess.get_file_as_string(tmp) != contents:
		error = ERR_FILE_CANT_WRITE
	if error == OK:
		error = _replace_settings(tmp, path())
	if error != OK:
		DirAccess.remove_absolute(tmp)
	return error


static func _replace_settings(tmp: String, target: String) -> Error:
	var backup := target + ".bak"
	if OS.get_name() == "Windows" and FileAccess.file_exists(target):
		# Le renommage Godot sous Windows supprime d'abord une destination existante.
		if FileAccess.file_exists(backup):
			var cleanup_error := DirAccess.remove_absolute(backup)
			if cleanup_error != OK:
				return cleanup_error
		var backup_error := DirAccess.rename_absolute(target, backup)
		if backup_error != OK:
			return backup_error
	var error := DirAccess.rename_absolute(tmp, target)
	if error == OK and FileAccess.file_exists(backup):
		DirAccess.remove_absolute(backup)
	return error


## Applique son et affichage (le texte est lu par le HUD et les menus).
static func apply() -> void:
	var bus: int = 0
	InputRemap.apply()
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(bus, muted or volume <= 0.001)
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)


static func text_scale() -> float:
	return 2.0 if large_text else 1.0


static func font(size: int, scalable: bool = true) -> int:
	# Choisit une taille nette. Les grands titres à 24 px y restent dans les deux modes.
	var requested: float = size * (text_scale() if scalable else 1.0)
	return clampi(roundi(requested / FONT_NATIVE), 1, 2) * FONT_NATIVE


## Facteur d'intensité des secousses et flashs : 1.0 normal, 0.4 réduit, 0.0 désactivé.
static func effects_scale() -> float:
	return EFFECTS_SCALES[clampi(effects_mode, 0, EFFECTS_SCALES.size() - 1)]


static func colorblind_on() -> bool:
	return colorblind_mode == 1


## Couleur de danger (télégraphes, projectiles hostiles) : rouge-orangé d'origine, ou jaune vif.
static func warn_color() -> Color:
	return Color(1.0, 0.88, 0.1) if colorblind_on() else Color(1.0, 0.3, 0.25)


## Contour / ligne claire de danger.
static func warn_edge() -> Color:
	return Color(1.0, 0.97, 0.6) if colorblind_on() else Color(1.0, 0.55, 0.45)


static func hostile_projectile_color() -> Color:
	return Color(1.0, 0.88, 0.1) if colorblind_on() else Color(1.0, 0.45, 0.3)


## Couleur du flash de coup : blanc franc (normal), simple éclaircissement (réduit), aucun (désactivé).
static func flash_color(base: Color) -> Color:
	match effects_mode:
		0:
			return Color.WHITE
		1:
			return base.lightened(0.4)
	return base
