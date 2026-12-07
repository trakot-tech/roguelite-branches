class_name OrganicaWeaver
extends OrganicaBeast
## Tisseur nerveux : relie des monstres proches par des nerfs ; chaque monstre relié
## fait 20 % de dégâts en plus tant que le Tisseur vit. Il relie 1 monstre (Originel),
## 2 (Muté) ou 3 (Abomination). Le tuer coupe tous les liens : c'est la cible prioritaire.
## Il fuit le contact et frappe d'un petit choc.

const LINK_RANGE: float = 180.0
const BOOST: float = 1.2
const LINK_MAX: Array[int] = [1, 2, 3]
const WEAVE_EVERY: float = 0.5

var zap := AttackSpec.make(&"tisseur_choc", &"melee", 0.5, 0.1, 0.6, 5)
var links: Array[Enemy] = []
var _weave_wait: float = 0.0
## Liens créés (déclencheur de mutation de l'espèce).
var woven: int = 0


func _setup_species() -> void:
	species = &"tisseur"
	max_hp = 30
	move_speed = 75.0
	poise = 10
	body_size = Vector2(14, 14)
	body_color = Color("#9272d1")
	detect_range = 240.0
	attack_rest = 1.0


func attacks() -> Array[AttackSpec]:
	return [zap]


func _pick_attack(d: Vector2) -> AttackSpec:
	if absf(d.x) <= 22.0 and absf(d.y) < 24.0:
		return zap
	return null


func _preferred_distance() -> float:
	return 90.0


func _think(delta: float) -> void:
	_weave_wait -= delta
	if _weave_wait <= 0.0:
		_weave_wait = WEAVE_EVERY
		weave()
	super(delta)


## Relâche les liens perdus, puis relie les monstres les plus proches. Renvoie le nombre de liens.
func weave() -> int:
	# Un monstre relié peut avoir été supprimé de la scène : boucle sans type exprès.
	for other in links.duplicate():
		if not is_instance_valid(other) or not (other as Enemy).is_alive() \
				or (other as Enemy).global_position.distance_to(global_position) > LINK_RANGE * 1.5:
			_cut(other)
	if not is_alive():
		return 0
	var candidates: Array[Enemy] = []
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		var other := node as Enemy
		if other == null or other == self or other is OrganicaWeaver or links.has(other) or not other.is_alive():
			continue
		if other.global_position.distance_to(global_position) <= LINK_RANGE:
			candidates.append(other)
	candidates.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		return a.global_position.distance_to(global_position) < b.global_position.distance_to(global_position))
	for other: Enemy in candidates:
		if links.size() >= LINK_MAX[stage]:
			break
		links.append(other)
		other.damage_mult *= BOOST
		woven += 1
		act()
	return links.size()


func _cut(other) -> void:
	links.erase(other)
	if is_instance_valid(other):
		other.damage_mult /= BOOST


func cut_all() -> void:
	for other in links.duplicate():
		_cut(other)


func _die() -> void:
	cut_all()
	super()


func _exit_tree() -> void:
	cut_all()


func _active_process(_delta: float) -> void:
	if current == zap:
		hit_heroes_in(front_rect(Vector2(18, 14)))


func telegraph_rects() -> Array[Rect2]:
	if current == zap:
		return [front_rect(Vector2(18, 14))]
	return []


func _draw_species(col: Color) -> void:
	var center := Vector2(0, -body_size.y / 2.0)
	draw_circle(center, body_size.x / 2.0, col)
	for other in links:
		if is_instance_valid(other):
			draw_line(center, to_local((other as Enemy).global_position) + Vector2(0, -6), Color("#c3b5f5", 0.7), 1.0)
