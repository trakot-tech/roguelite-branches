class_name SpectreAbyssal
extends Beast
## Spectre abyssal (palier indicible) : se téléporte derrière le héros (point d'arrivée annoncé ; intangible pendant
## la traversée), frappe en arrivant ; lance des traits qui traversent le décor. Vulnérable après son arrivée.
## Contre-jeu : anticiper la réapparition (marque), frapper pendant la récupération.

const BOLT_SPEED: float = 165.0
const BEHIND: float = 34.0

var blink := AttackSpec.make(&"spectre_traversee", &"slam", 0.75, 0.15, 0.8, 13)
var bolt := AttackSpec.make(&"spectre_trait", &"volley", 0.6, 0.1, 0.6, 9)
var _blinks: int = 0


func _setup_species() -> void:
	species = &"spectre_abyssal"
	max_hp = 95
	move_speed = 60.0
	poise = 30
	body_size = Vector2(14, 26)
	body_color = Color(0.25, 0.3, 0.5)
	detect_range = 260.0
	vertical_range = 120.0
	attack_rest = 1.0
	blink.knockback = Vector2(180, -130)


func attacks() -> Array[AttackSpec]:
	return [blink, bolt]


func _pick_attack(d: Vector2) -> AttackSpec:
	if absf(d.x) > 230.0:
		return null
	_blinks += 1
	return blink if _blinks % 2 == 1 else bolt


func _preferred_distance() -> float:
	return 110.0


func _on_windup_start(spec: AttackSpec) -> void:
	if spec == blink and target != null:
		var side: float = float(target.facing) * -1.0
		var spot := target.global_position + Vector2(side * BEHIND, 0)
		if not _ground_at(spot):
			spot = target.global_position + Vector2(-side * BEHIND, 0)
		aim_point = spot
		intangible = true


func _ground_at(p: Vector2) -> bool:
	var q := PhysicsRayQueryParameters2D.create(p + Vector2(0, -6), p + Vector2(0, 12), Combat.WORLD_MASK | Combat.PLATFORM_MASK)
	var space := get_world_2d().direct_space_state
	var wall := PhysicsRayQueryParameters2D.create(p + Vector2(0, -20), p + Vector2(0, -6), Combat.WORLD_MASK)
	return not space.intersect_ray(q).is_empty() and space.intersect_ray(wall).is_empty()


func _on_active_start(spec: AttackSpec) -> void:
	if spec == blink:
		global_position = aim_point
		velocity = Vector2.ZERO
		intangible = false
		if target != null:
			facing = 1 if target.global_position.x > global_position.x else -1
		return
	var dir := Vector2(facing, 0)
	if target != null:
		dir = (target.global_position + Vector2(0, -12) - (global_position + Vector2(0, -16))).normalized()
	var p := EnemyProjectile.new()
	p.setup(&"volley", dir * BOLT_SPEED, Vector2(8, 8), DamageInfo.make(roundi(bolt.damage * damage_mult), bolt.id, Vector2(signf(dir.x) * 80.0, -50), attack_element()), 2.4, false)
	p.threat_id = get_instance_id()
	get_parent().add_child(p)
	p.global_position = global_position + Vector2(facing * 8, -16)


func _on_staggered() -> void:
	intangible = false
	super()


func _active_process(_delta: float) -> void:
	if current == blink:
		hit_heroes_in(_arrival_rect(global_position))


func _arrival_rect(at: Vector2) -> Rect2:
	return Rect2(at + Vector2(-20, -28), Vector2(40, 28))


func telegraph_rects() -> Array[Rect2]:
	if current == blink:
		return [_arrival_rect(aim_point if phase == Phase.WINDUP else global_position)]
	return []


func _draw_species(col: Color) -> void:
	var sway: float = sin(_clock * 3.0) * 2.0
	var pts := PackedVector2Array([Vector2(-7, -14), Vector2(0, -27), Vector2(7, -14), Vector2(6 + sway, -2), Vector2(2, -6), Vector2(-2 + sway, 0), Vector2(-6, -5)])
	draw_colored_polygon(pts, col)
	draw_circle(Vector2(facing * 2 - 2, -20), 1.5, Color(0.6, 0.9, 1.0, col.a))
	draw_circle(Vector2(facing * 2 + 2, -20), 1.5, Color(0.6, 0.9, 1.0, col.a))
	if phase == Phase.WINDUP and current == blink:
		var mark := to_local(aim_point)
		draw_arc(mark + Vector2(0, -2), 10.0 + 4.0 * sin(_clock * 12.0), 0.0, TAU, 14, Color(0.5, 0.7, 1.0, 0.9), 1.5)
