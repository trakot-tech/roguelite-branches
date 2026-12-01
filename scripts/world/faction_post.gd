class_name FactionPost
extends Node2D
## Poste du Carrefour, ancré au sol. Le fanion identifie son occupant à l'entrée du secteur.
## Décor sans collision, partagé en coop par la méta de l'hôte.

var faction: StringName


func _draw() -> void:
	var cloth: Color = WorldState.COLORS.get(faction, Color.GRAY)
	var wood := Color("#58463f")
	var trim := Color("#e0d1b3")
	draw_rect(Rect2(-18, -6, 36, 6), Color("#48414a"))
	draw_rect(Rect2(-14, -19, 16, 13), wood)
	draw_rect(Rect2(-15, -16, 18, 2), trim.darkened(0.35))
	draw_rect(Rect2(7, -53, 3, 53), wood)
	draw_rect(Rect2(-12, -54, 25, 3), trim.darkened(0.3))
	if faction == WorldState.PUITS:
		draw_colored_polygon(PackedVector2Array([Vector2(-11, -51), Vector2(7, -51), Vector2(7, -26),
			Vector2(-2, -32), Vector2(-11, -26)]), cloth)
		draw_arc(Vector2(-2, -42), 4, 0, TAU, 12, trim, 2)
	else:
		draw_colored_polygon(PackedVector2Array([Vector2(-11, -51), Vector2(7, -51), Vector2(7, -30),
			Vector2(-11, -30), Vector2(-7, -40)]), cloth)
		draw_polyline(PackedVector2Array([Vector2(-6, -38), Vector2(-1, -45), Vector2(4, -38)]), trim, 2)
