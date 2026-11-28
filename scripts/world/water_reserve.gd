class_name WaterReserve
extends Node2D
## Réserve d'eau des défenseurs (placeholder : cuves). Lisible sans texte : niveau d'eau visible,
## baisse à chaque charge emportée. État décidé par l'hôte, affiché chez l'invité.

const SIZE := Vector2(46, 34)

var faction: StringName = &""
var water: int = 4
var capacity: int = 4


func _ready() -> void:
	add_to_group(Combat.NET_ENTITY_GROUP)
	z_index = -1


func setup(p_faction: StringName, p_capacity: int, level: int = -1) -> void:
	faction = p_faction
	capacity = maxi(p_capacity, 1)
	water = capacity if level < 0 else clampi(level, 0, capacity)
	queue_redraw()


## Une charge prélevée par un porteur ; faux si la réserve est vide.
func take() -> bool:
	if water <= 0:
		return false
	water -= 1
	queue_redraw()
	return true


func give_back() -> void:
	water = mini(water + 1, capacity)
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2(-SIZE.x / 2.0, -SIZE.y), SIZE)
	var frame: Color = WorldState.COLORS.get(faction, Color.GRAY).darkened(0.35)
	draw_rect(r, Color(0.12, 0.12, 0.16))
	var level: float = float(water) / float(capacity)
	var fill := Rect2(r.position + Vector2(3, 3 + (SIZE.y - 6) * (1.0 - level)), Vector2(SIZE.x - 6, (SIZE.y - 6) * level))
	draw_rect(fill, Color(0.3, 0.55, 0.95, 0.9))
	for i: int in range(1, capacity):
		var y: float = r.position.y + 3 + (SIZE.y - 6) * float(i) / float(capacity)
		draw_line(Vector2(r.position.x + 3, y), Vector2(r.position.x + 8, y), Color(1, 1, 1, 0.5), 1.0)
	draw_rect(r, frame, false, 2.0)
	draw_rect(Rect2(r.position + Vector2(-3, -4), Vector2(SIZE.x + 6, 4)), frame)
	# Indice PASSIF (dès la première expédition, aucun effet [V] Q168C) : de temps à autre, la
	# surface de l'eau paraît se figer en une fine ligne ambrée, puis rien. Signature PROPRE, sans
	# rapport visuel avec le phénomène « affleurement » (revue J6 : aucun lien suggéré, Q162E).
	var cycle: float = fmod(Time.get_ticks_msec() / 1000.0 + get_instance_id() % 7, 11.0)
	if cycle < 0.35 and water > 0:
		var a: float = 0.45 * sin(cycle / 0.35 * PI)
		var surface_y: float = fill.position.y + 1.0
		draw_line(Vector2(fill.position.x + 2, surface_y), Vector2(fill.end.x - 2, surface_y), Color(0.95, 0.72, 0.35, a), 1.0)


func _process(_delta: float) -> void:
	queue_redraw()


func net_type() -> StringName:
	return &"reserve"


func net_state() -> Dictionary:
	return {"p": global_position, "fa": faction, "w": water, "c": capacity}


func apply_net_state(s: Dictionary) -> void:
	global_position = s["p"]
	faction = s["fa"]
	water = s["w"]
	capacity = s["c"]
	queue_redraw()
