class_name Breakable
extends StaticBody2D
## Bloc fragile PROVISOIRE (propriété générique du terrain) : plein comme un mur — il arrête
## déplacements et projectiles — jusqu'à ce qu'un coup d'impact suffisant le brise
## (`Combat.impact(source, zone, force)` avec force ≥ `resistance`). Aucune règle propre à un boss : toute source d'impact
## (chef, future relique, explosion…) agit pareil. Remis en état au rechargement du secteur.
## État décidé par l'hôte, répliqué à l'invité (la prédiction de l'invité en dépend).

signal broken(block: Breakable)

const COLOR := Color(0.5, 0.47, 0.42)

var rect: Rect2
var resistance: int = 3
var _shape := CollisionShape2D.new()


func _init() -> void:
	disable_mode = CollisionObject2D.DISABLE_MODE_KEEP_ACTIVE  # avant toute entrée dans l'arbre


func setup(p_rect: Rect2, p_resistance: int) -> void:
	rect = p_rect
	resistance = p_resistance


func _ready() -> void:
	collision_layer = Combat.WORLD_MASK
	collision_mask = 0
	add_to_group(Combat.NET_ENTITY_GROUP)
	add_to_group(&"breakables")
	# Chez l'invité, les entités répliquées sont en PROCESS_MODE_DISABLED : par défaut un corps
	# désactivé est RETIRÉ de la physique. Le bloc doit rester solide (la prédiction en dépend).
	disable_mode = CollisionObject2D.DISABLE_MODE_KEEP_ACTIVE
	var box := RectangleShape2D.new()
	box.size = rect.size
	_shape.shape = box
	_shape.position = rect.get_center()
	add_child(_shape)
	queue_redraw()


## Impact reçu (hôte) : brise le bloc si la force atteint sa résistance. Retourne vrai si brisé.
func receive_impact(force: int) -> bool:
	if force < resistance or is_queued_for_deletion():
		return false
	collision_layer = 0
	broken.emit(self)
	Sfx.play(&"break")
	queue_free()
	return true


func _draw() -> void:
	draw_rect(rect, COLOR)
	draw_rect(rect, COLOR.darkened(0.5), false, 1.0)
	# Fissures : lisibles à l'œil comme « ce bloc peut céder » (plus il résiste, moins il est fissuré).
	var cracks: int = maxi(4 - resistance, 1) + 1
	for i: int in cracks:
		var y: float = rect.position.y + rect.size.y * (i + 1) / float(cracks + 1)
		draw_line(Vector2(rect.position.x + 2, y - 3), Vector2(rect.get_center().x, y + 2), COLOR.darkened(0.55), 1.0)
		draw_line(Vector2(rect.get_center().x, y + 2), Vector2(rect.end.x - 2, y - 1), COLOR.darkened(0.55), 1.0)


func net_type() -> StringName:
	return &"breakable"


func net_state() -> Dictionary:
	return {"r": rect, "res": resistance}


func apply_net_state(s: Dictionary) -> void:
	if rect != s["r"]:
		rect = s["r"]
		resistance = s["res"]
		if is_node_ready():
			(_shape.shape as RectangleShape2D).size = rect.size
			_shape.position = rect.get_center()
		queue_redraw()
