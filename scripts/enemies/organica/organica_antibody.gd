class_name OrganicaAntibody
extends OrganicaBeast
## Anticorps, très mobile. Originel : chasse et frappe au contact.
## Muté : bouclier qui bloque le premier coup reçu, puis se recharge en 4 s.
## Abomination : enchaîne 2 frappes, chacune annoncée.

const SHIELD_RELOAD: float = 4.0
const STRIKE_SIZE := Vector2(20, 14)

var strike := AttackSpec.make(&"anticorps_frappe", &"melee", 0.35, 0.1, 0.4, 7)
var shield_up: bool = false
var _shield_wait: float = 0.0
var _combo_left: int = 0


func _setup_species() -> void:
	species = &"anticorps"
	max_hp = 32
	move_speed = 140.0
	poise = 10
	body_size = Vector2(14, 16)
	body_color = Color("#e6d9bd")
	detect_range = 280.0
	attack_rest = 0.7


func _ready() -> void:
	super()
	shield_up = stage >= OrganicaBestiary.MUTE


func attacks() -> Array[AttackSpec]:
	return [strike]


func _pick_attack(d: Vector2) -> AttackSpec:
	if absf(d.x) <= 22.0 and absf(d.y) < 24.0:
		return strike
	return null


func _think(delta: float) -> void:
	tick_shield(delta)
	super(delta)


func tick_shield(delta: float) -> void:
	if stage < OrganicaBestiary.MUTE or shield_up:
		return
	_shield_wait = maxf(_shield_wait - delta, 0.0)
	if _shield_wait <= 0.0:
		shield_up = true


## Le bouclier absorbe un coup entier, puis tombe pour 4 s.
func receive_hit(info: DamageInfo, source: Node) -> bool:
	if shield_up and is_alive() and info != null and info.amount > 0:
		shield_up = false
		_shield_wait = SHIELD_RELOAD
		return false
	return super(info, source)


func _on_windup_start(spec: AttackSpec) -> void:
	if spec == strike and _combo_left == 0:
		_combo_left = 2 if stage >= OrganicaBestiary.ABOMINATION else 1


## En Abomination, la 2e frappe repart aussitôt, avec sa propre annonce.
func _on_attack_finished() -> void:
	_combo_left = maxi(_combo_left - 1, 0)
	if _combo_left > 0 and is_alive():
		start_attack(strike)
		return
	super()


func _on_staggered() -> void:
	_combo_left = 0
	super()


func combo_left() -> int:
	return _combo_left


func _active_process(_delta: float) -> void:
	if current == strike:
		if hit_heroes_in(front_rect(STRIKE_SIZE)) > 0:
			act()


func telegraph_rects() -> Array[Rect2]:
	if current == strike:
		return [front_rect(STRIKE_SIZE)]
	return []


func _draw_species(col: Color) -> void:
	var half: float = body_size.x / 2.0
	draw_colored_polygon(PackedVector2Array([Vector2(0, -body_size.y), Vector2(half, -body_size.y / 2.0),
		Vector2(0, 0), Vector2(-half, -body_size.y / 2.0)]), col)
	_draw_pilot_live_cue()


func _draw_pilot_live_cue() -> void:
	var half: float = body_size.x / 2.0
	if shield_up:
		draw_arc(Vector2(0, -body_size.y / 2.0), half + 4.0, 0.0, TAU, 16, Color("#c3b5f5"), 1.5)
