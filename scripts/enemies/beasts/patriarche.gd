class_name Patriarche
extends Loup
## Mini-chef (V2.7) — le Patriarche, chef de meute : plus grand et plus robuste ; hurle pour appeler deux loups
## (à 75 % et 40 % de ses PV, signal annoncé), et sa meute court plus vite tant qu'il vit.
## Contre-jeu : le hurlement est long (le punir), éliminer la meute ou se concentrer sur lui.

const HOWL_AT: Array[float] = [0.75, 0.4]
const PACK_BOOST: float = 1.2

var howl := AttackSpec.make(&"patriarche_hurlement", &"slam", 0.9, 0.2, 0.8, 0)
var _howls: int = 0
## Loups appelés : ils fuient (disparaissent) quand le Patriarche tombe.
var _called: Array[Beast] = []


func _setup_species() -> void:
	super()
	species = &"patriarche"
	max_hp = 260
	poise = 60
	body_size = Vector2(34, 20)
	body_color = Color(0.4, 0.42, 0.48)
	detect_range = 260.0
	bite.damage = 12
	leap.damage = 15


func attacks() -> Array[AttackSpec]:
	return [bite, leap, howl]


func _pick_attack(d: Vector2) -> AttackSpec:
	if _howls < HOWL_AT.size() and health.hp <= health.max_hp * HOWL_AT[_howls]:
		_howls += 1
		return howl
	return super(d)


func _on_active_start(spec: AttackSpec) -> void:
	if spec != howl:
		super(spec)
		return
	Sfx.play(&"alert", 0.6)
	for side: int in [-1, 1]:
		var w: Beast = Bestiary.create(&"loup")
		w.position = global_position + Vector2(side * 60.0, -4.0)
		get_parent().add_child(w)
		_called.append(w)


func _think(delta: float) -> void:
	super(delta)
	for node: Node in get_tree().get_nodes_in_group(&"beasts"):
		var w := node as Loup
		if w != null and w != self and not w.has_meta(&"pack_boost") and w.global_position.distance_to(global_position) < 300.0:
			w.set_meta(&"pack_boost", true)
			w.move_speed *= PACK_BOOST


func _die() -> void:
	for w: Beast in _called:
		if is_instance_valid(w) and w.is_alive():
			w.queue_free()
	_called.clear()
	super()


func telegraph_rects() -> Array[Rect2]:
	if current == howl:
		return [Rect2(global_position + Vector2(-70, -40), Vector2(140, 40))]
	return super()


func _draw_species(col: Color) -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.4, 1.4))
	super(col)
	draw_set_transform(Vector2.ZERO)
	draw_string(GameSettings.BODY_FONT, Vector2(-24, -body_size.y - 18.0), "Patriarche", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 0.85, 0.5))
