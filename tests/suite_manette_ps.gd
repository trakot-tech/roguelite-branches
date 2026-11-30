extends RefCounted
## Manette PS5 (DualSense) : mêmes boutons que la manette Xbox côté Godot, noms PlayStation à l'écran.
## Détection par le nom (SDL sur PC, identifiant 054c dans le navigateur), réglage forcé, aide et invites.

var t: Node


func run(runner: Node) -> void:
	t = runner
	var mode0: int = GameSettings.pad_style_mode
	var pad0: bool = InputHints.using_pad
	t.check(InputHints.is_sony_name("PS5 Controller") and InputHints.is_sony_name("DualSense Wireless Controller")
		and InputHints.is_sony_name("054c-0ce6-DualSense Wireless Controller") and InputHints.is_sony_name("Wireless Controller")
		and not InputHints.is_sony_name("Xbox Series Controller") and not InputHints.is_sony_name("8BitDo Pro 2"),
		"Manette PS : reconnaissance des noms Sony (PC et navigateur), pas des autres manettes")
	GameSettings.pad_style_mode = 2
	InputHints.using_pad = true
	var names_ok: bool = InputRemap.pad_name(JOY_BUTTON_A) == "Croix" and InputRemap.pad_name(JOY_BUTTON_B) == "Rond" \
		and InputRemap.pad_name(JOY_BUTTON_X) == "Carré" and InputRemap.pad_name(JOY_BUTTON_Y) == "Triangle" \
		and InputRemap.pad_name(JOY_BUTTON_LEFT_SHOULDER) == "L1" and InputRemap.pad_name(JOY_BUTTON_START) == "Options"
	t.check(names_ok, "Manette PS : Croix, Rond, Carré, Triangle, L1, Options")
	t.check(InputHints.key(&"interact") == "L1" and InputHints.key(&"jump") == "Croix" and InputHints.key(&"pause") == "Options",
		"Manette PS : invites en jeu (« Maintenir L1 »…) : %s" % InputHints.hold(&"interact", "prendre"))
	var help: String = Hud.help_text()
	t.check(help.contains("Croix saut") and help.contains("Options pause") and not help.contains("LB"),
		"Manette PS : aide F1 avec les noms PlayStation")
	var how: String = HowToPlay.text()
	t.check(how.contains("Croix saut") and how.contains("Carré attaque") and how.contains("Options : pause") and not how.contains("Start"),
		"Manette PS : « Comment jouer » avec les noms PlayStation")
	GameSettings.pad_style_mode = 1
	t.check(InputRemap.pad_name(JOY_BUTTON_A) == "A" and InputHints.key(&"interact") == "LB" and Hud.help_text() == Hud.HELP_TEXT,
		"Manette PS : réglage Xbox forcé -> noms d'origine")
	# Persistance du réglage dans reglages.cfg.
	var path0: String = GameSettings.path_override
	GameSettings.path_override = "user://manette_ps_reglages.cfg"
	GameSettings.pad_style_mode = 2
	GameSettings.save_settings()
	GameSettings.pad_style_mode = 0
	GameSettings.load_settings()
	t.check(GameSettings.pad_style_mode == 2, "Manette PS : réglage « PlayStation » conservé entre deux sessions")
	DirAccess.remove_absolute("user://manette_ps_reglages.cfg")
	GameSettings.path_override = path0
	GameSettings.pad_style_mode = mode0
	GameSettings.load_settings()
	GameSettings.pad_style_mode = mode0
	InputHints.using_pad = pad0
