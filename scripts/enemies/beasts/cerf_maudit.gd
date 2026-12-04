class_name CerfMaudit
extends Beast
## Cerf maudit (palier corruption) : charge surnaturelle annoncée, coup de bois de près, et onde corrompue qui
## court au sol des deux côtés (à sauter). Contre-jeu : placement et rythme ; punir après l'onde.

const CHARGE_SPEED: float = 330.0
const CHARGE_MAX: float = 0.9
const WAVE_SPEED: float = 170.0

var antlers := AttackSpec.make(&"cerf_bois", &"melee", 0.55, 0.14, 0.55, 14)
var charge := AttackSpec.make(&"cerf_charge", &"charge", 0.8, CHARGE_MAX, 0.7, 16)
var wave := AttackSpec.make(&"cerf_onde", &"slam", 0.75, 0.1, 0.9, 10)


func _setup_species() -> void:
	species = &"cerf_maudit"
	max_hp = 130
	move_speed = 70.0
	poise = 45
	body_size = Vector2(30, 28)
	body_color = Color(0.7, 0.68, 0.62)
	antlers.knockback = Vector2(200, -140)
	charge.knockback = Vector2(240, -160)
	detect_range = 250.0
	vertical_range = 80.0
	attack_rest = 0.8


func attacks() -> Array[AttackSpec]:
	return [antlers, charge, wave]


func _pick_attack(d: Vector2) -> AttackSpec:
	if absf(d.x) <= 36.0:
		return antlers
	if absf(d.x) <= 150.0 and int(_clock * 10.0) % 2 == 0:
		return wave
	if absf(d.x) >= 80.0 and absf(d.y) < 30.0:
		return charge
	return null


func _preferred_distance() -> float:
	return 100.0


func _on_windup_start(spec: AttackSpec) -> void:
	if spec == charge:
		aim_point = global_position + Vector2(facing * free_run(facing, CHARGE_SPEED * CHARGE_MAX), 0)


func _on_active_start(spec: AttackSpec) -> void:
	if spec != wave:
		return
	for dir: int in [-1, 1]:
		var p := EnemyProjectile.new()
		p.setup(&"wave", Vector2(dir * WAVE_SPEED, 0), Vector2(12, 14),
			DamageInfo.make(roundi(wave.damage * damage_mult), wave.id, Vector2(dir * 120.0, -120.0), attack_element()), 1.6, true)
		p.threat_id = get_instance_id()
		get_parent().add_child(p)
		p.global_position = global_position + Vector2(dir * 18.0, -7.0)


func _active_process(_delta: float) -> void:
	if current == antlers:
		hit_heroes_in(front_rect(Vector2(34, 22)))
	elif current == charge:
		velocity.x = facing * CHARGE_SPEED
		hit_heroes_in(body_hit_rect(4.0))
		if is_on_wall() or (is_on_floor() and not _floor_ahead(facing)) or (aim_point.x - global_position.x) * facing <= 0.0:
			velocity.x = 0.0
			phase_time = 0.0


func telegraph_rects() -> Array[Rect2]:
	if current == antlers:
		return [front_rect(Vector2(34, 22))]
	if current == charge:
		var x0: float = minf(global_position.x, aim_point.x) - body_size.x / 2.0
		return [Rect2(x0, global_position.y - body_size.y, absf(aim_point.x - global_position.x) + body_size.x, body_size.y)]
	if current == wave:
		return [Rect2(global_position.x - 70.0, global_position.y - 14.0, 140.0, 14.0)]
	return []


func _draw_species(col: Color) -> void:
	var f: float = float(facing)
	draw_rect(Rect2(-13, -20, 24, 11), col)
	draw_rect(Rect2(f * 9 - (0.0 if f > 0 else 6.0), -27, 6, 12), col)  # cou
	draw_rect(Rect2(f * 11 - (0.0 if f > 0 else 7.0), -29, 7, 5), col.darkened(0.1))  # tête
	var antler := Color(0.25, 0.1, 0.3)
	draw_line(Vector2(f * 12, -29), Vector2(f * 8, -38), antler, 1.5)
	draw_line(Vector2(f * 10, -34), Vector2(f * 4, -37), antler, 1.5)
	draw_line(Vector2(f * 15, -29), Vector2(f * 19, -38), antler, 1.5)
	draw_rect(Rect2(f * 15 - 1.0, -28, 2, 2), Color(0.7, 0.3, 1.0))
	for x: float in [-11.0, -6.0, 5.0, 9.0]:
		draw_line(Vector2(x, -9), Vector2(x, 0), col.darkened(0.3), 2.0)
	draw_circle(Vector2(-2, -15), 3.0, Color(0.45, 0.2, 0.55, 0.7))  # plaie corrompue
