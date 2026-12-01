class_name MistDefs
extends RefCounted
## Brume des filets (cycle naturel, nom de travail [P]). Deuxième phénomène, distinct de l'affleurement :
## il ne touche JAMAIS la géométrie, il change les HABITANTS d'une rencontre.
## - Les lanceurs se terrent : chacun est remplacé, à son propre poste, par un rôdeur au contact (grunt).
##   Le nombre d'ennemis reste identique : sorties « à dégager », récompenses et décompte inchangés.
## - Les rôdeurs avancent à tâtons : portée de détection des grunts multipliée par GRUNT_DETECT_SCALE.
## Superposable à un affleurement sur le même secteur (l'un change les appuis, l'autre les habitants) :
## la brume se déchire seulement dans la zone de l'empreinte pendant un affleurement (rendu).
## Jamais au Refuge, au Carrefour (bataille) ni au repaire (chef) : l'accès au chef ne dépend pas de la brume.
## Cycle TARDIF : rien avant la première victoire de palier ni à la première expédition (début guidé intact).

## Secteurs où la brume peut monter (mêmes secteurs que les cycles d'affleurement : superposition possible).
const SECTORS: Array[StringName] = [&"a1", &"b1"]
## Chances par secteur éligible [T] ; « saison des brumes » une expédition sur trois.
const CHANCE: float = 0.3
const SEASON_CHANCE: float = 0.65
const SEASON_PERIOD: int = 3
## Première expédition où la brume peut monter (la 1re reste celle du début guidé).
const FIRST_EXPEDITION: int = 2
## Détection des grunts dans la brume [T] : 190 px -> 104 px (alerte doublée conservée).
const GRUNT_DETECT_SCALE: float = 0.55


static func is_season(expedition: int) -> bool:
	return expedition >= FIRST_EXPEDITION and expedition % SEASON_PERIOD == 0


static func chance(expedition: int) -> float:
	if expedition < FIRST_EXPEDITION:
		return 0.0
	return SEASON_CHANCE if is_season(expedition) else CHANCE


## Secteurs embrumés pour l'expédition `expedition` (tableau de chaînes : la reprise et la méta l'emportent
## tels quels). Déterministe : graine du monde + numéro d'expédition ; aucun acte des joueurs ne l'influence,
## sauf `force` (piste du filet en attente d'expérience, une expédition paire sur deux : jamais plus de deux
## départs sans brume pour qui a réuni les deux indices).
static func plan(world_seed: int, expedition: int, tier_victories: int, force: bool = false) -> Array[String]:
	var out: Array[String] = []
	if expedition < FIRST_EXPEDITION or tier_victories < 1:
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world_seed, expedition, "brume"])
	var p: float = chance(expedition)
	for s: StringName in SECTORS:
		if rng.randf() < p:
			out.append(String(s))
	if out.is_empty() and force and expedition % 2 == 0:
		out.append(String(SECTORS[rng.randi_range(0, SECTORS.size() - 1)]))
	return out


## Plan de l'expédition courante (run) : la brume tient-elle ce secteur ?
static func in_run(run: Dictionary, sector: StringName) -> bool:
	var plan_v: Variant = run.get("brume", [])
	if not (plan_v is Array):
		return false
	for s: Variant in plan_v:
		if (s is String or s is StringName) and StringName(String(s)) == sector:
			return SECTORS.has(sector)
	return false


## Habitants effectivement posés : {"grunts": [...], "lanceurs": [...], "terres": n}. Mêmes postes, même nombre.
static func spawns(def: Dictionary, misty: bool) -> Dictionary:
	var grunts: Array = (def.get("grunts", []) as Array).duplicate()
	var lanceurs: Array = (def.get("lanceurs", []) as Array).duplicate()
	if not misty:
		return {"grunts": grunts, "lanceurs": lanceurs, "terres": 0}
	grunts.append_array(lanceurs)
	return {"grunts": grunts, "lanceurs": [], "terres": lanceurs.size()}


static func detect_scale(misty: bool) -> float:
	return GRUNT_DETECT_SCALE if misty else 1.0
