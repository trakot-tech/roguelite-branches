class_name Rumble
extends RefCounted
## Vibrations de la manette (cahier V2 §7), toujours sur la manette du joueur local. Sans manette, sans moteur ou dans un
## navigateur qui ne les gère pas : rien ne se passe, le jeu continue. « ultimate_ready » : ultime de nouveau prêt.

## id -> [intensité 0-1, durée en secondes]
const EFFECTS: Dictionary = {
	&"attack": [0.10, 0.035], &"dash": [0.15, 0.060], &"heavy": [0.35, 0.100], &"hurt": [0.65, 0.150],
	&"parry": [0.55, 0.090], &"ultimate": [0.85, 0.300], &"ultimate_ready": [0.20, 0.080],
}
## Effet en cours : une vibration plus faible ne coupe pas une plus forte.
static var _strength: float = 0.0
static var _until_ms: int = 0
static var _device: int = -1
## Tests : sorties [manette, intensité, durée] au lieu du matériel (null = matériel).
static var test_log: Variant = null


static func play(id: StringName) -> void:
	if not EFFECTS.has(id) or not InputHints.using_pad or InputHints.last_pad < 0 or GameSettings.vibration <= 0:
		return
	var strength: float = float(EFFECTS[id][0]) * clampf(GameSettings.vibration / 100.0, 0.0, 1.0)
	var now: int = Time.get_ticks_msec()
	if now < _until_ms and strength < _strength:
		return
	if _device >= 0 and _device != InputHints.last_pad:
		stop()
	_device = InputHints.last_pad
	_strength = strength
	_until_ms = now + int(float(EFFECTS[id][1]) * 1000.0)
	if test_log != null:
		(test_log as Array).append([_device, strength, EFFECTS[id][1]])
		return
	Input.start_joy_vibration(_device, strength, strength, EFFECTS[id][1])


static func stop() -> void:
	if _device < 0:
		return
	if test_log != null:
		(test_log as Array).append([_device, 0.0, 0.0])
	else:
		Input.stop_joy_vibration(_device)
	_device = -1
	_strength = 0.0
	_until_ms = 0
