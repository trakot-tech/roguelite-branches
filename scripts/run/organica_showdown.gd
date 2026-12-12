class_name OrganicaShowdown
extends RefCounted
## Combat final d'Organica et ses sorties (lot 13, 1re tranche, récit H-13) : les règles seules.
## Cahier V4 §6. Si le Ver est éveillé et encore actif quand le Cœur primordial arrive,
## le combat se joue à trois. Celui qui tombe en premier peut être absorbé par l'autre :
## - tué par l'autre boss : absorption à la fin du pas de simulation (Ver primordial ou Cœur
##   parasitaire). Si le tueur tombe lui aussi pendant ce même pas, il n'y a pas d'absorption :
##   le résultat ne dépend jamais de l'ordre dans lequel les deux morts sont annoncées ;
## - tué par les joueurs : l'autre tente une absorption pendant 3 s, que les joueurs
##   peuvent interrompre en lui infligeant assez de dégâts.
## Sorties : A si le Cœur (ou Cœur parasitaire) tombe en dernier, B si c'est le Ver
## (ou Ver primordial), C si les deux tombent sans absorption. Jamais deux sorties.

const HEART: StringName = &"coeur"
const WORM: StringName = &"ver"
const PLAYERS: StringName = &"joueurs"
const EXIT_A: StringName = &"A"
const EXIT_B: StringName = &"B"
const EXIT_C: StringName = &"C"
const WORM_PRIMORDIAL: StringName = &"ver_primordial"
const HEART_PARASITE: StringName = &"coeur_parasitaire"

## [D] Fenêtre d'absorption proposée par le plan (3 s) et dégâts pour l'interrompre.
const ABSORB_WINDOW: float = 3.0
const INTERRUPT_DAMAGE: int = 80
## Absorption (proposition du cahier) : +35 % de PV max, +20 % de dégâts, une seule fois.
const HYBRID_HP: float = 1.35
const HYBRID_DAMAGE: float = 1.20

signal absorbed(hybrid: StringName)
signal absorption_started(survivor: StringName)
signal absorption_stopped(survivor: StringName)
signal resolved(exit: StringName)

var triangular: bool = false
var heart_up: bool = true
var worm_up: bool = false
## Boss en train d'absorber l'autre (&"" sinon) et temps restant.
var absorbing: StringName = &""
var absorb_left: float = 0.0
var interrupt_damage: int = 0
## Vrai quand l'absorption vient d'un boss tué par l'autre : rien ne peut l'interrompre.
var _instant: bool = false
var hybrid: StringName = &""
var exit: StringName = &""


## Prépare le combat final. Le Ver compte s'il est éveillé (ou en combat) au moment de l'arrivée du Cœur.
static func begin(worm: OrganicaWorm) -> OrganicaShowdown:
	var showdown := OrganicaShowdown.new()
	showdown.triangular = worm != null and (worm.state == OrganicaWorm.AWAKE or worm.state == OrganicaWorm.FIGHTING)
	showdown.worm_up = showdown.triangular
	return showdown


func is_over() -> bool:
	return exit != &""


## Un boss tombe. killer : PLAYERS, ou l'autre boss. Renvoie la sortie si le combat est fini.
func fall(who: StringName, killer: StringName) -> StringName:
	if is_over() or not _is_up(who):
		return exit
	var other: StringName = WORM if who == HEART else HEART
	# Le boss qui absorbe tombe : l'absorption s'arrête avec lui.
	if absorbing == who:
		absorbing = &""
		absorption_stopped.emit(who)
	_set_up(who, false)
	if _is_up(other):
		if hybrid != &"":
			pass  # pas de seconde absorption
		elif killer == other:
			# Absorption au prochain tick (même pas de simulation) : si l'autre tombe d'ici là,
			# c'est une chute commune (sortie C), quel que soit l'ordre des annonces.
			absorbing = other
			absorb_left = 0.0
			_instant = true
		elif killer == PLAYERS:
			absorbing = other
			absorb_left = ABSORB_WINDOW
			interrupt_damage = 0
			_instant = false
			absorption_started.emit(other)
		return exit
	# Plus aucun boss debout.
	var last_heart: bool = who == HEART
	if triangular and hybrid == &"":
		_resolve(EXIT_C)
	else:
		_resolve(EXIT_A if last_heart else EXIT_B)
	return exit


## Les deux boss tombent au même pas de simulation : C, une seule fois, sans absorption.
func fall_together() -> StringName:
	if is_over() or not (heart_up and worm_up):
		return exit
	heart_up = false
	worm_up = false
	absorbing = &""
	_resolve(EXIT_C)
	return exit


## Dégâts des joueurs sur le boss qui absorbe. Renvoie vrai si l'absorption est interrompue.
func hit_absorber(amount: int) -> bool:
	if absorbing == &"" or amount <= 0 or _instant:
		return false
	interrupt_damage += amount
	if interrupt_damage < INTERRUPT_DAMAGE:
		return false
	var survivor: StringName = absorbing
	absorbing = &""
	# Absorption empêchée : plus aucune ne sera tentée, la sortie C reste possible.
	absorption_stopped.emit(survivor)
	return true


func tick(delta: float) -> void:
	if absorbing == &"" or is_over():
		return
	absorb_left -= delta
	if absorb_left <= 0.0:
		var survivor: StringName = absorbing
		absorbing = &""
		_absorb(survivor)


## Multiplicateurs (PV max, dégâts) du survivant après absorption.
static func hybrid_scale() -> Vector2:
	return Vector2(HYBRID_HP, HYBRID_DAMAGE)


## Renforce un boss qui vient d'absorber l'autre : +35 % de PV max (les PV gagnés
## s'ajoutent à ses PV actuels, ce n'est pas un soin complet) et +20 % de dégâts.
## Une seule fois par boss, même si l'absorption est annoncée deux fois (BUG-12).
static func empower(boss: Enemy, attacks: Array) -> void:
	if boss.has_meta(&"organica_absorbed"):
		return
	boss.set_meta(&"organica_absorbed", true)
	var added: int = int(round(boss.health.max_hp * (HYBRID_HP - 1.0)))
	boss.health.max_hp += added
	boss.health.hp = mini(boss.health.max_hp, boss.health.hp + added)
	for spec: Variant in attacks:
		if spec is AttackSpec:
			spec.damage = int(round(spec.damage * HYBRID_DAMAGE))


func _absorb(survivor: StringName) -> void:
	if hybrid != &"":
		return
	hybrid = WORM_PRIMORDIAL if survivor == WORM else HEART_PARASITE
	absorbed.emit(hybrid)


func _resolve(value: StringName) -> void:
	if exit != &"":
		return
	exit = value
	resolved.emit(value)


func _is_up(who: StringName) -> bool:
	return heart_up if who == HEART else (worm_up if who == WORM else false)


func _set_up(who: StringName, value: bool) -> void:
	if who == HEART:
		heart_up = value
	elif who == WORM:
		worm_up = value
