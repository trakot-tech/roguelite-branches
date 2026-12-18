class_name OrganicaAssimilated
extends OrganicaBeast
## Assimilé : apprend les techniques des héros. Originel : griffe au contact.
## Muté : il retient la dernière technique qui l'a touché ; elle ne lui fait plus que moitié dégâts.
## Abomination : il en retient 2. Changer de technique suffit à le contrer.

const LEARNED_PASS: float = 0.5

var claw := AttackSpec.make(&"assimile_griffe", &"melee", 0.4, 0.1, 0.5, 9)
var learned: Array[StringName] = []
## Toutes les techniques qui l'ont déjà touché (déclencheur de mutation de l'espèce).
var seen: Array[StringName] = []


func _setup_species() -> void:
	species = &"assimile"
	max_hp = 48
	move_speed = 80.0
	poise = 16
	body_size = Vector2(16, 24)
	body_color = Color("#59428a")
	detect_range = 230.0
	attack_rest = 0.8


func attacks() -> Array[AttackSpec]:
	return [claw]


func _pick_attack(d: Vector2) -> AttackSpec:
	if absf(d.x) <= 24.0 and absf(d.y) < 28.0:
		return claw
	return null


## Nombre de techniques retenues : 0, 1 ou 2 selon le stade.
func memory_size() -> int:
	return stage


func receive_hit(info: DamageInfo, source: Node) -> bool:
	if info == null:
		return super(info, source)
	var hit: DamageInfo = info
	if learned.has(info.ability_id):
		hit = info.copy()
		hit.amount = maxi(1, int(floor(info.amount * LEARNED_PASS)))
	var applied: bool = super(hit, source)
	if applied:
		learn(info.ability_id)
	return applied


## Déclencheur « technique » : chaque technique jamais vue qui le touche compte,
## même s'il ne peut pas encore la retenir (Originel).
func learn(ability: StringName) -> void:
	if ability == &"":
		return
	if not seen.has(ability):
		seen.append(ability)
		act()
	if memory_size() == 0:
		return
	learned.erase(ability)
	learned.append(ability)
	while learned.size() > memory_size():
		learned.remove_at(0)


func _active_process(_delta: float) -> void:
	if current == claw:
		hit_heroes_in(front_rect(Vector2(20, 18)))


func telegraph_rects() -> Array[Rect2]:
	if current == claw:
		return [front_rect(Vector2(20, 18))]
	return []


func _draw_species(col: Color) -> void:
	var half: float = body_size.x / 2.0
	draw_rect(Rect2(-half, -body_size.y, body_size.x, body_size.y), col)
	_draw_pilot_live_cue()


func _draw_pilot_live_cue() -> void:
	var half: float = body_size.x / 2.0
	for index: int in range(learned.size()):
		draw_rect(Rect2(-half + 2.0 + index * 5.0, -body_size.y + 2.0, 3, 3), Color("#c3b5f5"))
