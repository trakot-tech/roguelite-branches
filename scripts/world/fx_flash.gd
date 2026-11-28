class_name FxFlash
extends Node2D
## Signe visuel très court d'une synergie (J5-c) : anneau de détonation ou traits d'éclats.
## Purement visuel ; créé par l'hôte, répliqué pour que l'invité voie la même chose.

const LIFE: float = 0.3

var kind: StringName = &"detonation"
var points: Array = []
var life: float = LIFE


func setup(p_kind: StringName, p_points: Array) -> void:
	kind = p_kind
	points = p_points


func _ready() -> void:
	add_to_group(Combat.NET_ENTITY_GROUP)
	z_index = 8


func _process(delta: float) -> void:
	life -= delta
	queue_redraw()
	if life <= 0.0 and process_mode != Node.PROCESS_MODE_DISABLED:
		queue_free()


func _draw() -> void:
	if points.is_empty():
		return
	var a: float = clampf(life / LIFE, 0.0, 1.0)
	match GameSettings.effects_mode:
		1:
			a *= 0.6
		2:
			a = 0.45  # fixe, sans éclat : le signe reste lisible
	var o: Vector2 = to_local(points[0])
	if kind == &"detonation":
		draw_arc(o, 10.0 + 16.0 * (1.0 - a), 0.0, TAU, 20, Color(0.8, 0.5, 1.0, a), 2.0)
		draw_arc(o, 6.0, 0.0, TAU, 12, Color(1, 1, 1, a), 1.0)
	else:
		for i: int in range(1, points.size()):
			draw_line(o, to_local(points[i]), Color(0.9, 0.95, 1.0, a), 1.5)
		draw_circle(o, 4.0, Color(0.9, 0.95, 1.0, a))


func net_type() -> StringName:
	return &"fx_flash"


func net_state() -> Dictionary:
	return {"k": kind, "pts": points, "l": snappedf(life, 0.05)}


func apply_net_state(s: Dictionary) -> void:
	kind = s["k"]
	points = s["pts"]
	life = s["l"]
	queue_redraw()
