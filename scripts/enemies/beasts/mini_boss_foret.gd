class_name MiniBossForet
extends Beast
## [D] Une souche gorgée d'eau fait jaillir ses racines du marais et éclater des poches de spores.

const DISPLAY_NAME: String = "La Souche noyée"
const ROOT_SIZE: Vector2 = Vector2(34.0, 20.0)
const ROOT_GAP: float = 24.0
const SPORE_SIZE: Vector2 = Vector2(36.0, 46.0)
const PHASE_TWO_RECOVERY_SCALE: float = 0.75

var roots: AttackSpec = AttackSpec.make(&"foret_racines_jumelles", &"slam", 0.85, 0.12, 0.8, 15)
var spores: AttackSpec = AttackSpec.make(&"foret_poche_de_spores", &"slam", 1.0, 0.15, 1.0, 17)


func _setup_species() -> void:
	species = &"mini_boss_foret"
	max_hp = 280
	poise = 75
	body_size = Vector2(30.0, 38.0)
	body_color = Color(0.26, 0.39, 0.31)
	move_speed = 65.0
	detect_range = 240.0
	attack_rest = 0.55


func set_variant(_v: int) -> void:
	super(Variant.NORMAL)


func attacks() -> Array[AttackSpec]:
	return [roots, spores]


func _pick_attack(d: Vector2) -> AttackSpec:
	var gap: float = absf(d.x)
	if gap >= ROOT_GAP and gap <= ROOT_GAP + ROOT_SIZE.x and d.y >= -ROOT_SIZE.y and d.y <= 12.0:
		return roots
	if gap <= 110.0 and d.y >= -SPORE_SIZE.y and d.y <= 12.0:
		return spores
	return null


func _on_windup_start(spec: AttackSpec) -> void:
	if spec == spores:
		# La poche éclot au sol, à l'aplomb de la cible au début de l'annonce.
		aim_point = Vector2(target.global_position.x if target != null else global_position.x, global_position.y)


func in_second_phase() -> bool:
	return health != null and is_alive() and health.hp * 2 < health.max_hp


func recovery_time(spec: AttackSpec) -> float:
	return spec.recovery * PHASE_TWO_RECOVERY_SCALE if in_second_phase() else spec.recovery


func telegraph_rects() -> Array[Rect2]:
	if current == roots:
		return [
			Rect2(global_position + Vector2(-ROOT_GAP - ROOT_SIZE.x, -ROOT_SIZE.y), ROOT_SIZE),
			Rect2(global_position + Vector2(ROOT_GAP, -ROOT_SIZE.y), ROOT_SIZE),
		]
	if current == spores:
		return [Rect2(aim_point - Vector2(SPORE_SIZE.x / 2.0, SPORE_SIZE.y), SPORE_SIZE)]
	return []


func _active_process(_delta: float) -> void:
	for zone: Rect2 in telegraph_rects():
		hit_heroes_in(zone)


func _draw_species(col: Color) -> void:
	super(col)
	var title_color: Color = Color(0.91, 1.0, 0.66) if in_second_phase() else Color(0.78, 0.9, 0.82)
	draw_string(GameSettings.BODY_FONT, Vector2(-90.0, -body_size.y - 36.0),
		DISPLAY_NAME, HORIZONTAL_ALIGNMENT_CENTER, 180.0, 10, title_color)
