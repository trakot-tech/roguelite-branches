class_name Lanceur
extends Enemy
## Ennemi à distance PROVISOIRE (route B) : posté sur un perchoir, il lance un projectile en cloche
## qui retombe sur une marque posée à l'endroit où se tient la cible au début du télégraphe.
## S'esquive en quittant la marque. Atteignable au corps à corps (perchoirs validés par RunGraph).
## Aucune faction en J3. Valeurs [T].

const RANGE: float = 300.0
const VERTICAL_RANGE: float = 160.0
const FLIGHT_TIME: float = 0.9
const ORB_GRAVITY: float = 520.0
const ORB_SIZE := Vector2(10, 10)
const MARKER_SIZE := Vector2(24, 32)
const ORIGIN_HEIGHT: float = 30.0
const REST: float = 1.2

var lob := AttackSpec.make(&"lanceur_lob", &"volley", 0.7, 0.1, 0.5, 10)

var _landing: Vector2 = Vector2.ZERO
var _rest: float = 0.0


func _ready() -> void:
	super()
	lob.knockback = Vector2(90, -80)


func _think(delta: float) -> void:
	velocity.x = 0.0
	_rest = maxf(_rest - delta, 0.0)
	if target == null or _rest > 0.0 or not is_on_floor():
		return
	var d := target.global_position - global_position
	# J7 (tour de rôle) : il attend qu'aucun coup de mêlée ne soit imminent sur ce héros
	# (jamais deux attaques empilées impossibles à esquiver), puis tire.
	if absf(d.x) <= RANGE and absf(d.y) <= VERTICAL_RANGE and not EnemyTactics.hero_under_melee_threat(target):
		facing = 1 if d.x >= 0.0 else -1
		start_attack(lob)


func _on_windup_start(_spec: AttackSpec) -> void:
	var aim := target.global_position if target != null else global_position + Vector2(facing * 120.0, 0)
	var query := PhysicsRayQueryParameters2D.create(aim + Vector2(0, -6), aim + Vector2(0, 600), Combat.WORLD_MASK | Combat.PLATFORM_MASK)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	var ground_y: float = float(hit["position"].y) if not hit.is_empty() else aim.y
	_landing = Vector2(aim.x, ground_y - ORB_SIZE.y / 2.0)


func _origin() -> Vector2:
	return global_position + Vector2(facing * 6, -ORIGIN_HEIGHT)


func _on_active_start(_spec: AttackSpec) -> void:
	var origin := _origin()
	var v0: Vector2 = (_landing - origin) / FLIGHT_TIME - Vector2(0, 0.5 * ORB_GRAVITY * FLIGHT_TIME)
	var p := EnemyProjectile.new()
	p.setup(&"volley", v0, ORB_SIZE, DamageInfo.make(lob.damage, lob.id, Vector2(signf(v0.x) * 90.0, -80)), 3.0, true)
	p.gravity = ORB_GRAVITY
	p.lands_on_platforms = true
	p.threat_id = get_instance_id()
	get_parent().add_child(p)
	p.global_position = origin


func _on_attack_finished() -> void:
	_rest = REST


func _on_staggered() -> void:
	_rest = REST


func get_threats() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if current == lob and phase == Phase.WINDUP:
		var mark := Rect2(_landing.x - MARKER_SIZE.x / 2.0, _landing.y + ORB_SIZE.y / 2.0 - MARKER_SIZE.y, MARKER_SIZE.x, MARKER_SIZE.y)
		out.append({"rect": mark, "time_to_hit": phase_time + FLIGHT_TIME, "kind": &"volley",
			"source": global_position, "velocity": Vector2.ZERO, "speed": 0.0, "id": get_instance_id()})
	return out


func _draw_telegraphs() -> void:
	if current != lob or phase != Phase.WINDUP:
		return
	var p: float = windup_progress()
	var warn: Color = GameSettings.warn_color() if GameSettings.colorblind_on() else Color(1, 0.55, 0.45)
	var origin := to_local(_origin())
	var land := to_local(_landing)
	var ground_y: float = land.y + ORB_SIZE.y / 2.0
	var apex := Vector2((origin.x + land.x) / 2.0, minf(origin.y, ground_y) - 40.0)
	var prev := origin
	for k: int in range(1, 9):
		var u: float = k / 8.0
		var pt: Vector2 = origin.lerp(apex, u).lerp(apex.lerp(Vector2(land.x, ground_y), u), u)
		if k % 2 == 1:
			draw_line(prev, pt, Color(warn, 0.35 + 0.5 * p), 1.0)
		prev = pt
	draw_rect(Rect2(land.x - MARKER_SIZE.x / 2.0, ground_y - 3.0, MARKER_SIZE.x, 3.0), Color(warn, 0.3 + 0.6 * p))
	draw_arc(Vector2(land.x, ground_y - 2.0), 12.0 - 7.0 * p, PI, TAU, 10, warn, 1.0)


func net_type() -> StringName:
	return &"lanceur"


func art_id() -> StringName:
	return &"lanceur"


func attack_by_id(id: StringName) -> AttackSpec:
	return lob if id == lob.id else null


func net_state() -> Dictionary:
	var s: Dictionary = super()
	s["ld"] = _landing
	return s


func apply_net_state(s: Dictionary) -> void:
	_landing = s["ld"]
	super(s)
