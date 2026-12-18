class_name Juice
extends RefCounted
## Retour d'impact (« juice ») des coups des héros : gel de la pose de l'attaquant et secousse d'écran.
## Purement visuel : ni la physique, ni les dégâts, ni l'état réseau ne changent (pas d'Engine.time_scale).
## La secousse ne concerne que la caméra du joueur local et suit le réglage « Secousses et flashs ».
## Valeurs : tableau de GPT de Bobby (CB-20261218-09, 18/12) tiré des animatiques validées. Les secousses ne marquent
## que les accents (ex. CCCC du Sabreur : 4e et 7e contacts seulement), jamais chaque frappe. Gel de la cible, recul
## visuel, éclats au point de contact et sons du tableau : pas encore faits.

## clé -> [code réseau STABLE (ne jamais renuméroter, ajouter à la suite), gel de l'attaquant en images à 60 i/s,
##         amplitude de secousse en px internes, durée de secousse en images, axe (0 libre, 1 horizontal, 2 vertical)]
## Clé : DamageInfo.juice (contact précis d'un combo) sinon DamageInfo.ability_id.
const HITS: Dictionary = {
	# Sabreur. CCCC : 7 contacts 1+1+2+3 ; C3b ferme le X, C4c finit. CTT : T1 envol, T2 plantage. CCCT : croissant.
	&"sabreur_slash": [1, 0, 0.0, 0, 0],
	&"sab_c3b": [2, 1, 2.0, 4, 1],
	&"sab_c4c": [3, 3, 3.0, 6, 1],
	&"sabreur_combo_launch": [4, 1, 2.0, 4, 2],
	&"sabreur_combo_slam": [5, 2, 3.0, 6, 2],
	&"sabreur_crescent": [6, 0, 1.0, 4, 1],
	&"sabreur_heavy": [7, 2, 2.0, 4, 1],
	&"sabreur_charged": [8, 2, 2.0, 5, 1],
	&"sabreur_upcut": [9, 1, 2.0, 4, 2],
	&"sabreur_plunge": [10, 2, 2.0, 5, 2],
	&"sabreur_wave": [11, 0, 1.0, 4, 1],
	&"sabreur_riposte": [12, 3, 3.0, 6, 1],
	&"sabreur_precision": [13, 2, 2.0, 4, 1],
	# Mage : tirs dissociés, le lanceur n'est jamais figé ; seuls les derniers tirs secouent un peu.
	&"mage_bolt": [14, 0, 0.0, 0, 0],
	&"mage_c3b": [15, 0, 0.6, 3, 1],
	&"mage_c4a": [16, 0, 0.8, 3, 1],
	&"mage_c4b": [17, 0, 1.5, 5, 1],
	&"mage_nova": [18, 0, 1.7, 6, 2],
	&"mage_heavy": [19, 0, 1.8, 6, 1],
	&"mage_charged": [20, 0, 1.8, 6, 1],
	&"mage_burst": [21, 0, 1.0, 4, 0],
	&"mage_plunge": [22, 0, 1.5, 5, 2],
	# Faucheuse. CCCC (et début de CCCT) : 4 coups de faux ; CTT : guillotine puis balayage rasant ; CCCT : faux lancée.
	&"fau_c1": [23, 1, 1.0, 3, 0],
	&"fau_c2": [24, 1, 1.0, 3, 0],
	&"fau_c3": [25, 1, 2.0, 3, 0],
	&"fau_c4": [26, 2, 2.0, 4, 0],
	&"faucheuse_moisson": [27, 1, 1.0, 3, 1],
	&"faucheuse_guillotine": [28, 1, 2.0, 4, 2],
	&"fau_ctt2": [29, 2, 3.0, 6, 1],
	&"faucheuse_rappel": [30, 0, 3.0, 5, 1],
	&"faucheuse_guillotine_chargee": [31, 2, 3.0, 6, 1],
	&"faucheuse_plongee": [32, 2, 3.0, 6, 2],
	&"faucheuse_crochet": [33, 1, 1.0, 3, 1],
	&"faucheuse_tornade": [34, 0, 1.0, 3, 0],
	&"faucheuse_execution": [35, 3, 3.0, 6, 0],
	&"faucheuse_riposte": [36, 3, 3.0, 6, 1],
}
## Coup inconnu : aucun gel ni secousse.
const DEFAULT_HIT: Array = [0, 0, 0.0, 0, 0]
## Une secousse ne dépasse jamais ce plafond, même cumulée (lisibilité, confort).
const MAX_SHAKE := 3.0
## Fenêtre (images physiques) où l'impact le plus fort l'emporte pour l'invité (plus longue que l'écart des instantanés).
const NET_WINDOW_FRAMES := 6

## Recette : nombre de retours de frappe rejoués chez l'invité (aucun effet de jeu).
static var replays: int = 0
## Héros du joueur local (posé par l'arène à chaque image) : lui seul secoue l'écran.
static var local_hero: Hero
static var _amp: float = 0.0
static var _left: float = 0.0
static var _duration: float = 0.0
static var _axis: int = 0


## Un coup du héros a touché au moins une cible.
static func landed(hero: Hero, info: DamageInfo) -> void:
	if hero == null or info == null or info.derived or hero.replaying or hero.predicting or hero.predicted:
		return
	var v: Array = HITS.get(info.juice if info.juice != &"" else info.ability_id, DEFAULT_HIT)
	if int(v[1]) <= 0 and float(v[2]) <= 0.0:
		return  # contact sans accent : rien à jouer ni à transmettre
	hero.juice_count += 1
	# Plusieurs impacts entre deux instantanés : l'invité reçoit le plus marquant de la fenêtre, pas le dernier.
	var now: int = Engine.get_physics_frames()
	if hero.juice_sent or now - hero.juice_frame > NET_WINDOW_FRAMES or _weight(v) >= _weight(_entry(hero.juice_last)):
		hero.juice_last = int(v[0])
		hero.juice_frame = now
		hero.juice_sent = false
	_apply(hero, v)


## Invité : l'hôte signale qu'un coup de `hero` a touché (code stable de HITS, 0 : coup sans valeur propre).
static func replay(hero: Hero, code: int) -> void:
	if hero != null:
		replays += 1
		_apply(hero, _entry(code))


static func _entry(code: int) -> Array:
	if code > 0:
		for v: Array in HITS.values():
			if int(v[0]) == code:
				return v
	return DEFAULT_HIT


static func _weight(v: Array) -> float:
	return float(v[2]) * float(v[3]) + float(v[1]) * 0.01


static func _apply(hero: Hero, v: Array) -> void:
	if int(v[1]) > 0 and hero.art != null:
		hero.art.freeze(int(v[1]))
	if hero == local_hero:
		shake(float(v[2]), float(v[3]) / 60.0, int(v[4]))


static func shake(amplitude: float, duration: float, axis: int = 0) -> void:
	amplitude *= GameSettings.effects_scale()
	if amplitude <= 0.0 or duration <= 0.0:
		return
	# Empilement court : le maximum l'emporte (jamais la somme) ; une plus faible ne raccourcit pas celle en cours.
	if amplitude >= _current():
		_amp = minf(amplitude, MAX_SHAKE)
		_duration = duration
		_left = duration
		_axis = axis


## Secousse pour un événement du monde (mort, phase de chef) : seulement si le héros local est assez près pour le voir.
static func nearby_shake(at: Vector2, amplitude: float, duration: float, reach: float = 260.0) -> void:
	if not is_instance_valid(local_hero) or local_hero.global_position.distance_to(at) > reach:
		return
	shake(amplitude, duration)


static func _current() -> float:
	if _left <= 0.0:
		return 0.0
	var k: float = _left / _duration
	return _amp * k * k


## Décalage de caméra de l'image courante (à poser sur camera.offset), décroissance quadratique (1 - t)².
static func camera_offset(delta: float) -> Vector2:
	if _left <= 0.0:
		return Vector2.ZERO
	var k: float = _current()
	_left = maxf(_left - delta, 0.0)
	var f: float = float(Engine.get_process_frames())
	# Bruit déterministe (pas d'aléa), arrondi au pixel pour rester net en pixel art ; axe préférentiel du coup.
	var x: float = sin(f * 2.31) * k
	var y: float = cos(f * 1.73) * k
	match _axis:
		1:
			y *= 0.35
		2:
			x *= 0.35
	return Vector2(roundf(x), roundf(y))


static func reset() -> void:
	_axis = 0
	_amp = 0.0
	_left = 0.0
	_duration = 0.0
