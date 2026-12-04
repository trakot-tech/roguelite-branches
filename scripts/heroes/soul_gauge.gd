class_name SoulGauge
extends RefCounted
## V3.2 — Jauge d'âmes de la Faucheuse (cahier V3 §4).
## 0 au départ de chaque expédition, gardée d'un secteur à l'autre, bornée à 0–100.
## Éveil automatique à 100, gardé tant que la jauge reste AU-DESSUS de 75 ; sortie à 75 ou moins ;
## il ne revient qu'en remontant à 100.

enum Stage { ORIGINELLE, HANTEE, MAUDITE, EVEILLEE }

const MAX: float = 100.0
const AWAKE_KEEP: float = 75.0  # Éveil gardé strictement au-dessus

# Gains (cahier, valeurs B).
const GAIN_NORMAL: float = 5.0
const GAIN_ELEMENT: float = 8.0
const GAIN_ELITE: float = 15.0
const GAIN_MINIBOSS: float = 30.0
const GAIN_BOSS: float = 50.0
const GAIN_PERFECT_DODGE: float = 2.0
const GAIN_BOSS_HIT: float = 1.0
const BOSS_HIT_COOLDOWN: float = 1.0  # +1 au plus une fois par seconde

# Pertes quand la Faucheuse est touchée. Catégorie d'après la part de ses PV max perdue (choix V3.2, voir DECISIONS_V3).
const LOSS_LIGHT: float = 10.0
const LOSS_HEAVY: float = 20.0
const LOSS_MAJOR: float = 30.0
const HEAVY_SHARE: float = 0.10  # au-delà de 10 % des PV max : coup lourd
const MAJOR_SHARE: float = 0.20  # au-delà de 20 % : coup majeur

## Bonus par état, relatifs à la base de la Faucheuse : dégâts, vitesse d'attaque, déplacement, portée.
const BONUS: Array[Dictionary] = [
	{"damage": 0.0, "speed": 0.0, "move": 0.0, "reach": 0.0},
	{"damage": 0.05, "speed": 0.05, "move": 0.03, "reach": 0.05},
	{"damage": 0.15, "speed": 0.10, "move": 0.07, "reach": 0.10},
	{"damage": 0.30, "speed": 0.20, "move": 0.15, "reach": 0.25},
]

var value: float = 0.0
var awakened: bool = false
var _boss_hit_cd: float = 0.0


func reset() -> void:
	value = 0.0
	awakened = false
	_boss_hit_cd = 0.0


func add(amount: float) -> void:
	if amount <= 0.0:
		return
	value = minf(MAX, value + amount)
	if value >= MAX:
		awakened = true


func lose(amount: float) -> void:
	if amount <= 0.0:
		return
	value = maxf(0.0, value - amount)
	if value <= AWAKE_KEEP:
		awakened = false


## Perte d'après les dégâts reçus (montant réellement retiré des PV).
func lose_for_damage(amount: int, max_hp: int, mult: float = 1.0) -> float:
	if amount <= 0:
		return 0.0
	var share: float = float(amount) / float(maxi(1, max_hp))
	var loss: float = LOSS_LIGHT
	if share > MAJOR_SHARE:
		loss = LOSS_MAJOR
	elif share > HEAVY_SHARE:
		loss = LOSS_HEAVY
	loss *= mult  # V3.4 : Âme résistante (-25 %)
	lose(loss)
	return loss


## +1 par coup porté à un chef, au plus une fois par seconde.
func boss_hit() -> bool:
	if _boss_hit_cd > 0.0:
		return false
	_boss_hit_cd = BOSS_HIT_COOLDOWN
	add(GAIN_BOSS_HIT)
	return true


func tick(delta: float) -> void:
	_boss_hit_cd = maxf(0.0, _boss_hit_cd - delta)


func stage() -> Stage:
	if awakened:
		return Stage.EVEILLEE
	if value >= 50.0:
		return Stage.MAUDITE
	if value >= 25.0:
		return Stage.HANTEE
	return Stage.ORIGINELLE


func bonus(key: String) -> float:
	return float(BONUS[stage()][key])


static func stage_label(s: Stage) -> String:
	return ["Originelle", "Hantée", "Maudite", "Éveillée"][s]


## Gain pour l'élimination d'un ennemi (le dernier à l'avoir frappé l'emporte : une seule attribution).
static func kill_gain(e: Enemy) -> float:
	if e is TierBoss or e is BossDraft:
		return GAIN_BOSS
	if e is Beast:
		var b := e as Beast
		if Bestiary.MINIBOSSES.has(b.species):
			return GAIN_MINIBOSS
		if b.variant == Beast.Variant.ELITE:
			return GAIN_ELITE
		if b.variant != Beast.Variant.NORMAL:
			return GAIN_ELEMENT
	return GAIN_NORMAL


func snapshot() -> Array:
	return [value, awakened, _boss_hit_cd]


func restore(s: Array) -> void:
	if s.size() < 2:
		return
	value = clampf(float(s[0]), 0.0, MAX)
	awakened = bool(s[1])
	if s.size() > 2:
		_boss_hit_cd = float(s[2])
