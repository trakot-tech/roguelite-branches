class_name OrganicaLeech
extends OrganicaBeast
## Sangsue abyssale : chaque coup qui touche la soigne de la moitié des dégâts.
## Originel : morsure au contact. Muté : drain à distance (trait annoncé).
## Abomination : drain de zone autour d'elle.

const DRAIN_SHARE: float = 0.5
const BEAM_LENGTH: float = 120.0
const BEAM_HEIGHT: float = 8.0
const ZONE_RADIUS: float = 56.0

var bite := AttackSpec.make(&"sangsue_morsure", &"melee", 0.4, 0.1, 0.5, 7)
var beam := AttackSpec.make(&"sangsue_trait", &"volley", 0.8, 0.2, 0.8, 6)
var pool := AttackSpec.make(&"sangsue_zone", &"slam", 1.0, 0.2, 0.9, 6)
## Vie déjà drainée (déclencheur de mutation de l'espèce).
var drained: int = 0


func _setup_species() -> void:
	species = &"sangsue"
	max_hp = 40
	move_speed = 70.0
	poise = 12
	body_size = Vector2(20, 10)
	body_color = Color("#30151e")
	detect_range = 220.0
	attack_rest = 0.9


func attacks() -> Array[AttackSpec]:
	return [bite, beam, pool]


func _pick_attack(d: Vector2) -> AttackSpec:
	if absf(d.y) > 28.0:
		return null
	if stage >= OrganicaBestiary.ABOMINATION and absf(d.x) <= ZONE_RADIUS:
		return pool
	if absf(d.x) <= 24.0:
		return bite
	if stage >= OrganicaBestiary.MUTE and absf(d.x) <= BEAM_LENGTH:
		return beam
	return null


func zone_for(spec: AttackSpec) -> Rect2:
	if spec == bite:
		return front_rect(Vector2(18, 10))
	if spec == beam:
		var x0: float = global_position.x if facing > 0 else global_position.x - BEAM_LENGTH
		return Rect2(x0, global_position.y - body_size.y / 2.0 - BEAM_HEIGHT / 2.0, BEAM_LENGTH, BEAM_HEIGHT)
	if spec == pool:
		return Rect2(global_position.x - ZONE_RADIUS, global_position.y - 20.0, ZONE_RADIUS * 2.0, 20.0)
	return Rect2()


func _active_process(_delta: float) -> void:
	if current == null:
		return
	var hits: int = hit_heroes_in(zone_for(current))
	drain(hits * roundi(current.damage * damage_mult))


## Se soigne de la moitié des dégâts infligés. Renvoie les PV rendus.
func drain(dealt: int) -> int:
	if dealt <= 0 or not is_alive():
		return 0
	var before: int = health.hp
	health.hp = mini(health.max_hp, health.hp + maxi(1, roundi(dealt * DRAIN_SHARE)))
	drained += dealt
	act()
	return health.hp - before


func telegraph_rects() -> Array[Rect2]:
	if current != null:
		return [zone_for(current)]
	return []


func _draw_species(col: Color) -> void:
	var half: float = body_size.x / 2.0
	draw_rect(Rect2(-half, -body_size.y, body_size.x, body_size.y), col)
	draw_circle(Vector2(facing * half, -body_size.y / 2.0), 4.0, Color("#a13c49"))
	_draw_pilot_live_cue()


func _draw_pilot_live_cue() -> void:
	var half: float = body_size.x / 2.0
	if stage >= OrganicaBestiary.ABOMINATION:
		draw_arc(Vector2(0, -body_size.y / 2.0), half + 4.0, 0.0, TAU, 16, Color("#d26b70"), 1.0)
