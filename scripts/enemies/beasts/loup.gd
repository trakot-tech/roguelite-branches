class_name Loup
extends Beast
## Loup sauvage (palier nature) : chasse en meute, contourne (se place du côté libre), bond annoncé.
## Contre-jeu : esquiver le bond puis punir à l'atterrissage ; la morsure est courte.

const LEAP_TIME: float = 0.45
const LEAP_MIN: float = 60.0
const LEAP_MAX: float = 150.0

var bite := AttackSpec.make(&"loup_morsure", &"melee", 0.35, 0.1, 0.45, 8)
var leap := AttackSpec.make(&"loup_bond", &"charge", 0.55, LEAP_TIME, 0.55, 11)


func _setup_species() -> void:
	species = &"loup"
	max_hp = 40
	move_speed = 125.0
	poise = 14
	body_size = Vector2(24, 14)
	body_color = Color(0.55, 0.55, 0.58)
	bite.knockback = Vector2(130, -90)
	leap.knockback = Vector2(170, -120)
	detect_range = 230.0
	attack_rest = 0.7


func _think(delta: float) -> void:
	# La gravité et les appuis continuent pendant le bref répit de l'essai.
	if bool(get_meta(&"cloche_loup_attend", false)):
		velocity.x = 0.0
		return
	super._think(delta)


func attacks() -> Array[AttackSpec]:
	return [bite, leap]


func _pick_attack(d: Vector2) -> AttackSpec:
	return _attack_spec_facing(d, facing)


func _pressure_spec_at(d: Vector2) -> AttackSpec:
	return _attack_spec_facing(d, 1 if d.x > 0.0 else -1)


func _attack_spec_facing(d: Vector2, dir: int) -> AttackSpec:
	if absf(d.x) <= 28.0:
		return bite
	if absf(d.x) >= LEAP_MIN and absf(d.x) <= LEAP_MAX and absf(d.y) < 30.0 and free_run(dir, absf(d.x)) >= absf(d.x) - 4.0:
		return leap
	return null


## Meute : si un autre loup tient déjà un côté du héros, celui-ci prend l'autre (contournement).
func _preferred_distance() -> float:
	return 40.0 if _rest > 0.0 else 24.0


## P04 · M06 [T] : en file, 76 px si le bond est possible, sinon 40 (jamais 52 : ni morsure ni bond).
## Le choix ne change qu'après 20 images dans le nouvel état (pas d'oscillation).
var _pinch_leap: bool = true
var _pinch_leap_frames: int = 0


func _pinch_distance() -> float:
	var room: bool = target != null and free_run(1 if target.global_position.x >= global_position.x else -1, 80.0) >= 76.0
	_pinch_leap_frames = _pinch_leap_frames + 1 if room != _pinch_leap else 0
	if _pinch_leap_frames >= 20:
		_pinch_leap = room
		_pinch_leap_frames = 0
	return 76.0 if _pinch_leap else 40.0


func _pinch_reach() -> float:
	return 28.0


func _on_windup_start(spec: AttackSpec) -> void:
	if spec == leap and target != null:
		aim_point = Vector2(target.global_position.x, global_position.y)


func _on_active_start(spec: AttackSpec) -> void:
	if spec == leap:
		velocity = Vector2((aim_point.x - global_position.x) / LEAP_TIME, -190.0)


func _active_process(_delta: float) -> void:
	if current == bite:
		hit_heroes_in(front_rect(Vector2(22, 14)))
	elif current == leap:
		hit_heroes_in(body_hit_rect(3.0))


func telegraph_rects() -> Array[Rect2]:
	if current == bite:
		return [front_rect(Vector2(22, 14))]
	if current == leap:
		var x0: float = minf(global_position.x, aim_point.x) - 14.0
		return [Rect2(x0, global_position.y - 26.0, absf(aim_point.x - global_position.x) + 28.0, 26.0)]
	return []


func _draw_species(col: Color) -> void:
	if has_meta(&"cloche_faune_essai"):
		_draw_forest_wolf(col)
		return
	var f: float = float(facing)
	draw_rect(Rect2(-11, -12, 22, 8), col)  # corps
	draw_colored_polygon(PackedVector2Array([Vector2(f * 9, -13), Vector2(f * 17, -10), Vector2(f * 9, -6)]), col)  # museau
	draw_colored_polygon(PackedVector2Array([Vector2(f * 8, -12), Vector2(f * 10, -17), Vector2(f * 12, -12)]), col.darkened(0.2))  # oreille
	draw_line(Vector2(-f * 11, -11), Vector2(-f * 17, -15), col.darkened(0.15), 2.0)  # queue
	for x: float in [-8.0, -3.0, 4.0, 8.0]:
		draw_line(Vector2(x, -5), Vector2(x, 0), col.darkened(0.3), 2.0)
	draw_rect(Rect2(f * 12 - 1.0, -12, 2, 2), Color(1, 0.85, 0.3))

func _wolf_shape(points: Array[Vector2], color: Color) -> void:
	var shape := PackedVector2Array()
	for q: Vector2 in points:
		shape.push_back(Vector2(roundf(q.x * float(facing) * 0.87), q.y))
	draw_colored_polygon(shape, color)


func _draw_forest_wolf(col: Color) -> void:
	var low := 3.0 if phase == Phase.WINDUP else (-1.0 if phase == Phase.ACTIVE and current == leap else 0.0)
	var reach := 4.0 if phase == Phase.ACTIVE and current == leap else 0.0
	var fur := col.lerp(Color("#878483"), 0.50)
	var dark := Color("#272a32")
	var shade := fur.darkened(0.35)
	var edge := fur.lightened(0.15)
	_wolf_shape([Vector2(-13,-12+low),Vector2(-21,-10+low),Vector2(-26,-6+low),
		Vector2(-25,-4+low),Vector2(-18,-6+low),Vector2(-12,-9+low)], dark)
	for x: float in [-12.0, 5.0]:
		_wolf_shape([Vector2(x,-8+low),Vector2(x+4,-8+low),Vector2(x+2,0),Vector2(x-2,0)], dark)
	_wolf_shape([Vector2(-15,-12+low),Vector2(-8,-15+low),Vector2(6,-15+low),
		Vector2(11,-18+low),Vector2(15,-19+low),Vector2(17,-15+low),
		Vector2(23+reach,-13+low),Vector2(24+reach,-10+low),Vector2(18+reach,-8+low),
		Vector2(11,-7+low),Vector2(5,-5+low),Vector2(-8,-6+low),Vector2(-14,-8+low)], fur)
	_wolf_shape([Vector2(-14,-11+low),Vector2(-7,-14+low),Vector2(7,-14+low),
		Vector2(11,-17+low),Vector2(16,-17+low),Vector2(16,-14+low),Vector2(9,-11+low),
		Vector2(-4,-10+low)], edge)
	var pull := 3.0 if phase == Phase.WINDUP else 0.0
	_wolf_shape([Vector2(9,-15+low),Vector2(8-pull,-23+low),Vector2(11-pull,-21+low),
		Vector2(15,-17+low)], shade)
	_wolf_shape([Vector2(13,-17+low),Vector2(13-pull,-25+low),Vector2(18-pull,-21+low),
		Vector2(17,-16+low)], dark)
	_wolf_shape([Vector2(-10,-9+low),Vector2(-5,-8+low),Vector2(-6,-4),Vector2(-3,0),
		Vector2(-8,0),Vector2(-12,-5)], shade)
	_wolf_shape([Vector2(7,-10+low),Vector2(12,-8+low),Vector2(10+reach,-3),Vector2(14+reach,0),
		Vector2(9+reach,0),Vector2(6,-4)], shade)
	_wolf_shape([Vector2(17+reach,-14+low),Vector2(23+reach,-13+low),
		Vector2(24+reach,-10+low),Vector2(20+reach,-10+low)], dark)
	draw_rect(Rect2(roundf(13.9 * facing)-0.5,-15+low,2,1), Color("#eac282"))


func _draw_telegraphs() -> void:
	if not has_meta(&"cloche_faune_essai"):
		super._draw_telegraphs()
		return
	if phase != Phase.WINDUP and phase != Phase.ACTIVE:
		return
	var pct := windup_progress() if phase == Phase.WINDUP else 1.0
	var edge := GameSettings.warn_edge() if phase == Phase.WINDUP else Color.WHITE
	for rect: Rect2 in telegraph_rects():
		var band := Rect2(to_local(rect.position), rect.size)
		var y := band.end.y - 2.0
		var from := Vector2(band.position.x if facing > 0 else band.end.x, y)
		var dest := Vector2(band.end.x if facing > 0 else band.position.x, y)
		draw_line(from + Vector2.UP, from + Vector2.DOWN, edge, 2.0)
		draw_line(dest + Vector2(0,-6), dest + Vector2.DOWN, edge, 2.0)
		draw_line(from, dest, Color(edge,0.42), 1.0)
		draw_line(from, from.lerp(dest,maxf(0.10,pct)), edge, 2.0)
		for f: float in [0.35,0.65]:
			var tip := from.lerp(dest,f) + Vector2(0,-3)
			var back := tip - Vector2(float(facing)*3,0)
			draw_polyline(PackedVector2Array([back+Vector2(0,-2),tip,back+Vector2(0,2)]),edge,1)
