class_name OrganicaEye
extends OrganicaBeast
## Œil sentinelle, fixé à sa paroi. Originel : alerte les monstres proches.
## Muté : rayon horizontal annoncé. Abomination : rayon plus long.

const ALERT_RANGE: float = 200.0
## Portée de vue donnée aux monstres alertés.
const ALERTED_RANGE: float = 320.0
const RAY_HEIGHT: float = 10.0
const RAY_LENGTH: Array[float] = [0.0, 200.0, 300.0]

var ray := AttackSpec.make(&"oeil_rayon", &"volley", 0.9, 0.25, 0.9, 10)


func _setup_species() -> void:
	species = &"oeil"
	max_hp = 34
	move_speed = 0.0
	poise = 20
	body_size = Vector2(16, 16)
	body_color = Color("#9272d1")
	detect_range = 260.0
	attack_rest = 1.4


func attacks() -> Array[AttackSpec]:
	return [ray]


func _pick_attack(d: Vector2) -> AttackSpec:
	if stage < OrganicaBestiary.MUTE or absf(d.y) > 24.0:
		return null
	return ray if absf(d.x) <= RAY_LENGTH[stage] else null


## Alerte : en repérant un héros, les monstres proches prennent la même cible.
func _on_engage() -> void:
	super()
	alert_allies()


## Renvoie le nombre de monstres alertés.
func alert_allies() -> int:
	if target == null:
		return 0
	var alerted: int = 0
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		var other := node as Enemy
		if other == null or other == self or not other.is_alive():
			continue
		if other.global_position.distance_to(global_position) > ALERT_RANGE or not OrganicaBeast.same_room(self, other):
			continue
		other.target = target
		# Ce qui fait attaquer une bête, c'est sa portée de vue : l'alerte l'élargit,
		# comme quand elle est touchée de loin (Beast.receive_hit).
		var beast := other as Beast
		if beast != null:
			beast.detect_range = maxf(beast.detect_range, ALERTED_RANGE)
		alerted += 1
	if alerted > 0:
		act()
	return alerted


func ray_rect() -> Rect2:
	var length: float = RAY_LENGTH[stage]
	var center_y: float = global_position.y - body_size.y / 2.0
	var x0: float = global_position.x if facing > 0 else global_position.x - length
	return Rect2(x0, center_y - RAY_HEIGHT / 2.0, length, RAY_HEIGHT)


func _active_process(_delta: float) -> void:
	if current == ray:
		hit_heroes_in(ray_rect())


func telegraph_rects() -> Array[Rect2]:
	if current == ray:
		return [ray_rect()]
	return []


func _draw_species(col: Color) -> void:
	var center := Vector2(0, -body_size.y / 2.0)
	draw_circle(center, body_size.x / 2.0, Color("#e6d9bd"))
	draw_circle(center + Vector2(facing * 2.0, 0), body_size.x / 4.0, col)
	draw_circle(center + Vector2(facing * 3.0, 0), 1.5, Color("#0d0b12"))
