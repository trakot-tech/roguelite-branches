class_name MiniBossPuits
extends Beast
## [D] Ancien prisonnier qui manie ses chaînes dans l'eau noire.

const DISPLAY_NAME: String = "Le Ferrailleur des cachots"
const SWEEP_SIZE: Vector2 = Vector2(50.0, 27.0)
const WAVE_SIZE: Vector2 = Vector2(164.0, 16.0)
const PHASE_TWO_RECOVERY_SCALE: float = 0.75

var sweep: AttackSpec = AttackSpec.make(&"puits_balayage", &"melee", 0.75, 0.12, 0.8, 14)
var wave: AttackSpec = AttackSpec.make(&"puits_eau_noire", &"slam", 1.0, 0.15, 1.0, 17)


func _setup_species() -> void:
	species = &"mini_boss_puits"
	max_hp = 280
	poise = 75
	body_size = Vector2(30.0, 38.0)
	body_color = Color(0.26, 0.37, 0.42)
	move_speed = 65.0
	detect_range = 240.0
	attack_rest = 0.55


func set_variant(_v: int) -> void:
	super(Variant.NORMAL)


func attacks() -> Array[AttackSpec]:
	return [sweep, wave]


func _pick_attack(d: Vector2) -> AttackSpec:
	if absf(d.x) <= 42.0 and absf(d.y) <= 20.0:
		return sweep
	if absf(d.x) <= 76.0 and absf(d.y) <= 12.0:
		return wave
	return null


func in_second_phase() -> bool:
	return is_alive() and health.hp * 2 < health.max_hp


func recovery_time(spec: AttackSpec) -> float:
	return spec.recovery * PHASE_TWO_RECOVERY_SCALE if in_second_phase() else spec.recovery


func telegraph_rects() -> Array[Rect2]:
	if current == sweep:
		return [front_rect(SWEEP_SIZE, 0.0)]
	if current == wave:
		return [Rect2(global_position - Vector2(WAVE_SIZE.x / 2.0, WAVE_SIZE.y), WAVE_SIZE)]
	return []


func _active_process(_delta: float) -> void:
	# Immobile pendant le coup. Les dégâts utilisent la même zone que l'annonce.
	for zone: Rect2 in telegraph_rects():
		hit_heroes_in(zone)


func _draw_species(col: Color) -> void:
	super(col)
	var iron: Color = col.lightened(0.28)
	var eye: Color = Color(0.78, 0.81, 0.94) if in_second_phase() else Color(0.54, 0.72, 0.76)
	draw_rect(Rect2(-12.0, -36.0, 24.0, 14.0), col.darkened(0.42))
	draw_rect(Rect2(facing * 6.0 - 3.0, -32.0, 6.0, 3.0), eye)
	for i: int in 5:
		draw_rect(Rect2(-14.0 + i * 6.0, -20.0 + i * 2.0, 8.0, 5.0), iron, false, 1.0)
	draw_string(GameSettings.BODY_FONT, Vector2(-85.0, -body_size.y - 36.0),
		DISPLAY_NAME, HORIZONTAL_ALIGNMENT_CENTER, 170.0, 10, Color(0.8, 0.9, 0.94))
