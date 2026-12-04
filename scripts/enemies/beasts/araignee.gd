class_name Araignee
extends Beast
## Araignée venimeuse (palier anomalies) : s'accroche au plafond s'il y en a un et se laisse tomber sur le héros
## qui passe dessous (colonne annoncée) ; au sol, crache une toile (ralentit) et mord (poison).
## Contre-jeu : repérer la colonne, sortir de la trajectoire, ne pas rester englué.

const CEILING_REACH: float = 110.0
const DROP_SPEED: float = 420.0
const WEB_SPEED: float = 190.0

var drop := AttackSpec.make(&"araignee_chute", &"slam", 0.55, 0.6, 0.5, 12)
var bite := AttackSpec.make(&"araignee_morsure", &"melee", 0.4, 0.1, 0.45, 7)
var web := AttackSpec.make(&"araignee_toile", &"volley", 0.55, 0.1, 0.6, 4)
var hanging: bool = false
var _checked_ceiling: bool = false


func _setup_species() -> void:
	species = &"araignee"
	max_hp = 45
	move_speed = 80.0
	poise = 16
	body_size = Vector2(20, 12)
	body_color = Color(0.25, 0.18, 0.28)
	own_element = &"poison"
	detect_range = 220.0
	vertical_range = 140.0
	attack_rest = 0.8
	bite.knockback = Vector2(110, -80)
	drop.knockback = Vector2(120, -60)


func attacks() -> Array[AttackSpec]:
	return [drop, bite, web]


func _think(delta: float) -> void:
	if not _checked_ceiling:
		_checked_ceiling = true
		_try_hang()
	if hanging:
		velocity = Vector2.ZERO
		if target != null and absf(target.global_position.x - global_position.x) < 36.0 \
				and target.global_position.y > global_position.y and target.global_position.y - global_position.y < 260.0:
			start_attack(drop)
		return
	super(delta)


func _try_hang() -> void:
	var from := global_position + Vector2(0, -body_size.y)
	var q := PhysicsRayQueryParameters2D.create(from, from + Vector2(0, -CEILING_REACH), Combat.WORLD_MASK)
	var hit := get_world_2d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return
	hanging = true
	flying = true
	global_position = Vector2(global_position.x, float(hit["position"].y) + body_size.y + 1.0)


func _pick_attack(d: Vector2) -> AttackSpec:
	if absf(d.x) <= 24.0 and absf(d.y) < 20.0:
		return bite
	if absf(d.x) >= 60.0 and absf(d.x) <= 170.0 and absf(d.y) < 40.0:
		return web
	return null


func _preferred_distance() -> float:
	return 100.0


func _on_windup_start(spec: AttackSpec) -> void:
	if spec == drop:
		var q := PhysicsRayQueryParameters2D.create(global_position, global_position + Vector2(0, 400), Combat.WORLD_MASK | Combat.PLATFORM_MASK)
		var hit := get_world_2d().direct_space_state.intersect_ray(q)
		aim_point = Vector2(global_position.x, float(hit["position"].y) if not hit.is_empty() else global_position.y + 200.0)


func _on_active_start(spec: AttackSpec) -> void:
	if spec == drop:
		hanging = false
		flying = false
		velocity = Vector2(0, DROP_SPEED)
	elif spec == web:
		var p := EnemyProjectile.new()
		var dir := Vector2(facing, 0)
		if target != null:
			dir = (target.global_position + Vector2(0, -10) - global_position).normalized()
		p.setup(&"volley", dir * WEB_SPEED, Vector2(10, 10), DamageInfo.make(roundi(web.damage * damage_mult), web.id, Vector2(signf(dir.x) * 40.0, -20), &"glace"), 1.6, true)
		p.threat_id = get_instance_id()
		get_parent().add_child(p)
		p.global_position = global_position + Vector2(facing * 10, -8)


func _active_process(_delta: float) -> void:
	if current == drop:
		velocity.y = DROP_SPEED
		hit_heroes_in(body_hit_rect(4.0))
		if is_on_floor():
			phase_time = 0.0
	elif current == bite:
		hit_heroes_in(front_rect(Vector2(20, 12)))


func telegraph_rects() -> Array[Rect2]:
	if current == drop:
		return [Rect2(global_position.x - 14.0, global_position.y - body_size.y, 28.0, maxf(aim_point.y - global_position.y + body_size.y, 12.0))]
	if current == bite:
		return [front_rect(Vector2(20, 12))]
	return []


func net_state() -> Dictionary:
	var s := super()
	s["hg"] = hanging
	return s


func apply_net_state(s: Dictionary) -> void:
	hanging = bool(s.get("hg", false))
	super(s)


func _draw_species(col: Color) -> void:
	var y: float = -6.0
	if hanging:
		draw_line(Vector2(0, -body_size.y), Vector2(0, -body_size.y - 40.0), Color(0.9, 0.9, 0.95, 0.4), 1.0)  # fil
	for i: int in 4:
		var lx: float = -9.0 + i * 6.0
		draw_line(Vector2(lx * 0.5, y), Vector2(lx, y - 5.0), col.darkened(0.2), 1.0)
		draw_line(Vector2(lx, y - 5.0), Vector2(lx * 1.2, 0), col.darkened(0.2), 1.0)
	draw_circle(Vector2(-3, y - 1), 6.0, col)
	draw_circle(Vector2(5 * facing, y), 3.5, col.lightened(0.1))
	draw_rect(Rect2(6 * facing - 1, y - 2, 2, 1), Color(0.9, 0.2, 0.2))
	draw_rect(Rect2(-5, y - 4, 4, 2), Color(0.8, 0.15, 0.15))  # marque
