class_name CabanePredateur
extends Enemy
## Prédateur de la première expédition, hors graphe des chefs ; affiché chez l'invité par l'instantané.
const ATLAS := preload("res://art/expedition/predateur/charognard_atlas.png")
const CELL := Vector2(80, 56)
const PIVOT := Vector2(40, 51)
const PORT_BOND := 104.0
const PORT_GRIFFE := 49.0
const MIN_BOND := 57.0
const TEMPS_REGARD := 0.55
const FLOOR := 320.0
const LEFT := 76.0
const RIGHT := 367.0
const DETECT_X := 345.0
var encounter_offset_x := 0.0
var bond := AttackSpec.make(&"cabane_bond", &"charge", 0.68, 0.34, 1.00, 17)
var balayage := AttackSpec.make(&"cabane_balayage", &"melee", 0.56, 0.14, 0.86, 15)
var alerted := false
var reveal := 0.0
var last_attack: StringName = &""
var _reprise := 0.0
var _aim_x := 0.0
var _attack_area := Rect2()

func _ready() -> void:
	max_hp = 116
	body_size = Vector2(28, 26)
	move_speed = 68.0
	poise = 34
	facing = -1
	bond.knockback = Vector2(145, -100)
	balayage.knockback = Vector2(125, -85)
	super._ready()

func _allows_hero_contact(hero: Hero) -> bool:
	return hero.global_position.x >= (LEFT + encounter_offset_x) and hero.global_position.x <= (RIGHT + encounter_offset_x)

func _allows_hero_melee_evade(hero: Hero) -> bool:
	return _allows_hero_contact(hero)

func _think(delta: float) -> void:
	velocity.x = 0.0
	if not is_instance_valid(target) or not is_on_floor():
		return
	var dx := target.global_position.x - global_position.x
	if not alerted:
		if target.global_position.x > (DETECT_X + encounter_offset_x) or target.global_position.x < (LEFT + encounter_offset_x):
			return
		alerted = true
		reveal = TEMPS_REGARD
		facing = 1 if dx >= 0.0 else -1
		return
	if reveal > 0.0:
		reveal -= delta
		return  # aucun dégât quand il délaisse le sonneur
	if not _allows_hero_contact(target):
		return
	facing = 1 if dx >= 0.0 else -1
	_reprise = maxf(0.0, _reprise - delta)
	if _reprise > 0.0:
		return
	var distance := absf(dx)
	var but := clampf(target.global_position.x, (LEFT + encounter_offset_x) + 14.0, (RIGHT + encounter_offset_x) - 14.0)
	var peut_bondir := distance >= MIN_BOND and distance <= PORT_BOND \
		and absf(but - target.global_position.x) <= 12.0 and absf(target.global_position.y - FLOOR) <= 28.0
	if distance <= PORT_GRIFFE and absf(target.global_position.y - FLOOR) <= 25.0:
		start_attack(balayage)
	elif peut_bondir:
		start_attack(bond)
	else:
		velocity.x = float(facing) * move_speed
		if global_position.x <= (LEFT + encounter_offset_x) + 8.0 and facing < 0 or global_position.x >= (RIGHT + encounter_offset_x) - 8.0 and facing > 0:
			velocity.x = 0.0

func _on_attack_finished() -> void:
	_reprise = 0.14  # une respiration entre la récupération et la prochaine annonce

func _die() -> void:
	super._die()
	phase_time = 0.78  # le corps bascule avant la fin du fondu

func _on_windup_start(spec: AttackSpec) -> void:
	last_attack = spec.id
	var start := global_position.x
	var max_dist := PORT_BOND
	_aim_x = clampf(clampf(target.global_position.x, start - max_dist, start + max_dist), (LEFT + encounter_offset_x) + 14.0, (RIGHT + encounter_offset_x) - 14.0) if target != null else start
	if spec == bond:
		var low := maxf((LEFT + encounter_offset_x), minf(start, _aim_x) - 13.0)
		var high := minf((RIGHT + encounter_offset_x), maxf(start, _aim_x) + 13.0)
		_attack_area = Rect2(low, FLOOR - 27.0, maxf(1.0, high - low), 27.0)
	else:
		var lo := maxf((LEFT + encounter_offset_x), start - (5.0 if facing > 0 else 47.0))
		var hi := minf((RIGHT + encounter_offset_x), start + (47.0 if facing > 0 else 5.0))
		_attack_area = Rect2(lo, FLOOR - 20.0, maxf(1.0, hi - lo), 20.0)

func _on_active_start(spec: AttackSpec) -> void:
	if spec == bond:
		velocity = Vector2((_aim_x - global_position.x) / bond.active, -116.0)

func _active_process(_delta: float) -> void:
	# La trajectoire reste annoncée au sol ; la touche accompagne le corps, sans frappe invisible à distance.
	if current == bond:
		var moving := Rect2(global_position.x - 13.0, FLOOR - 27.0, 26.0, 27.0)
		var area := moving.intersection(_attack_area)
		if area.has_area():
			hit_heroes_in(area)
	elif current == balayage:
		hit_heroes_in(_attack_area)

func telegraph_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	if (phase == Phase.WINDUP or phase == Phase.ACTIVE) and _attack_area.has_area():
		out.append(_attack_area)
	return out

## Cellule (colonne, ligne) partagée avec l'outil de recette et synchronisée aux temps de combat.
func animation_cell() -> Vector2i:
	if phase == Phase.DEAD:
		return Vector2i(clampi(1 + floori((0.78 - phase_time) * 5.2), 1, 3), 3)
	if phase == Phase.STAGGER:
		return Vector2i(0, 3)
	if phase == Phase.WINDUP and current != null:
		return Vector2i(0 if windup_progress() < 0.48 else 1, 2 if current == bond else 1)
	if phase == Phase.ACTIVE and current != null:
		return Vector2i(2, 2 if current == bond else 1)
	if phase == Phase.RECOVERY and current != null and phase_time > current.recovery * 0.41:
		return Vector2i(3, 2 if current == bond else 1)
	if not alerted:
		return Vector2i(0 if fposmod(_clock, 0.62) < 0.42 else 1, 0)
	if reveal > 0.0:
		return Vector2i(2 if reveal > TEMPS_REGARD * 0.46 else 3, 0)
	if absf(velocity.x) > 10.0:
		return Vector2i(floori(_clock * 8.0) % 4, 4)
	return Vector2i(3, 0)

func draw_body_art() -> bool:
	var cell := animation_cell()
	var tint := Color.WHITE if _flash <= 0.0 else GameSettings.flash_color(Color.WHITE)
	var rect := Rect2(-PIVOT, CELL)
	var shake := float(call(&"shudder_offset")) if has_method(&"shudder_offset") else 0.0
	draw_set_transform(Vector2(shake, 0.0), 0.0, Vector2(float(facing), 1.0))
	draw_texture_rect_region(ATLAS, rect, Rect2(Vector2(cell) * CELL, CELL), tint)
	if phase != Phase.DEAD:
		_draw_jaw_drips(cell)
	draw_set_transform(Vector2.ZERO)
	return true

const JAW_PIXELS := [
	[Vector2(61, 49), Vector2(60, 48), Vector2(54, 38), Vector2(55, 34)],
	[Vector2(58, 38), Vector2(62, 35), Vector2(58, 38), Vector2(61, 43)],
	[Vector2(61, 49), Vector2(63, 47), Vector2(63, 43), Vector2(60, 45)],
	[Vector2(54, 36), Vector2(54, 44), Vector2(57, 48), Vector2(62, 49)],
	[Vector2(53, 43), Vector2(57, 37), Vector2(59, 34), Vector2(57, 39)]
]

func jaw_drop_pos(cell: Vector2i) -> Vector2:
	# Pixel retenu à 1× sur chaque frame ; jamais attaché au poignet ni à l’œil.
	return JAW_PIXELS[cell.y][cell.x] - PIVOT

func _draw_jaw_drips(cell: Vector2i) -> void:
	var jaw := jaw_drop_pos(cell)
	var dark := Color("#6a2633")
	var fresh := Color("#bb4b48")
	draw_line(jaw + Vector2(-4, -5), jaw + Vector2(-1, -2), dark, 2.0)
	draw_rect(Rect2(jaw + Vector2(-2, -2), Vector2(4, 2)), dark)
	draw_rect(Rect2(jaw + Vector2(-1, -2), Vector2(2, 1)), fresh)
	draw_rect(Rect2(jaw + Vector2(1, -1), Vector2(1, 2)), dark)
	# Effet visuel uniquement, aucune trace permanente ni zone de dégâts.
	var beat := fposmod(_clock, 0.69)
	if beat < 0.23:
		draw_rect(Rect2(jaw, Vector2(1, minf(1.0 + floorf(beat * 10.0), -jaw.y))), fresh)
	else:
		var age := beat - 0.23
		var y := (jaw.y + 2.0 + age * 10.0 + age * age * 71.0)
		if y < -0.5:
			draw_rect(Rect2(jaw.x, floorf(y), 1.0, 2.0), fresh)
			draw_rect(Rect2(jaw.x, floorf(y) + 1.0, 1.0, 1.0), dark)
	var second := fposmod(_clock + 0.32, 1.09)
	if second < 0.28:
		var y2 := jaw.y + 1.0 + second * second * 120.0
		if y2 < -1.0:
			draw_rect(Rect2(jaw.x - 3.0, floorf(y2), 1.0, 1.0), dark)

func _draw_telegraphs() -> void:
	if phase == Phase.WINDUP:
		super._draw_telegraphs()
	elif phase == Phase.ACTIVE and current == balayage:
		var low := to_local(Vector2(_attack_area.position.x, FLOOR - 2.0))
		var high := to_local(Vector2(_attack_area.end.x, FLOOR - 2.0))
		var mid := (low + high) * 0.5
		var points := PackedVector2Array([low, low.lerp(mid, 0.55) - Vector2(0, 7),
			mid - Vector2(0, 10), mid.lerp(high, 0.45) - Vector2(0, 8), high])
		draw_polyline(points, Color("#6a2633"), 3.0)
		draw_polyline(points, Color("#e6bc9a"), 1.0)
	elif phase == Phase.ACTIVE and current == bond:
		var end := to_local(Vector2(clampf(global_position.x - float(facing) * 18.0, (LEFT + encounter_offset_x), (RIGHT + encounter_offset_x)), FLOOR - 2.0))
		var start := to_local(Vector2(clampf(global_position.x - float(facing) * 33.0, (LEFT + encounter_offset_x), (RIGHT + encounter_offset_x)), FLOOR - 2.0))
		draw_line(start, end, Color("#a27d65"), 2.0)


# --- Jeu à deux : affichage chez l'invité ------------------------------------
func net_type() -> StringName:
	return &"cabane_predateur"

func attack_by_id(id: StringName) -> AttackSpec:
	if id == bond.id:
		return bond
	if id == balayage.id:
		return balayage
	return null

func net_state() -> Dictionary:
	var s := super.net_state()
	s["al"] = alerted
	s["rv"] = reveal
	s["ox"] = encounter_offset_x
	s["aa"] = _attack_area
	s["vis"] = visible  # caché tant que l'équipe n'est pas entrée dans la cabane
	return s

func apply_net_state(s: Dictionary) -> void:
	alerted = bool(s.get("al", alerted))
	reveal = float(s.get("rv", reveal))
	encounter_offset_x = float(s.get("ox", encounter_offset_x))
	_attack_area = s.get("aa", _attack_area)
	visible = bool(s.get("vis", visible))
	super.apply_net_state(s)
