class_name ChevalierSansAme
extends ChevalierDechu
## Mini-chef (V2.7) — le Chevalier sans âme : duel. Garde, parade-riposte, feintes plus fréquentes et un quatrième coup
## (estoc qui traverse l'arène) ; la longue récupération après l'estoc est la vraie fenêtre de punition.

const THRUST_SPEED: float = 260.0

var thrust := AttackSpec.make(&"sans_ame_estoc", &"charge", 0.6, 0.35, 1.2, 18)


func _setup_species() -> void:
	super()
	species = &"chevalier_sans_ame"
	max_hp = 320
	poise = 90
	body_size = Vector2(18, 34)
	body_color = Color(0.22, 0.22, 0.3)
	strike3.recovery = 0.2


func attacks() -> Array[AttackSpec]:
	return [strike1, strike2, strike3, feint, riposte, thrust]


func _pick_attack(d: Vector2) -> AttackSpec:
	if _combo == 3:
		return thrust if absf(d.y) < 24.0 else null
	return super(d)


func _on_attack_finished() -> void:
	if current == strike3:
		_combo = 3
		_rest = 0.0
		return
	if current == thrust:
		_combo = 0
		_rest = attack_rest
		return
	super()


func _on_active_start(spec: AttackSpec) -> void:
	if spec == thrust:
		velocity.x = facing * THRUST_SPEED


func _active_process(delta: float) -> void:
	if current == thrust:
		velocity.x = facing * THRUST_SPEED
		hit_heroes_in(front_rect(Vector2(26, 24)))
		if is_on_wall():
			phase_time = 0.0
		return
	super(delta)


func telegraph_rects() -> Array[Rect2]:
	if current == thrust:
		var len_: float = THRUST_SPEED * thrust.active
		return [Rect2(global_position.x + (0.0 if facing > 0 else -len_), global_position.y - 24.0, len_, 24.0)]
	return super()


func _draw_species(col: Color) -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.15, 1.15))
	super(col)
	draw_set_transform(Vector2.ZERO)
	draw_string(GameSettings.BODY_FONT, Vector2(-28, -body_size.y - 18.0), "Chevalier sans âme", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 0.85, 0.5))
