class_name Scarabee
extends Beast
## Scarabée cuirassé (palier anomalies) : carapace de face (dégâts fortement réduits, sauf coup qui brise la garde),
## abdomen vulnérable de dos. Il se retourne lentement. Coup de corne annoncé.
## Contre-jeu : le contourner (saut, téléportation) ou briser la garde (coup lourd).

const FRONT_MULT: float = 0.2
const BACK_MULT: float = 1.5
const TURN_DELAY: float = 0.9

var horn := AttackSpec.make(&"scarabee_corne", &"melee", 0.6, 0.12, 0.6, 12)
var _turn_clock: float = 0.0


func _setup_species() -> void:
	species = &"scarabee"
	max_hp = 70
	move_speed = 38.0
	poise = 40
	body_size = Vector2(24, 16)
	body_color = Color(0.2, 0.32, 0.25)
	horn.knockback = Vector2(170, -110)
	detect_range = 180.0
	attack_rest = 0.8


func attacks() -> Array[AttackSpec]:
	return [horn]


## Lenteur à se retourner : le côté visé ne change qu'après TURN_DELAY.
func _think(delta: float) -> void:
	var before: int = facing
	super(delta)
	if facing != before:
		_turn_clock += delta
		if _turn_clock < TURN_DELAY:
			facing = before
		else:
			_turn_clock = 0.0
	else:
		_turn_clock = 0.0


func _pick_attack(d: Vector2) -> AttackSpec:
	return horn if absf(d.x) <= 34.0 and signf(d.x) == float(facing) else null


func _preferred_distance() -> float:
	return 24.0


func receive_hit(info: DamageInfo, source: Node) -> bool:
	var from_x: float = global_position.x
	if source is Node2D:
		from_x = (source as Node2D).global_position.x
	if info.source_slot > 0 and absf(from_x - global_position.x) > 1.0:
		var front: bool = signf(from_x - global_position.x) == float(facing)
		var scaled := info.copy()
		if front and info.tag != SabreurKit.GUARD_BREAK:
			scaled.amount = maxi(1, roundi(info.amount * armor_mult(info, FRONT_MULT)))
		elif not front:
			scaled.amount = roundi(info.amount * BACK_MULT)
		info = scaled
	return super(info, source)


func _active_process(_delta: float) -> void:
	hit_heroes_in(front_rect(Vector2(30, 16)))


func telegraph_rects() -> Array[Rect2]:
	return [front_rect(Vector2(30, 16))] if current == horn else []


func _draw_species(col: Color) -> void:
	var f: float = float(facing)
	draw_circle(Vector2(-f * 3, -8), 9.0, col)  # carapace
	draw_arc(Vector2(-f * 3, -8), 9.0, PI, TAU, 10, col.lightened(0.35), 2.0)
	draw_circle(Vector2(-f * 10, -6), 4.0, Color(0.75, 0.55, 0.35))  # abdomen vulnérable
	draw_rect(Rect2(f * 5 - (0.0 if f > 0 else 6.0), -11, 6, 7), col.darkened(0.2))  # tête
	draw_line(Vector2(f * 10, -10), Vector2(f * 15, -16), Color(0.85, 0.85, 0.7), 2.0)  # corne
	for x: float in [-8.0, -2.0, 4.0]:
		draw_line(Vector2(x, -2), Vector2(x - 2, 0), col.darkened(0.4), 1.0)
