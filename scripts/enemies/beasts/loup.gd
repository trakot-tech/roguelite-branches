class_name Loup
extends Beast
## Loup sauvage (palier nature) : chasse en meute, contourne (se place du côté libre), bond annoncé.
## Contre-jeu : esquiver le bond puis punir à l'atterrissage ; la morsure est courte.

const LEAP_TIME: float = 0.45
const LEAP_MIN: float = 60.0
const LEAP_MAX: float = 150.0

var bite := AttackSpec.make(&"loup_morsure", &"melee", 0.35, 0.1, 0.45, 8)
var leap := AttackSpec.make(&"loup_bond", &"charge", 0.55, LEAP_TIME, 0.55, 11)


func _setup_species() -> void:
	species = &"loup"
	max_hp = 40
	move_speed = 125.0
	poise = 14
	body_size = Vector2(24, 14)
	body_color = Color(0.55, 0.55, 0.58)
	bite.knockback = Vector2(130, -90)
	leap.knockback = Vector2(170, -120)
	detect_range = 230.0
	attack_rest = 0.7


func attacks() -> Array[AttackSpec]:
	return [bite, leap]


func _pick_attack(d: Vector2) -> AttackSpec:
	return _attack_spec_facing(d, facing)


func _pressure_spec_at(d: Vector2) -> AttackSpec:
	return _attack_spec_facing(d, 1 if d.x > 0.0 else -1)


func _attack_spec_facing(d: Vector2, dir: int) -> AttackSpec:
	if absf(d.x) <= 28.0:
		return bite
	if absf(d.x) >= LEAP_MIN and absf(d.x) <= LEAP_MAX and absf(d.y) < 30.0 and free_run(dir, absf(d.x)) >= absf(d.x) - 4.0:
		return leap
	return null


## Meute : si un autre loup tient déjà un côté du héros, celui-ci prend l'autre (contournement).
func _preferred_distance() -> float:
	return 40.0 if _rest > 0.0 else 24.0


## P04 · M06 [T] : en file, 76 px si le bond est possible, sinon 40 (jamais 52 : ni morsure ni bond).
## Le choix ne change qu'après 20 images dans le nouvel état (pas d'oscillation).
var _pinch_leap: bool = true
var _pinch_leap_frames: int = 0


func _pinch_distance() -> float:
	var room: bool = target != null and free_run(1 if target.global_position.x >= global_position.x else -1, 80.0) >= 76.0
	_pinch_leap_frames = _pinch_leap_frames + 1 if room != _pinch_leap else 0
	if _pinch_leap_frames >= 20:
		_pinch_leap = room
		_pinch_leap_frames = 0
	return 76.0 if _pinch_leap else 40.0


func _pinch_reach() -> float:
	return 28.0


func _on_windup_start(spec: AttackSpec) -> void:
	if spec == leap and target != null:
		aim_point = Vector2(target.global_position.x, global_position.y)


func _on_active_start(spec: AttackSpec) -> void:
	if spec == leap:
		velocity = Vector2((aim_point.x - global_position.x) / LEAP_TIME, -190.0)


func _active_process(_delta: float) -> void:
	if current == bite:
		hit_heroes_in(front_rect(Vector2(22, 14)))
	elif current == leap:
		hit_heroes_in(body_hit_rect(3.0))


func telegraph_rects() -> Array[Rect2]:
	if current == bite:
		return [front_rect(Vector2(22, 14))]
	if current == leap:
		var x0: float = minf(global_position.x, aim_point.x) - 14.0
		return [Rect2(x0, global_position.y - 26.0, absf(aim_point.x - global_position.x) + 28.0, 26.0)]
	return []


func _draw_species(col: Color) -> void:
	var f: float = float(facing)
	draw_rect(Rect2(-11, -12, 22, 8), col)  # corps
	draw_colored_polygon(PackedVector2Array([Vector2(f * 9, -13), Vector2(f * 17, -10), Vector2(f * 9, -6)]), col)  # museau
	draw_colored_polygon(PackedVector2Array([Vector2(f * 8, -12), Vector2(f * 10, -17), Vector2(f * 12, -12)]), col.darkened(0.2))  # oreille
	draw_line(Vector2(-f * 11, -11), Vector2(-f * 17, -15), col.darkened(0.15), 2.0)  # queue
	for x: float in [-8.0, -3.0, 4.0, 8.0]:
		draw_line(Vector2(x, -5), Vector2(x, 0), col.darkened(0.3), 2.0)
	draw_rect(Rect2(f * 12 - 1.0, -12, 2, 2), Color(1, 0.85, 0.3))
