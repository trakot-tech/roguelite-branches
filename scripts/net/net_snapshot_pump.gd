class_name NetSnapshotPump
extends Node
## Envoie l'instantané de l'hôte APRÈS la simulation de chaque frame physique
## (priorité plus haute que héros, ennemis et projectiles).

var net: NetSync


func _ready() -> void:
	process_physics_priority = Combat.PRIORITY_PROJECTILE + 100


func _physics_process(_delta: float) -> void:
	if net != null:
		net.send_snapshot()
