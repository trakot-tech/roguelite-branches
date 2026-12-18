extends RefCounted
## B1 : unités de la simulation (60 Hz), indépendantes des images affichées.
const WINDUP_FRAMES := 10
const FOLLOWUP_FRAMES := 12
const RECOVERY_FRAMES := 20
const TICKS_PER_SECOND := 60.0
const ROUNDING_GUARD := 0.00001


static func elapsed_frames(seconds: float) -> int:
	# La réconciliation conserve déjà act_time ; ne lui ajoute pas de deuxième horloge.
	return floori(seconds * TICKS_PER_SECOND + ROUNDING_GUARD)


static func recovery_seconds() -> float:
	# Adaptation au compteur de verrou natif : le vingtième pas doit le libérer.
	return (float(RECOVERY_FRAMES) - ROUNDING_GUARD) / TICKS_PER_SECOND
