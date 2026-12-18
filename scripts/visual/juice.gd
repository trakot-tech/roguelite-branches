class_name Juice
extends RefCounted
## Retour d'impact (« juice ») des coups des héros : gel de la pose de l'attaquant et secousse d'écran.
## Purement visuel : ni la physique, ni les dégâts, ni l'état réseau ne changent (pas d'Engine.time_scale).
## La secousse ne concerne que la caméra du joueur local et suit le réglage « Secousses et flashs ».
## Valeurs provisoires du 18/12 (retour du joueur : « il manque les effets et le juice ») ; à caler sur le tableau
## de GPT de Bobby (CB-20261218-09).

## ability_id -> [code réseau STABLE (ne jamais renuméroter, ajouter à la suite), images de gel à 60 i/s,
##                amplitude de secousse en px internes, durée de secousse en s]
const HITS: Dictionary = {
	&"sabreur_slash": [1, 2, 0.0, 0.0],
	&"sabreur_heavy": [2, 5, 2.0, 0.14],
	&"sabreur_charged": [3, 6, 3.0, 0.18],
	&"sabreur_combo_launch": [4, 4, 1.5, 0.10],
	&"sabreur_combo_slam": [5, 6, 3.0, 0.18],
	&"sabreur_upcut": [6, 4, 1.5, 0.10],
	&"sabreur_plunge": [7, 5, 2.5, 0.16],
	&"sabreur_crescent": [8, 3, 1.5, 0.10],
	&"sabreur_wave": [9, 3, 1.5, 0.10],
	&"sabreur_riposte": [10, 7, 3.0, 0.18],
	&"sabreur_precision": [11, 5, 2.0, 0.12],
	&"mage_bolt": [12, 1, 0.0, 0.0],
	&"mage_heavy": [13, 3, 1.5, 0.10],
	&"mage_charged": [14, 4, 2.0, 0.14],
	&"mage_burst": [15, 3, 1.5, 0.10],
	&"mage_nova": [16, 4, 2.5, 0.16],
	&"mage_plunge": [17, 4, 2.0, 0.14],
	&"faucheuse_sweep": [18, 3, 0.0, 0.0],
	&"faucheuse_crochet": [19, 4, 1.0, 0.08],
	&"faucheuse_guillotine": [20, 6, 2.5, 0.16],
	&"faucheuse_guillotine_chargee": [21, 7, 3.5, 0.20],
	&"faucheuse_plongee": [22, 6, 3.0, 0.18],
	&"faucheuse_tornade": [23, 2, 1.0, 0.08],
	&"faucheuse_execution": [24, 8, 3.5, 0.22],
	&"faucheuse_riposte": [25, 7, 3.0, 0.18],
}
## Coup inconnu : léger gel, sans secousse.
const DEFAULT_HIT: Array = [0, 2, 0.0, 0.0]
## Une secousse ne dépasse jamais ce plafond, même cumulée (lisibilité, confort).
const MAX_SHAKE := 4.0
## Fenêtre (images physiques) où l'impact le plus fort l'emporte pour l'invité (plus longue que l'écart des instantanés).
const NET_WINDOW_FRAMES := 6

## Héros du joueur local (posé par l'arène à chaque image) : lui seul secoue l'écran.
static var local_hero: Hero
static var _amp: float = 0.0
static var _left: float = 0.0
static var _duration: float = 0.0


## Un coup du héros a touché au moins une cible.
static func landed(hero: Hero, info: DamageInfo) -> void:
	if hero == null or info == null or info.derived or hero.replaying or hero.predicting or hero.predicted:
		return
	var v: Array = HITS.get(info.ability_id, DEFAULT_HIT)
	hero.juice_count += 1
	# Plusieurs impacts entre deux instantanés : l'invité reçoit le plus marquant de la fenêtre, pas le dernier.
	var now: int = Engine.get_physics_frames()
	if now - hero.juice_frame > NET_WINDOW_FRAMES or _weight(v) >= _weight(_entry(hero.juice_last)):
		hero.juice_last = int(v[0])
		hero.juice_frame = now
	_apply(hero, v)


## Invité : l'hôte signale qu'un coup de `hero` a touché (code stable de HITS, 0 : coup sans valeur propre).
static func replay(hero: Hero, code: int) -> void:
	if hero != null:
		_apply(hero, _entry(code))


static func _entry(code: int) -> Array:
	if code > 0:
		for v: Array in HITS.values():
			if int(v[0]) == code:
				return v
	return DEFAULT_HIT


static func _weight(v: Array) -> float:
	return float(v[2]) * float(v[3]) + float(v[1]) * 0.001


static func _apply(hero: Hero, v: Array) -> void:
	if int(v[1]) > 0 and hero.art != null:
		hero.art.freeze(int(v[1]))
	if hero == local_hero:
		shake(float(v[2]), float(v[3]))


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
