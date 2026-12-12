class_name OrganicaMaw
extends OrganicaBeast
## Gueule murale, fixée à sa paroi. Originel : morsure surprise au contact.
## Muté : langue qui attrape un héros jusqu'à 90 px et le tire vers elle.
## Abomination : quand elle mord, les autres Gueules à moins de 240 px mordent aussi.

const TONGUE_LENGTH: float = 90.0
const TONGUE_HEIGHT: float = 8.0
const PULL: float = 160.0
const LINK_RANGE: float = 240.0

var bite := AttackSpec.make(&"gueule_morsure", &"melee", 0.45, 0.1, 0.6, 10)
var tongue := AttackSpec.make(&"gueule_langue", &"volley", 0.7, 0.15, 0.7, 5)
## Vrai pendant une morsure entraînée par une autre Gueule : elle ne relance pas
## l'écho, sinon la morsure se propagerait de proche en proche dans toute la salle.
var _echoed: bool = false


func _setup_species() -> void:
	species = &"gueule"
	max_hp = 44
	move_speed = 0.0
	poise = 30
	body_size = Vector2(22, 18)
	body_color = Color("#a13c49")
	detect_range = 160.0
	attack_rest = 1.0


func attacks() -> Array[AttackSpec]:
	return [bite, tongue]


func _pick_attack(d: Vector2) -> AttackSpec:
	if absf(d.y) > 24.0:
		return null
	if absf(d.x) <= 26.0:
		return bite
	if stage >= OrganicaBestiary.MUTE and absf(d.x) <= TONGUE_LENGTH:
		return tongue
	return null


func tongue_rect() -> Rect2:
	var x0: float = global_position.x if facing > 0 else global_position.x - TONGUE_LENGTH
	return Rect2(x0, global_position.y - body_size.y / 2.0 - TONGUE_HEIGHT / 2.0, TONGUE_LENGTH, TONGUE_HEIGHT)


func _on_windup_start(spec: AttackSpec) -> void:
	if spec == bite and stage >= OrganicaBestiary.ABOMINATION and not _echoed:
		echo_bite()
	_echoed = false


## Bouches liées : les autres Gueules proches et prêtes mordent en même temps.
## Renvoie le nombre de Gueules entraînées.
func echo_bite() -> int:
	var joined: int = 0
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		var other := node as OrganicaMaw
		# Seulement une Gueule au repos et prête : jamais une Gueule étourdie par le joueur.
		if other == null or other == self or not other.is_alive() or other.current != null \
				or other.phase != Enemy.Phase.IDLE or other._rest > 0.0:
			continue
		if other.global_position.distance_to(global_position) > LINK_RANGE or not OrganicaBeast.same_room(self, other):
			continue
		other._echoed = true
		other.start_attack(other.bite)
		joined += 1
	return joined


func _active_process(_delta: float) -> void:
	if current == bite:
		if hit_heroes_in(front_rect(Vector2(24, 16))) > 0:
			act()
	elif current == tongue:
		var zone: Rect2 = tongue_rect()
		for node: Node in get_tree().get_nodes_in_group(&"heroes"):
			var hero := node as Hero
			if hero == null or hero.is_dead() or not hero._body_rect().intersects(zone) or (_isolated_target_world and not _same_target_world(hero)):
				continue
			hero.velocity.x = -facing * PULL
		if hit_heroes_in(zone) > 0:
			act()


func telegraph_rects() -> Array[Rect2]:
	if current == bite:
		return [front_rect(Vector2(24, 16))]
	if current == tongue:
		return [tongue_rect()]
	return []


func _draw_species(col: Color) -> void:
	var half: float = body_size.x / 2.0
	draw_rect(Rect2(-half, -body_size.y, body_size.x, body_size.y), col.darkened(0.3))
	draw_rect(Rect2(-half + 3.0, -body_size.y * 0.65, body_size.x - 6.0, body_size.y * 0.3), Color("#0d0b12"))
	for x: float in [-half + 5.0, 0.0, half - 5.0]:
		draw_line(Vector2(x, -body_size.y * 0.65), Vector2(x, -body_size.y * 0.5), Color("#e6d9bd"), 2.0)
