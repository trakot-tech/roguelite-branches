class_name Juice
extends RefCounted
## Retour d'impact (« juice ») des coups des héros : gel de la pose de l'attaquant et secousse d'écran.
## Purement visuel : ni la physique, ni les dégâts, ni l'état réseau ne changent (pas d'Engine.time_scale).
## La secousse ne concerne que la caméra du joueur local et suit le réglage « Secousses et flashs ».
## Valeurs provisoires du 18/12 (retour du joueur : « il manque les effets et le juice ») ; à caler sur le tableau
## de GPT de Bobby (CB-20261218-09).

## ability_id -> [images de gel à 60 i/s, amplitude de secousse en px internes, durée de secousse en s]
const HITS: Dictionary = {
	&"sabreur_slash": [2, 0.0, 0.0],
	&"sabreur_heavy": [5, 2.0, 0.14],
	&"sabreur_charged": [6, 3.0, 0.18],
	&"sabreur_combo_launch": [4, 1.5, 0.10],
	&"sabreur_combo_slam": [6, 3.0, 0.18],
	&"sabreur_upcut": [4, 1.5, 0.10],
	&"sabreur_plunge": [5, 2.5, 0.16],
	&"sabreur_crescent": [3, 1.5, 0.10],
	&"sabreur_wave": [3, 1.5, 0.10],
	&"sabreur_riposte": [7, 3.0, 0.18],
	&"sabreur_precision": [5, 2.0, 0.12],
	&"mage_bolt": [1, 0.0, 0.0],
	&"mage_heavy": [3, 1.5, 0.10],
	&"mage_charged": [4, 2.0, 0.14],
	&"mage_burst": [3, 1.5, 0.10],
	&"mage_nova": [4, 2.5, 0.16],
	&"mage_plunge": [4, 2.0, 0.14],
	&"faucheuse_sweep": [3, 0.0, 0.0],
	&"faucheuse_crochet": [4, 1.0, 0.08],
	&"faucheuse_guillotine": [6, 2.5, 0.16],
	&"faucheuse_guillotine_chargee": [7, 3.5, 0.20],
	&"faucheuse_plongee": [6, 3.0, 0.18],
	&"faucheuse_tornade": [2, 1.0, 0.08],
	&"faucheuse_execution": [8, 3.5, 0.22],
	&"faucheuse_riposte": [7, 3.0, 0.18],
}
## Coup inconnu : léger gel, sans secousse.
const DEFAULT_HIT: Array = [2, 0.0, 0.0]
## Une secousse ne dépasse jamais ce plafond, même cumulée (lisibilité, confort).
const MAX_SHAKE := 4.0

## Héros du joueur local (posé par l'arène à chaque image) : lui seul secoue l'écran.
static var local_hero: Hero
static var _amp: float = 0.0
static var _left: float = 0.0
static var _duration: float = 0.0


## Un coup du héros a touché au moins une cible.
static func landed(hero: Hero, info: DamageInfo) -> void:
	if hero == null or info == null or info.derived or hero.replaying or hero.predicting:
		return
	var v: Array = HITS.get(info.ability_id, DEFAULT_HIT)
	if int(v[0]) > 0 and hero.art != null:
		hero.art.freeze(int(v[0]))
	if hero == local_hero:
		shake(float(v[1]), float(v[2]))


static func shake(amplitude: float, duration: float) -> void:
	amplitude *= GameSettings.effects_scale()
	if amplitude <= 0.0 or duration <= 0.0:
		return
	# La plus forte l'emporte ; une plus faible ne raccourcit pas celle en cours.
	if amplitude >= _amp * (_left / maxf(_duration, 0.0001)):
		_amp = minf(amplitude, MAX_SHAKE)
		_duration = duration
		_left = duration


## Décalage de caméra de l'image courante (à poser sur camera.offset), décroissance linéaire.
static func camera_offset(delta: float) -> Vector2:
	if _left <= 0.0:
		return Vector2.ZERO
	_left = maxf(_left - delta, 0.0)
	var k: float = _amp * (_left / _duration)
	var f: float = float(Engine.get_process_frames())
	# Bruit déterministe (pas d'aléa) : deux sinus décalés, arrondis au pixel pour rester net en pixel art.
	return Vector2(roundf(sin(f * 2.31) * k), roundf(cos(f * 1.73) * k * 0.6))


static func reset() -> void:
	_amp = 0.0
	_left = 0.0
	_duration = 0.0
