class_name FumeeExport
extends Node
## Fumée de la version EXPORTÉE (binaire Linux lancé en headless par la CI) : INACTIF par défaut, demandé par « -- --solo --fumee ».
## Attend que l'arène soit en place au refuge avec un héros vivant, laisse tourner la physique quelques secondes, puis imprime
## « FUMEE OK ... » et quitte avec le code 0 ; sinon « FUMEE ECHEC ... » et le code 1 après le délai.
## Aucun effet sur le jeu normal ni sur les tests (le menu n'ajoute ce nœud que sur l'argument --fumee).

const SETTLE_FRAMES: int = 180
const TIMEOUT_S: float = 90.0

var arena: TestArena
var _frames: int = 0
var _t0: int = 0


func _ready() -> void:
	_t0 = Time.get_ticks_msec()
	print("FUMEE demarree : secteur demande %s" % arena.start_encounter)


func _physics_process(_delta: float) -> void:
	var hero: Hero = arena.local_hero()
	if hero != null and arena.encounter == SectorDefs.START and not hero.is_dead():
		_frames += 1
		if _frames >= SETTLE_FRAMES:
			print("FUMEE OK : secteur=%s heros=%s pv=%d position=(%d,%d) terrain=%s images=%d" % [arena.encounter, hero.data.hero_id,
				hero.health.hp, hero.global_position.x, hero.global_position.y, "creuse" if arena.generated_routes else "classique", _frames])
			get_tree().quit(0)
		return
	if (Time.get_ticks_msec() - _t0) / 1000.0 > TIMEOUT_S:
		print("FUMEE ECHEC : refuge non atteint en %d s (secteur=%s, heros=%s)" % [int(TIMEOUT_S), arena.encounter, hero != null])
		get_tree().quit(1)
