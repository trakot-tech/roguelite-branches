class_name OrganicaDevourer
extends OrganicaBeast
## Dévoreur cellulaire : mange les cadavres proches pour se soigner. Originel : +25 %
## de ses PV par cadavre. Muté : chaque repas ajoute aussi 10 % de dégâts (3 repas au plus).
## Abomination : +40 % de PV par cadavre. Tuer les monstres loin de lui le prive de repas.

const EAT_RANGE: float = 36.0
const HEAL: Array[float] = [0.25, 0.25, 0.40]
const MEAL_BOOST: float = 1.1
const MEAL_BOOST_MAX: int = 3

var bite := AttackSpec.make(&"devoreur_morsure", &"melee", 0.45, 0.1, 0.6, 9)
var meals: int = 0
const LOOK_EVERY: float = 0.2
var _look_wait: float = 0.0


func _setup_species() -> void:
	species = &"devoreur"
	max_hp = 56
	move_speed = 70.0
	poise = 20
	body_size = Vector2(22, 18)
	body_color = Color("#513344")
	detect_range = 220.0
	attack_rest = 0.9


func attacks() -> Array[AttackSpec]:
	return [bite]


func _pick_attack(d: Vector2) -> AttackSpec:
	if absf(d.x) <= 26.0 and absf(d.y) < 26.0:
		return bite
	return null


func _think(delta: float) -> void:
	_look_wait -= delta
	if current == null and is_alive() and _look_wait <= 0.0:
		_look_wait = LOOK_EVERY
		eat_nearby()
	super(delta)


## Mange le cadavre le plus proche à portée. Renvoie les PV rendus, ou -1 sans repas.
func eat_nearby() -> int:
	var best: OrganicaCorpse = null
	for node: Node in get_tree().get_nodes_in_group(&"organica_corpses"):
		var corpse := node as OrganicaCorpse
		if corpse == null or corpse.eaten or corpse.is_queued_for_deletion() or not OrganicaBeast.same_room(self, corpse):
			continue
		var gap: float = corpse.global_position.distance_to(global_position)
		if gap <= EAT_RANGE and (best == null or gap < best.global_position.distance_to(global_position)):
			best = corpse
	if best == null or not best.consume(monster_id):
		return -1
	meals += 1
	act()
	if stage >= OrganicaBestiary.MUTE and meals <= MEAL_BOOST_MAX:
		damage_mult *= MEAL_BOOST
	var before: int = health.hp
	health.hp = mini(health.max_hp, health.hp + maxi(1, roundi(health.max_hp * HEAL[stage])))
	return health.hp - before


## Son propre cadavre ne sert à personne : il a déjà tout mangé.
func leaves_corpse() -> bool:
	return false


func _active_process(_delta: float) -> void:
	if current == bite:
		hit_heroes_in(front_rect(Vector2(22, 16)))


func telegraph_rects() -> Array[Rect2]:
	if current == bite:
		return [front_rect(Vector2(22, 16))]
	return []


func _draw_species(col: Color) -> void:
	var half: float = body_size.x / 2.0 + minf(meals, MEAL_BOOST_MAX)
	draw_rect(Rect2(-half, -body_size.y, half * 2.0, body_size.y), col)
	draw_rect(Rect2(facing * (half - 6.0) - 3.0, -body_size.y * 0.6, 8, 4), Color("#0d0b12"))


func _visual_size() -> Vector2:
	var x := 1.0 + 2.0 * minf(meals, MEAL_BOOST_MAX) / body_size.x
	return Vector2(x, 1.0)
