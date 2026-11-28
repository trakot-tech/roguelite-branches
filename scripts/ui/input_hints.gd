class_name InputHints
extends RefCounted
## Invites d'interaction adaptées au dernier appareil utilisé (clavier ou manette) — J7.
## Mis à jour par le HUD et le menu à chaque entrée ; aucune configuration nécessaire.

static var using_pad: bool = false

const KEY_NAMES: Dictionary = {
	&"interact": "E", &"jump": "Espace", &"attack": "J", &"zone": "K", &"dodge": "L",
	&"pause": "Échap", &"swap_hero": "Tab", &"up_down": "Haut/Bas", &"accept": "Entrée",
}
const PAD_NAMES: Dictionary = {
	&"interact": "LB", &"jump": "A", &"attack": "X", &"zone": "Y", &"dodge": "B",
	&"pause": "Start", &"swap_hero": "Select", &"up_down": "Croix haut/bas", &"accept": "A",
}


## Met à jour l'appareil courant d'après un événement réel (un petit mouvement de stick ne compte pas).
static func note_event(event: InputEvent) -> void:
	if event is InputEventJoypadButton and (event as InputEventJoypadButton).pressed:
		using_pad = true
	elif event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5:
		using_pad = true
	elif (event is InputEventKey and (event as InputEventKey).pressed) or event is InputEventMouseButton:
		using_pad = false


## Nom de la commande sur l'appareil courant, ex. key(&"interact") -> "E" ou "LB".
static func key(action: StringName) -> String:
	# Commandes remappées (unité 6) : on affiche la première commande réellement attribuée.
	if InputRemap.is_custom():
		if using_pad and InputRemap.pad_remappable(action) and not InputRemap.pad_of(action).is_empty():
			return InputRemap.pad_name(InputRemap.pad_of(action)[0])
		if not using_pad and not InputRemap.keys_of_safe(action).is_empty():
			return InputRemap.key_name(InputRemap.keys_of_safe(action)[0])
	return String((PAD_NAMES if using_pad else KEY_NAMES).get(action, String(action)))


static func hold(action: StringName, what: String) -> String:
	return "Maintenir %s : %s" % [key(action), what]
