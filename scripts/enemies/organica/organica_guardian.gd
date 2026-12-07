class_name OrganicaGuardian
extends OrganicaBeast
## Gardien de chair, lent et lourd. Originel : coup lourd annoncé devant lui.
## Muté : armure qui divise les dégâts par 2, sauf pendant sa récupération.
## Abomination : des bras en plus frappent aussi derrière lui.

const ARMOR_PASS: float = 0.5
const SLAM_SIZE := Vector2(30, 22)

var slam := AttackSpec.make(&"gardien_coup", &"slam", 0.8, 0.15, 0.8, 14)


func _setup_species() -> void:
	species = &"gardien"
	max_hp = 70
	move_speed = 45.0
	poise = 40
	body_size = Vector2(24, 30)
	body_color = Color("#89775d")
	detect_range = 200.0
	attack_rest = 1.0


func attacks() -> Array[AttackSpec]:
	return [slam]


func _pick_attack(d: Vector2) -> AttackSpec:
	if absf(d.x) <= 30.0 and absf(d.y) < 30.0:
		return slam
	return null


func armored() -> bool:
	return stage >= OrganicaBestiary.MUTE and phase != Phase.RECOVERY \
		and phase != Phase.STAGGER and phase != Phase.DEAD


## Déclencheur « protection » : encaisser un coup et tenir debout.
func receive_hit(info: DamageInfo, source: Node) -> bool:
	var hit: DamageInfo = info
	if armored() and info != null:
		hit = info.copy()
		hit.amount = maxi(1, int(floor(info.amount * ARMOR_PASS)))
	var applied: bool = super(hit, source)
	if applied and is_alive():
		act()
	return applied


func slam_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = [front_rect(SLAM_SIZE)]
	if stage >= OrganicaBestiary.ABOMINATION:
		var front: Rect2 = rects[0]
		var back_x: float = 2.0 * global_position.x - front.end.x
		rects.append(Rect2(back_x, front.position.y, front.size.x, front.size.y))
	return rects


func _active_process(_delta: float) -> void:
	if current == slam:
		for zone: Rect2 in slam_rects():
			hit_heroes_in(zone)


func telegraph_rects() -> Array[Rect2]:
	if current == slam:
		return slam_rects()
	return []


func _draw_species(col: Color) -> void:
	var half: float = body_size.x / 2.0
	draw_rect(Rect2(-half, -body_size.y, body_size.x, body_size.y), col)
	if stage >= OrganicaBestiary.MUTE:
		draw_rect(Rect2(-half, -body_size.y, body_size.x, 6), Color("#c4b398"))
	draw_line(Vector2(facing * half, -body_size.y * 0.6), Vector2(facing * (half + 8.0), -6), col.darkened(0.2), 5.0)
	if stage >= OrganicaBestiary.ABOMINATION:
		draw_line(Vector2(-facing * half, -body_size.y * 0.6), Vector2(-facing * (half + 8.0), -6), col.darkened(0.2), 5.0)
