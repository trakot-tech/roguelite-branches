class_name Health
extends Node
## Points de vie + invulnérabilité temporaire (i-frames d'esquive).

signal damaged(info: DamageInfo, remaining_hp: int)
signal died

@export var max_hp: int = 100
## Si false, le propriétaire appelle tick() dans son propre pas de simulation (ordre maîtrisé,
## compatible avec une simulation pilotée par l'hôte).
@export var auto_tick: bool = true

var hp: int = 0
var invulnerable_time: float = 0.0
## Plancher des PV : un coup ne peut pas descendre plus bas (0 = aucun plancher).
## Sert au Ver d'Organica : un combat intermédiaire s'arrête à son seuil, sans mort.
var floor_hp: int = 0


func _ready() -> void:
	reset()


func reset() -> void:
	hp = max_hp
	invulnerable_time = 0.0


func _physics_process(delta: float) -> void:
	if auto_tick:
		tick(delta)


func tick(delta: float) -> void:
	invulnerable_time = maxf(invulnerable_time - delta, 0.0)


func is_invulnerable() -> bool:
	return invulnerable_time > 0.0


func is_dead() -> bool:
	return hp <= 0


func grant_invulnerability(duration: float) -> void:
	invulnerable_time = maxf(invulnerable_time, duration)


## Retourne true si le coup a été appliqué.
func apply_damage(info: DamageInfo) -> bool:
	if is_dead() or is_invulnerable() or info.amount <= 0:
		return false
	hp = maxi(hp - info.amount, mini(floor_hp, hp))
	damaged.emit(info, hp)
	if hp == 0:
		died.emit()
	return true
