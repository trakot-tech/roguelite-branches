extends Node2D
## Poussière au premier contact de la rive.
var landing_world := Vector2.ZERO
var dust := 0.0

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

func _draw() -> void:
	if dust > 0.0:
		var u := 1.0 - dust / 0.16
		var point := get_viewport().get_canvas_transform() * landing_world
		for i: int in 6:
			var dir := -1.0 if i%2 == 0 else 1.0
			var x := dir * float(2 + i) * (0.25 + 2.0 * u)
			var y := -1.0 - (3.0 + float(i % 3)) * sin(u * PI)
			draw_rect(Rect2((point + Vector2(x,y)).round(),Vector2(2,1)),
				Color(0.70,0.57,0.39,0.80*(1.0-u)))
