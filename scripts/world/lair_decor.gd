class_name LairDecor
extends Node2D
## Détails du repaire qui varient selon l'occupant (le lieu, lui, ne change pas) — PROVISOIRE :
## étendards aux couleurs de la communauté du chef et jarres d'eau = réserve réelle de cette
## communauté dans le monde (lecture de l'état du monde, sans texte). Purement visuel.

var faction: StringName = &""
var water: int = 0
var width: float = 640.0
var _jar: Texture2D  # référence gardée (sinon texture libérée = blanc)


func setup(p_faction: StringName, p_water: int, p_width: float) -> void:
	faction = p_faction
	water = p_water
	width = p_width


func _ready() -> void:
	add_to_group(Combat.NET_ENTITY_GROUP)
	z_index = -5
	queue_redraw()


func _draw() -> void:
	_jar = SectorDecor.prop("lair_decor")
	var c: Color = WorldState.COLORS.get(faction, Color.GRAY)
	# Deux étendards suspendus au fond.
	for x: float in [width * 0.25, width * 0.75]:
		draw_line(Vector2(x, 150), Vector2(x, 196), Color(0.6, 0.58, 0.55, 0.6), 1.0)
		draw_colored_polygon(PackedVector2Array([Vector2(x - 10, 150), Vector2(x + 10, 150), Vector2(x + 10, 186), Vector2(x, 180), Vector2(x - 10, 186)]), Color(c, 0.55))
	# Jarres : une par charge d'eau (12 unités), pleines ou vides (6 au plus).
	var full: int = clampi(ceili(water / float(WorldState.WATER_PER_LOAD)), 0, 6)
	var jar: Texture2D = _jar
	for i: int in 6:
		var p := Vector2(width - 34.0 - i * 12.0, 320)
		if jar != null:
			draw_texture_rect_region(jar, Rect2(p.x - 4, p.y - 10, 8, 10), Rect2(8 if i < full else 0, 0, 8, 10))
			continue
		draw_rect(Rect2(p.x - 4, p.y - 10, 8, 10), Color(0.35, 0.3, 0.26, 0.85))
		if i < full:
			draw_rect(Rect2(p.x - 3, p.y - 8, 6, 6), Color(0.35, 0.6, 0.95, 0.9))


func net_type() -> StringName:
	return &"lair_decor"


func net_state() -> Dictionary:
	return {"fa": faction, "w": water, "wd": width}


func apply_net_state(s: Dictionary) -> void:
	faction = s["fa"]
	water = s["w"]
	width = s["wd"]
	queue_redraw()
