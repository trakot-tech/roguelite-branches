extends Node2D
## Trace strictement visuelle d'un repas effectivement accepté par le cadavre.
## La réduction ne prolonge ni le délai ni l'existence du vrai cadavre.
const FateArt := preload("res://scripts/visual/organica_fate_art.gd")
const SPAN := 0.28
var atlas: Texture2D
var stage := 0
var age := 0.0

func _process(delta: float) -> void:
	age += delta
	if age >= SPAN:
		queue_free()
	else:
		queue_redraw()

func _draw() -> void:
	var visible_fraction := clampf(1.0 - age / SPAN,0.0,1.0)
	FateArt.draw_pose(self, atlas, stage, 0,
		Vector2(0.55 + 0.45 * visible_fraction, 0.12 + 0.33 * visible_fraction),
		false, Color(0.76, 0.65, 0.75, visible_fraction))
