class_name OrganicaBrooder
extends OrganicaBeast
## Génitrice : lente, elle pond des rampants pendant le combat, toutes les 5 s.
## Elle garde au plus 1 petit vivant (Originel), 2 (Muté) ou 3 (Abomination).
## En Abomination, ses petits naissent déjà Mutés. Elle se défend par un coup de queue.

const LAY_EVERY: float = 5.0
const BROOD_MAX: Array[int] = [1, 2, 3]

var tail := AttackSpec.make(&"genitrice_queue", &"melee", 0.6, 0.15, 0.7, 10)
var _brood: Array[OrganicaCrawler] = []
var _lay_wait: float = LAY_EVERY
## Œufs pondus (déclencheur de mutation de l'espèce).
var laid: int = 0


func _setup_species() -> void:
	species = &"genitrice"
	max_hp = 64
	move_speed = 35.0
	poise = 26
	body_size = Vector2(28, 20)
	body_color = Color("#d26b70")
	detect_range = 240.0
	attack_rest = 1.1


func attacks() -> Array[AttackSpec]:
	return [tail]


func _pick_attack(d: Vector2) -> AttackSpec:
	if absf(d.x) <= 30.0 and absf(d.y) < 28.0:
		return tail
	return null


func _think(delta: float) -> void:
	if _engaged and is_alive():
		_lay_wait -= delta
		if _lay_wait <= 0.0:
			_lay_wait = LAY_EVERY
			lay_egg()
	super(delta)


## Les petits morts sont supprimés de la scène 0,5 s après leur mort : on vérifie
## qu'un élément existe encore avant de s'en servir (boucles sans type exprès).
func brood_alive() -> int:
	var alive: int = 0
	for child in _brood:
		if is_instance_valid(child) and (child as OrganicaCrawler).is_alive():
			alive += 1
	return alive


## Pond un rampant à côté d'elle. Renvoie null si la limite de petits vivants est atteinte.
func lay_egg() -> OrganicaCrawler:
	var parent := get_parent()
	if parent == null or not is_alive() or brood_alive() >= BROOD_MAX[stage]:
		return null
	var kept: Array[OrganicaCrawler] = []
	for old in _brood:
		if is_instance_valid(old) and (old as OrganicaCrawler).is_alive():
			kept.append(old as OrganicaCrawler)
	_brood = kept
	var child := OrganicaCrawler.new()
	var child_stage: int = OrganicaBestiary.MUTE if stage >= OrganicaBestiary.ABOMINATION else OrganicaBestiary.ORIGINEL
	child.configure(child_stage, hostility)
	child.can_split = false
	# Les petits ne laissent pas de cadavre : sinon un Dévoreur voisin se soignerait sans fin.
	child.corpse_on_death = false
	child.position = position + Vector2(-facing * (body_size.x / 2.0 + 6.0), 0)
	parent.add_child(child)
	_brood.append(child)
	laid += 1
	act()
	return child


func _active_process(_delta: float) -> void:
	if current == tail:
		hit_heroes_in(front_rect(Vector2(26, 14)))


func telegraph_rects() -> Array[Rect2]:
	if current == tail:
		return [front_rect(Vector2(26, 14))]
	return []


func _draw_species(col: Color) -> void:
	var half: float = body_size.x / 2.0
	draw_rect(Rect2(-half, -body_size.y, body_size.x, body_size.y), col.darkened(0.2))
	for x: float in [-half + 6.0, 0.0, half - 6.0]:
		draw_circle(Vector2(x, -body_size.y * 0.4), 3.0, Color("#e6d9bd"))
