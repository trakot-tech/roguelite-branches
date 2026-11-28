class_name Cooldown
extends RefCounted
## Temps de recharge simple, avancé explicitement (déterministe, pilotable par l'hôte plus tard).

var duration: float = 0.0
var remaining: float = 0.0


func start(new_duration: float = -1.0) -> void:
	if new_duration >= 0.0:
		duration = new_duration
	remaining = duration


func tick(delta: float) -> void:
	remaining = maxf(remaining - delta, 0.0)


func is_ready() -> bool:
	return remaining <= 0.0


func reset() -> void:
	remaining = 0.0


## 1.0 = vient de démarrer, 0.0 = prêt.
func ratio() -> float:
	return 0.0 if duration <= 0.0 else remaining / duration
