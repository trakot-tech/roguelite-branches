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
## Le bonus d'un monstre relié ne se cumule pas (BUG-15) : +20 % qu'il soit relié par un
## ou deux Tisseurs. Le bonus part quand le dernier Tisseur qui le relie le lâche.
const BOOST_META: StringName = &"organica_weavers"

var zap := AttackSpec.make(&"tisseur_choc", &"melee", 0.5, 0.1, 0.6, 5)
var links: Array[Enemy] = []
var _weave_wait: float = 0.0
## Monstres différents déjà reliés (déclencheur de mutation de l'espèce). Relier deux fois
## le même monstre ne compte qu'une fois (BUG-16) : pas de mutation par simple va-et-vient.
var woven: int = 0
var _counted: Dictionary = {}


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
		if other == null or other == self or other is OrganicaWeaver or links.has(other) or not other.is_alive() \
				or not OrganicaBeast.same_room(self, other):
			continue
		if other.global_position.distance_to(global_position) <= LINK_RANGE:
			candidates.append(other)
	candidates.sort_custom(func(a: Enemy, b: Enemy) -> bool:
		return a.global_position.distance_to(global_position) < b.global_position.distance_to(global_position))
	for other: Enemy in candidates:
		if links.size() >= LINK_MAX[stage]:
			break
		links.append(other)
		_boost(other, true)
		var key: int = other.get_instance_id()
		if not _counted.has(key):
			_counted[key] = true
			woven += 1
			act()
	return links.size()


## Ajoute ou retire le lien de ce Tisseur sur un monstre (le bonus ne compte qu'une fois).
func _boost(other: Enemy, on: bool) -> void:
	var holders: Array = other.get_meta(BOOST_META, [])
	var mine: int = get_instance_id()
	if on and not holders.has(mine):
		if holders.is_empty():
			other.damage_mult *= BOOST
		holders.append(mine)
	elif not on and holders.has(mine):
		holders.erase(mine)
		if holders.is_empty():
			other.damage_mult /= BOOST
	other.set_meta(BOOST_META, holders)


func _cut(other) -> void:
	links.erase(other)
	if is_instance_valid(other):
		_boost(other as Enemy, false)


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
	_draw_pilot_live_cue()


func _draw_pilot_live_cue() -> void:
	var center := Vector2(0, -body_size.y / 2.0)
	for other in links:
		if is_instance_valid(other):
			draw_line(center, to_local((other as Enemy).global_position) + Vector2(0, -6), Color("#c3b5f5", 0.7), 1.0)
