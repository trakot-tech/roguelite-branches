class_name ChauveSouris
extends Beast
## Chauve-souris (palier nature) : vole au-dessus du héros, pique sur une ligne annoncée puis remonte lentement
## (fenêtre de punition), pousse un cri qui ralentit à courte portée.
## Contre-jeu : attaque aérienne, visée vers le haut du Mage, frapper pendant la remontée.

const HOVER := Vector2(46, -70)
const DIVE_TIME: float = 0.45
const SCREAM_RADIUS: float = 48.0

var dive := AttackSpec.make(&"chauve_souris_pique", &"charge", 0.5, DIVE_TIME, 0.7, 8)
var scream := AttackSpec.make(&"chauve_souris_cri", &"slam", 0.6, 0.15, 0.5, 3)


func _setup_species() -> void:
	species = &"chauve_souris"
	max_hp = 22
	move_speed = 95.0
	poise = 8
	body_size = Vector2(16, 10)
	body_color = Color(0.3, 0.25, 0.3)
	flying = true
	detect_range = 220.0
	vertical_range = 180.0
	attack_rest = 1.0
	dive.knockback = Vector2(110, -90)


func attacks() -> Array[AttackSpec]:
	return [dive, scream]


func _combat(delta: float, d: Vector2) -> void:
	var spot: Vector2 = target.global_position + Vector2(-signf(d.x) * HOVER.x if d.x != 0.0 else HOVER.x, HOVER.y + sin(_clock * 3.0) * 6.0)
	var to: Vector2 = spot - global_position
	velocity = velocity.move_toward(to.limit_length(1.0) * move_speed * clampf(to.length() / 30.0, 0.2, 1.0), 400.0 * delta)
	if _rest > 0.0:
		return
	if d.length() < SCREAM_RADIUS * 0.9:
		start_attack(scream)
	elif to.length() < 24.0:
		start_attack(dive)


func _patrol(delta: float) -> void:
	velocity.y = move_toward(velocity.y, sin(_clock * 2.0) * 20.0, 200.0 * delta)
	super(delta)


func _on_windup_start(spec: AttackSpec) -> void:
	velocity = Vector2.ZERO
	if spec == dive and target != null:
		aim_point = target.global_position + Vector2(0, -8)


func _on_active_start(spec: AttackSpec) -> void:
	if spec == dive:
		velocity = (aim_point - global_position) / DIVE_TIME


func _active_process(_delta: float) -> void:
	if current == dive:
		hit_heroes_in(body_hit_rect(4.0))
		if is_on_floor() or is_on_wall():
			velocity = Vector2.ZERO
	else:
		hit_heroes_in(_scream_rect())


func _enter_recovery() -> void:
	super()
	velocity = Vector2(0, -35.0)  # remontée lente : punissable


func attack_element() -> StringName:
	return &"glace" if current == scream else super()


func _scream_rect() -> Rect2:
	return Rect2(global_position + Vector2(-SCREAM_RADIUS, -SCREAM_RADIUS - 5.0), Vector2(SCREAM_RADIUS, SCREAM_RADIUS) * 2.0)


func telegraph_rects() -> Array[Rect2]:
	if current == dive:
		var a := global_position + Vector2(0, -5)
		return [Rect2(Vector2(minf(a.x, aim_point.x) - 8.0, minf(a.y, aim_point.y) - 8.0), Vector2(absf(a.x - aim_point.x) + 16.0, absf(a.y - aim_point.y) + 16.0))]
	if current == scream:
		return [_scream_rect()]
	return []


func _draw_species(col: Color) -> void:
	var flap: float = sin(_clock * 18.0) * 5.0
	draw_colored_polygon(PackedVector2Array([Vector2(-2, -6), Vector2(-13, -9 - flap), Vector2(-9, -3)]), col.darkened(0.15))
	draw_colored_polygon(PackedVector2Array([Vector2(2, -6), Vector2(13, -9 - flap), Vector2(9, -3)]), col.darkened(0.15))
	draw_circle(Vector2(0, -5), 4.0, col)
	draw_rect(Rect2(-3, -7, 1, 1), Color(1, 0.4, 0.3))
	draw_rect(Rect2(2, -7, 1, 1), Color(1, 0.4, 0.3))
