class_name MiniBossCretes
extends Beast
## [D] Guetteur des remparts, il canalise le vent des cols.

const DISPLAY_NAME: String = "Le Guetteur des remparts"
const UPDRAFT_SIZE: Vector2 = Vector2(68.0, 100.0)
const GUST_SIZE: Vector2 = Vector2(108.0, 30.0)
const GUST_LIFT: float = 16.0
const PHASE_TWO_RECOVERY_SCALE: float = 0.75

var updraft: AttackSpec = AttackSpec.make(&"cretes_ascendance", &"slam", 0.85, 0.12, 0.8, 15)
var gust: AttackSpec = AttackSpec.make(&"cretes_rafale", &"melee", 1.0, 0.15, 1.0, 17)


func _setup_species() -> void:
	species = &"mini_boss_cretes"
	max_hp = 280
	poise = 75
	body_size = Vector2(30.0, 38.0)
	body_color = Color(0.35, 0.44, 0.54)
	move_speed = 65.0
	detect_range = 240.0
	attack_rest = 0.55


func set_variant(_v: int) -> void:
	super(Variant.NORMAL)


func attacks() -> Array[AttackSpec]:
	return [updraft, gust]


func _pick_attack(d: Vector2) -> AttackSpec:
	if absf(d.x) <= 30.0 and d.y >= -92.0 and d.y <= 12.0:
		return updraft
	if absf(d.x) <= 100.0 and d.y >= -44.0 and d.y <= 4.0:
		return gust
	return null


func in_second_phase() -> bool:
	return health != null and is_alive() and health.hp * 2 < health.max_hp


func recovery_time(spec: AttackSpec) -> float:
	return spec.recovery * PHASE_TWO_RECOVERY_SCALE if in_second_phase() else spec.recovery


func telegraph_rects() -> Array[Rect2]:
	if current == updraft:
		return [Rect2(global_position - Vector2(UPDRAFT_SIZE.x / 2.0, UPDRAFT_SIZE.y), UPDRAFT_SIZE)]
	if current == gust:
		return [front_rect(GUST_SIZE, 2.0, GUST_LIFT)]
	return []


func _active_process(_delta: float) -> void:
	# Immobile pendant le coup, dans le rectangle annoncé par Enemy.
	for zone: Rect2 in telegraph_rects():
		hit_heroes_in(zone)


func _draw_species(col: Color) -> void:
	super(col)
	var title_color: Color = Color(0.75, 0.88, 1.0) if in_second_phase() else Color(0.8, 0.86, 0.9)
	draw_string(GameSettings.BODY_FONT, Vector2(-90.0, -body_size.y - 36.0),
		DISPLAY_NAME, HORIZONTAL_ALIGNMENT_CENTER, 180.0, 10, title_color)
