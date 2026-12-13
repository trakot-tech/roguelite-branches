class_name Sanglier
extends Beast
## Sanglier (palier nature) : charge rectiligne annoncée sur toute sa longueur ; s'il heurte un mur, il reste
## étourdi (fenêtre de punition). S'arrête au bord du vide. Coup de boutoir de près.

const CHARGE_SPEED: float = 280.0
const CHARGE_MAX: float = 1.3
const WALL_STUN: float = 1.4

var gore := AttackSpec.make(&"sanglier_boutoir", &"melee", 0.5, 0.12, 0.5, 10)
var charge := AttackSpec.make(&"sanglier_charge", &"charge", 0.7, CHARGE_MAX, 0.5, 14)


func _setup_species() -> void:
	species = &"sanglier"
	max_hp = 85
	move_speed = 60.0
	poise = 30
	body_size = Vector2(28, 18)
	body_color = Color(0.45, 0.32, 0.22)
	gore.knockback = Vector2(170, -110)
	charge.knockback = Vector2(230, -150)
	detect_range = 240.0
	attack_rest = 0.9


func attacks() -> Array[AttackSpec]:
	return [gore, charge]


func _pick_attack(d: Vector2) -> AttackSpec:
	return _pressure_spec_at(d)


func _pressure_spec_at(d: Vector2) -> AttackSpec:
	if absf(d.x) <= 30.0:
		return gore
	if absf(d.x) >= 70.0 and absf(d.y) < 24.0:
		return charge
	return null


func _preferred_distance() -> float:
	return 110.0


## P04 · M06 [T] : en file, le sanglier reste dans l'axe à 110 px et ne change de côté que si un allié
## se trouve entre lui et le héros (sa charge le traverserait).
func _pinch_choice(own_side: float) -> float:
	var hero := target as Node2D
	var lo: float = minf(hero.global_position.x, global_position.x)
	var hi: float = maxf(hero.global_position.x, global_position.x)
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		var e := node as Enemy
		if e != null and e != self and e.is_alive() and e.global_position.x > lo and e.global_position.x < hi:
			return -own_side
	return own_side


func _pinch_reach() -> float:
	return 30.0


func _on_windup_start(spec: AttackSpec) -> void:
	if spec == charge:
		aim_point = global_position + Vector2(facing * minf(free_run(facing, CHARGE_SPEED * CHARGE_MAX), _ledge_run(CHARGE_SPEED * CHARGE_MAX)), 0)


## Longueur de sol devant avant le vide (pas de 8 px).
func _ledge_run(max_len: float) -> float:
	var dist: float = 0.0
	while dist < max_len:
		var from := global_position + Vector2(facing * (body_size.x / 2.0 + dist + 4.0), -4.0)
		var q := PhysicsRayQueryParameters2D.create(from, from + Vector2(0, 16), Combat.WORLD_MASK | Combat.PLATFORM_MASK)
		if get_world_2d().direct_space_state.intersect_ray(q).is_empty():
			return dist
		dist += 8.0
	return max_len


func _active_process(_delta: float) -> void:
	if current == gore:
		hit_heroes_in(front_rect(Vector2(26, 16)))
		return
	velocity.x = facing * CHARGE_SPEED
	hit_heroes_in(body_hit_rect(4.0))
	if is_on_wall():
		_wall_stun()
	elif (aim_point.x - global_position.x) * facing <= 0.0:
		phase_time = 0.0  # au bout de la ligne annoncée


func _wall_stun() -> void:
	phase = Phase.STAGGER
	phase_time = WALL_STUN
	current = null
	velocity.x = -facing * 60.0
	Sfx.play(&"hit", 0.6)
	_on_staggered()


func telegraph_rects() -> Array[Rect2]:
	if current == gore:
		return [front_rect(Vector2(26, 16))]
	if current == charge:
		var x0: float = minf(global_position.x, aim_point.x) - body_size.x / 2.0
		return [Rect2(x0, global_position.y - body_size.y - 4.0, absf(aim_point.x - global_position.x) + body_size.x, body_size.y + 4.0)]
	return []


func _draw_species(col: Color) -> void:
	var f: float = float(facing)
	draw_rect(Rect2(-13, -17, 24, 13), col)
	draw_rect(Rect2(f * 9 - (0.0 if f > 0 else 8.0), -15, 8, 9), col.darkened(0.1))  # hure
	draw_line(Vector2(f * 15, -9), Vector2(f * 19, -14), Color(0.95, 0.92, 0.8), 2.0)  # défense
	for i: int in 4:
		draw_line(Vector2(-10 + i * 4, -17), Vector2(-9 + i * 4, -21), col.darkened(0.35), 1.0)  # soies
	for x: float in [-10.0, -5.0, 5.0, 9.0]:
		draw_line(Vector2(x, -4), Vector2(x, 0), col.darkened(0.35), 3.0)


## M06 : la charge file droit jusqu'à CHARGE_SPEED × CHARGE_MAX px, bien au-delà de sa cible.
func lane_reach(spec: AttackSpec) -> float:
	return CHARGE_SPEED * CHARGE_MAX if spec == charge else 0.0
