class_name RatGeant
extends Beast
## Rat géant (palier nature) : faible, vif, attaque en groupe et encercle ; fuit quand la meute est décimée.
## Contre-jeu : attaques de zone, ne pas se laisser encercler.

const FLEE_PACK: int = 2

var bite := AttackSpec.make(&"rat_morsure", &"melee", 0.3, 0.08, 0.35, 4)
var _fleeing: bool = false
## V2.8 : une fuite dure au plus FLEE_MAX secondes, puis le rat fait face (sinon, en terrain ouvert, il fuyait sans fin).
const FLEE_MAX: float = 2.5
var _flee_time: float = 0.0
var _fled: bool = false


func _setup_species() -> void:
	species = &"rat_geant"
	max_hp = 16
	move_speed = 115.0
	poise = 6
	body_size = Vector2(14, 9)
	body_color = Color(0.42, 0.37, 0.33)
	bite.knockback = Vector2(80, -60)
	detect_range = 210.0
	attack_rest = 0.5


func attacks() -> Array[AttackSpec]:
	return [bite]


## La fuite se décompte à chaque image, même quand le héros est hors de vue (sinon elle ne finissait jamais).
func _think(delta: float) -> void:
	if _fleeing:
		_flee_time += delta
		if _flee_time >= FLEE_MAX:
			_fleeing = false
			_fled = true
	super(delta)


func _combat(delta: float, d: Vector2) -> void:
	if not _fleeing and not _fled and _pack_size() <= FLEE_PACK and health.hp < health.max_hp:
		_fleeing = true
	if _fleeing:
		facing = -1 if d.x > 0.0 else 1
		var want: float = facing * move_speed
		if is_on_floor() and not _floor_ahead(facing):
			want = 0.0
			_fleeing = false  # acculé : il se retourne et mord
			_fled = true
		velocity.x = move_toward(velocity.x, want, 800.0 * delta)
		return
	super(delta, d)


func _pick_attack(d: Vector2) -> AttackSpec:
	return _pressure_spec_at(d)


func _pressure_spec_at(d: Vector2) -> AttackSpec:
	return bite if absf(d.x) <= 18.0 and absf(d.y) < 20.0 else null


## Encerclement : un rat sur deux vise l'autre côté du héros.
func _preferred_distance() -> float:
	return 12.0


## P04 · M06 [T] : en file, le rat attend à 36 px (sa morsure part de 18 px).
func _pinch_distance() -> float:
	return 36.0


func _pinch_reach() -> float:
	return 18.0


func _pack_size() -> int:
	var n: int = 0
	for node: Node in get_tree().get_nodes_in_group(&"beasts"):
		var b := node as Beast
		if b != null and b.species == species and b.is_alive() and b.global_position.distance_to(global_position) < 240.0:
			n += 1
	return n


func _active_process(_delta: float) -> void:
	hit_heroes_in(front_rect(Vector2(16, 10)))


func telegraph_rects() -> Array[Rect2]:
	return [front_rect(Vector2(16, 10))] if current == bite else []


func _draw_species(col: Color) -> void:
	var f: float = float(facing)
	draw_rect(Rect2(-6, -8, 12, 6), col)
	draw_colored_polygon(PackedVector2Array([Vector2(f * 5, -8), Vector2(f * 10, -5), Vector2(f * 5, -3)]), col)
	draw_circle(Vector2(f * 3, -9), 2.0, col.darkened(0.2))
	draw_line(Vector2(-f * 6, -4), Vector2(-f * 14, -2), Color(0.8, 0.6, 0.6), 1.0)  # queue
	draw_rect(Rect2(f * 7 - 0.5, -7, 1, 1), Color(1, 0.3, 0.3))
	draw_line(Vector2(-3, -2), Vector2(-3, 0), col.darkened(0.3), 2.0)
	draw_line(Vector2(3, -2), Vector2(3, 0), col.darkened(0.3), 2.0)
