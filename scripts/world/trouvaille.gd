class_name Trouvaille
extends Node2D
## Opportunité PROVISOIRE (« trouvaille ») : objet facultatif, souvent sur un détour.
## Récompense INDIVIDUELLE [V] : chaque joueur la ramasse pour lui-même ; elle reste visible
## pour celui qui ne l'a pas encore prise. Aucun effet de jeu en J3 (simple décompte par joueur,
## fondation des futures découvertes / indices / déblocages).

signal collected(slot: int)

const RADIUS: float = 14.0

## Joueur affiché localement (pour griser une trouvaille déjà prise par SOI).
static var local_slot: int = 1

## Slots des joueurs qui l'ont ramassée.
var collected_by: Dictionary = {}
var active: bool = true

var _clock: float = 0.0


func _ready() -> void:
	add_to_group(Combat.NET_ENTITY_GROUP)
	process_physics_priority = Combat.PRIORITY_ENEMY


func _physics_process(delta: float) -> void:
	_clock += delta
	queue_redraw()
	if not active:
		return
	for node: Node in get_tree().get_nodes_in_group(&"heroes"):
		var h := node as Hero
		if h == null or h.is_dead() or collected_by.has(h.player_slot):
			continue
		if (h.global_position + Vector2(0, -12)).distance_to(global_position + Vector2(0, -8)) <= RADIUS:
			collected_by[h.player_slot] = true
			collected.emit(h.player_slot)


func _draw() -> void:
	var taken: bool = collected_by.has(local_slot)
	var bob: float = 0.0 if taken else roundf(sin(_clock * 3.0) * 2.0)
	var c := Vector2(0, -10 + bob)
	var col := Color(1, 0.9, 0.45) if not taken else Color(0.6, 0.6, 0.6, 0.35)
	var pts := PackedVector2Array([c + Vector2(0, -6), c + Vector2(5, 0), c + Vector2(0, 6), c + Vector2(-5, 0)])
	draw_colored_polygon(pts, col)
	draw_polyline(pts + PackedVector2Array([pts[0]]), Color(1, 1, 1, 0.8 if not taken else 0.3), 1.0)


func net_type() -> StringName:
	return &"trouvaille"


func net_state() -> Dictionary:
	return {"p": global_position, "cb": collected_by.keys()}


func apply_net_state(s: Dictionary) -> void:
	global_position = s["p"]
	collected_by.clear()
	for slot: int in s["cb"]:
		collected_by[slot] = true
	queue_redraw()
