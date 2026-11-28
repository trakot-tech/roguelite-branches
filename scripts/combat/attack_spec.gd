class_name AttackSpec
extends RefCounted
## Description d'une attaque ennemie en trois temps : préparation (télégraphe), coup, récupération.
## Valeurs [T]. La préparation est la fenêtre de réaction du joueur.

var id: StringName = &""
var windup: float = 0.5
var active: float = 0.1
var recovery: float = 0.5
var damage: int = 10
var knockback: Vector2 = Vector2(140, -120)
## Nature du danger, utile aux bots et à la lecture : &"melee", &"charge", &"slam", &"volley".
var kind: StringName = &"melee"


static func make(p_id: StringName, p_kind: StringName, p_windup: float, p_active: float, p_recovery: float, p_damage: int) -> AttackSpec:
	var spec := AttackSpec.new()
	spec.id = p_id
	spec.kind = p_kind
	spec.windup = p_windup
	spec.active = p_active
	spec.recovery = p_recovery
	spec.damage = p_damage
	return spec
