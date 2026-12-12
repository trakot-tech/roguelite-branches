class_name OrganicaCrawler
extends OrganicaBeast
## Parasite rampant. Originel : morsure en meute. Muté : bond annoncé en plus.
## Abomination : se divise en 2 petits rampants à sa mort (une seule fois).

const LEAP_TIME: float = 0.4
const LEAP_MIN: float = 56.0
const LEAP_MAX: float = 130.0
const SPLIT_COUNT: int = 2

var bite := AttackSpec.make(&"rampant_morsure", &"melee", 0.35, 0.1, 0.45, 6)
var leap := AttackSpec.make(&"rampant_bond", &"charge", 0.6, LEAP_TIME, 0.6, 9)
## Faux pour les petits nés d'une division : ils ne se divisent pas à leur tour.
var can_split: bool = true
var _split_done: bool = false


func _setup_species() -> void:
	species = &"rampant"
	max_hp = 30
	move_speed = 110.0
	poise = 8
	body_size = Vector2(16, 10)
	body_color = Color("#652532")
	detect_range = 220.0
	attack_rest = 0.8


func attacks() -> Array[AttackSpec]:
	return [bite, leap]


func _pick_attack(d: Vector2) -> AttackSpec:
	if absf(d.x) <= 24.0:
		return bite
	if stage >= OrganicaBestiary.MUTE and absf(d.x) >= LEAP_MIN and absf(d.x) <= LEAP_MAX \
			and absf(d.y) < 30.0 and free_run(facing, absf(d.x)) >= absf(d.x) - 4.0:
		return leap
	return null


func _on_windup_start(spec: AttackSpec) -> void:
	if spec == leap and target != null:
		aim_point = Vector2(target.global_position.x, global_position.y)


func _on_active_start(spec: AttackSpec) -> void:
	if spec == leap:
		velocity = Vector2((aim_point.x - global_position.x) / LEAP_TIME, -170.0)


func _active_process(_delta: float) -> void:
	if current == bite:
		hit_heroes_in(front_rect(Vector2(18, 10)))
	elif current == leap:
		hit_heroes_in(body_hit_rect(3.0))


func telegraph_rects() -> Array[Rect2]:
	if current == bite:
		return [front_rect(Vector2(18, 10))]
	if current == leap:
		var x0: float = minf(global_position.x, aim_point.x) - 10.0
		return [Rect2(x0, global_position.y - 22.0, absf(aim_point.x - global_position.x) + 20.0, 22.0)]
	return []


## Déclencheur « survie » : encaisser un coup et rester en vie.
func receive_hit(info: DamageInfo, source: Node) -> bool:
	var applied: bool = super(info, source)
	if applied and is_alive():
		act()
	return applied


func _die() -> void:
	var first_death: bool = phase != Phase.DEAD
	super()
	if first_death and stage == OrganicaBestiary.ABOMINATION and can_split and not _split_done:
		_split_done = true
		split()


## Crée les petits. Renvoie ceux qui ont été ajoutés à la scène.
func split() -> Array[OrganicaCrawler]:
	var born: Array[OrganicaCrawler] = []
	var parent := get_parent()
	if parent == null:
		return born
	for index: int in range(SPLIT_COUNT):
		var child := OrganicaCrawler.new()
		child.configure(OrganicaBestiary.ORIGINEL, hostility)
		child.can_split = false
		child.max_hp = 12
		child.body_size = Vector2(10, 7)
		child.position = position + Vector2(-10.0 + 20.0 * index, 0)
		child.corpse_on_death = false
		parent.add_child.call_deferred(child)
		born.append(child)
	return born


func _draw_species(col: Color) -> void:
	var f: float = float(facing)
	var half: float = body_size.x / 2.0
	draw_rect(Rect2(-half, -body_size.y, body_size.x, body_size.y * 0.7), col)
	for x: float in [-half + 2.0, 0.0, half - 2.0]:
		draw_line(Vector2(x, -3), Vector2(x + 2.0, 0), col.darkened(0.3), 2.0)
	draw_rect(Rect2(f * (half - 3.0), -body_size.y + 1.0, 2, 2), Color("#c4e66b"))
	if stage >= OrganicaBestiary.ABOMINATION:
		draw_line(Vector2(-half, -body_size.y), Vector2(half, -body_size.y - 3.0), Color("#c4b398"), 1.0)
