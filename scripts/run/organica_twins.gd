class_name OrganicaTwins
extends RefCounted
## Chambre des Jumeaux (lot 16, 1re tranche, récit H-15) : les règles seules.
## Cahier V4 §8. Zone bonus des parties à 2 : jamais en solo, dans 30 % des parties à 2.
## 3 à 5 salles : des épreuves à faire ensemble, puis les Frères de Chair.
## Les Frères doivent tomber presque en même temps : sinon le frère tombé se relève.
## La Chambre ne touche ni aux cœurs ni aux sorties A, B, C, et ne donne rien d'indispensable.
## Si un joueur se déconnecte, une sortie de secours ramène l'autre dans Organica.

const CHANCE: float = 0.30
const SALT: int = 0x7A15
const TRIALS: Array[StringName] = [
	&"leviers_simultanes", &"valves_maintenues", &"courants_coordonnes",
	&"defense_croisee", &"pulsation_rythmique",
]
## [D] Deux leviers comptent comme « en même temps » s'ils sont tirés à moins de 0,5 s d'écart.
const LEVER_WINDOW: float = 0.5
## Intervalle proposé par le plan : le second frère doit tomber dans les 5 s.
const BROTHER_WINDOW: float = 5.0
## [D] Le frère relevé revient avec la moitié de ses PV.
const REVIVE_SHARE: float = 0.5
const MELEE: StringName = &"frere_melee"
const RANGED: StringName = &"frere_distance"

signal brother_revived(which: StringName)
signal brothers_defeated
signal emergency_exit_opened

var room_count: int = 3
## Épreuves des salles avant celle des Frères, sans doublon.
var trials: Array[StringName] = []
var cleared_trials: int = 0
## Frère tombé en attente de l'autre, et temps restant (sinon &"").
var fallen: StringName = &""
var fallen_left: float = 0.0
var defeated: bool = false
var closed: bool = false
## Vrai une fois les coffres donnés : il n'y en a jamais d'autres (BUG-14).
var chests_given: bool = false


## Présente seulement à 2 joueurs, environ une partie sur trois.
static func is_present(run_seed: int, players: int) -> bool:
	if players != 2:
		return false
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed ^ SALT
	return rng.randf() < CHANCE


## Prépare la Chambre d'une partie à 2 ; null si elle n'est pas présente.
static func create(run_seed: int, players: int) -> OrganicaTwins:
	if not is_present(run_seed, players):
		return null
	var rng := RandomNumberGenerator.new()
	rng.seed = (run_seed ^ SALT) + 1
	var chamber := OrganicaTwins.new()
	chamber.room_count = rng.randi_range(3, 5)
	var pool: Array[StringName] = TRIALS.duplicate()
	for index: int in range(chamber.room_count - 1):
		chamber.trials.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	return chamber


## Deux actions de joueurs différents comptent ensemble si elles sont assez proches dans le temps.
static func together(time_a: float, time_b: float, slot_a: int, slot_b: int) -> bool:
	return slot_a != slot_b and absf(time_a - time_b) <= LEVER_WINDOW


func clear_trial() -> bool:
	if closed or cleared_trials >= trials.size():
		return false
	cleared_trials += 1
	return true


## Les Frères ne se battent qu'une fois toutes les épreuves réussies.
func brothers_open() -> bool:
	return not closed and cleared_trials == trials.size()


## Un frère tombe. Renvoie vrai si les deux sont vaincus.
func brother_falls(which: StringName) -> bool:
	if closed or defeated or not brothers_open() or not (which == MELEE or which == RANGED):
		return false
	if fallen == &"":
		fallen = which
		fallen_left = BROTHER_WINDOW
		return false
	if fallen == which:
		return false
	defeated = true
	fallen = &""
	brothers_defeated.emit()
	return true


## Le temps passe : si l'autre frère n'est pas tombé à temps, le premier se relève.
func tick(delta: float) -> void:
	if fallen == &"" or defeated or closed:
		return
	fallen_left -= delta
	if fallen_left <= 0.0:
		var which: StringName = fallen
		fallen = &""
		brother_revived.emit(which)


## Un joueur se déconnecte : la Chambre se ferme et une sortie de secours s'ouvre pour l'autre.
func partner_lost() -> bool:
	if closed:
		return false
	closed = true
	fallen = &""
	emergency_exit_opened.emit()
	return true


## Coffres en plus : butin ordinaire seulement (aucune relique d'Organica, aucun cœur).
## Lecture seule : pour les donner, passer par claim_chests().
func reward_chests() -> int:
	return 2 if defeated else 0


## Donne les coffres une seule fois. Renvoie leur nombre (0 s'ils sont déjà donnés ou pas mérités).
func claim_chests() -> int:
	if chests_given or not defeated:
		return 0
	chests_given = true
	return 2
