class_name InputHints
extends RefCounted
## Invites d'interaction adaptées au dernier appareil utilisé (clavier ou manette) — J7.
## Mis à jour par le HUD et le menu à chaque entrée ; aucune configuration nécessaire.

static var using_pad: bool = false
## Dernière manette utilisée reconnue comme Sony (PS5 DualSense, PS4 DualShock…) : noms PlayStation.
static var sony_pad: bool = false
static var _sony_known: bool = false

const KEY_NAMES: Dictionary = {
	&"interact": "E", &"jump": "Espace", &"attack": "J", &"zone": "K", &"dodge": "L",
	&"pause": "Échap", &"swap_hero": "Tab", &"up_down": "Haut/Bas", &"accept": "Entrée",
}
const PAD_NAMES: Dictionary = {
	&"interact": "LB", &"jump": "A", &"attack": "X", &"zone": "Y", &"dodge": "B",
	&"pause": "Start", &"swap_hero": "Select", &"up_down": "Croix haut/bas", &"accept": "A",
}
const PAD_NAMES_PS: Dictionary = {
	&"interact": "L1", &"jump": "Croix", &"attack": "Carré", &"zone": "Triangle", &"dodge": "Rond",
	&"pause": "Options", &"swap_hero": "Create", &"up_down": "Flèches haut/bas", &"accept": "Croix",
}


## Met à jour l'appareil courant d'après un événement réel (un petit mouvement de stick ne compte pas).
static func note_event(event: InputEvent) -> void:
	if event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		using_pad = true
		_note_device(event.device)
	elif event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5:
		using_pad = true
		_note_device(event.device)
	elif (event is InputEventKey and (event as InputEventKey).pressed) or event is InputEventMouseButton:
		using_pad = false


static func _note_device(device: int) -> void:
	sony_pad = is_sony_name(Input.get_joy_name(device))
	_sony_known = true


## Nom de manette Sony, tel que le donnent SDL (PC) ou le navigateur (Web, identifiant fabricant 054c).
static func is_sony_name(joy_name: String) -> bool:
	var n: String = joy_name.to_lower()
	for k: String in ["dualsense", "dualshock", "playstation", "ps5", "ps4", "ps3", "sony", "054c"]:
		if n.contains(k):
			return true
	return n.strip_edges() == "wireless controller"


## Noms des boutons à afficher : réglage du joueur, sinon la manette réellement utilisée (ou branchée).
static func playstation() -> bool:
	match GameSettings.pad_style_mode:
		1:
			return false
		2:
			return true
	if not _sony_known:
		var pads: Array[int] = Input.get_connected_joypads()
		return not pads.is_empty() and is_sony_name(Input.get_joy_name(pads[0]))
	return sony_pad


## Nom de la commande sur l'appareil courant, ex. key(&"interact") -> "E" ou "LB".
static func key(action: StringName) -> String:
	# Commandes remappées (unité 6) : on affiche la première commande réellement attribuée.
	if InputRemap.is_custom():
		if using_pad and InputRemap.pad_remappable(action) and not InputRemap.pad_of(action).is_empty():
			return InputRemap.pad_name(InputRemap.pad_of(action)[0])
		if not using_pad and not InputRemap.keys_of_safe(action).is_empty():
			return InputRemap.key_name(InputRemap.keys_of_safe(action)[0])
	if using_pad and playstation():
		return String(PAD_NAMES_PS.get(action, String(action)))
	return String((PAD_NAMES if using_pad else KEY_NAMES).get(action, String(action)))


static func hold(action: StringName, what: String) -> String:
	return "Maintenir %s : %s" % [key(action), what]
