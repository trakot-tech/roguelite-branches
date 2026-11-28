class_name SpriteAnimator
extends RefCounted
## Mémoire d'animation d'un personnage : animation courante et instant de départ (visuel seulement).

var anim: StringName = &""
var started: float = 0.0


## Temps écoulé dans `a` ; repart de zéro quand l'animation change ou si `restart`.
func time_in(a: StringName, now: float, restart: bool = false) -> float:
	if a != anim or restart:
		anim = a
		started = now
	return now - started
