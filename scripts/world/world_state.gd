class_name WorldState
extends RefCounted
## Progression du MONDE, persistante d'une expédition à l'autre (partagée par les joueurs du monde).
## Contient uniquement des données (sérialisables par to_dict/from_dict, sauvegarde disque = J6).
## Ne contient AUCUN événement propre à une expédition : voir ConflictState (état d'expédition).
##
## Trois familles de données persistantes :
## - état des communautés (réserve d'eau, forces disponibles) ;
## - rapports communautés ↔ équipe (rancœur / reconnaissance, issues de faits constatés) ;
## - rapports entre communautés (tension, historique des pillages) ;
## plus les jalons de progression (victoires de palier, fin de contenu, surnaturel planifié).
## Noms des communautés : PROVISOIRES [P] (noms définitifs [O]).

const PUITS: StringName = &"puits"
const CRETES: StringName = &"cretes"
const FACTIONS: Array[StringName] = [PUITS, CRETES]
const NAMES: Dictionary = {PUITS: "Gardiens du Puits", CRETES: "Pillards des Crêtes"}
## Couleurs placeholder des deux peuples (distinctes de celles des héros).
const COLORS: Dictionary = {PUITS: Color(0.36, 0.62, 0.66), CRETES: Color(0.78, 0.47, 0.26)}

## Réserve d'eau (unités abstraites) et forces (combattants disponibles) [T].
const WATER_MAX: int = 100
const STRENGTH_MIN: int = 6
const STRENGTH_MAX: int = 16
## Consommation par expédition (le besoin revient toujours) et regain de forces [T].
const WATER_UPKEEP: int = 6
const STRENGTH_REGEN: int = 2
## Eau emportée par charge volée ; pillage total si la garnison tombe [T].
const WATER_PER_LOAD: int = 12
const WATER_SACK: int = 30
## Purification (dispositif de chaque communauté, nature exacte [O]) : l'eau revient lentement,
## au rythme de la consommation : l'eau totale se conserve, seuls les pillages la déplacent [T].
const WATER_PURIFY: int = 6
## Sous ce niveau, la soif empêche toute reconstitution des forces [T].
const THIRST_LEVEL: int = 15
const HISTORY_MAX: int = 12

## P04 · G02 : registre de mémoire du monde (ancres confirmées) et entrées écartées gardées telles quelles.
var world_memory: Dictionary = {}
var world_memory_rejected: Dictionary = {}
var factions: Dictionary = {
	PUITS: {"water": 70, "strength": 12},
	CRETES: {"water": 18, "strength": 12},
}
## Rapports avec l'équipe, fondés sur des faits constatés pendant les expéditions.
## grudge = agressions subies de la part des héros ; debt = aide reçue (coups portés à leurs ennemis).
var relations: Dictionary = {
	PUITS: {"grudge": 0, "debt": 0},
	CRETES: {"grudge": 0, "debt": 0},
}
## Rapports entre les deux communautés : tension croissante à chaque pillage.
var tension: int = 0
var last_attacker: StringName = &""
var history: Array[Dictionary] = []

## Jalons.
var expeditions_started: int = 0
var conflicts_resolved: int = 0
var tier_boss_defeats: int = 0
## Fin du contenu du prototype atteinte au moins une fois (retour provisoire) : ce n'est PAS
## une expédition réussie. expeditions_completed reste à 0 en V1 (seul le boss final la validera).
var prototype_content_end: bool = false
const HAUTCREUX_TRAVERSE: String = "hautcreux_traverse"
var expeditions_completed: int = 0
var hautcreux_completed: int = 0
## Surnaturel : rien pendant la première expédition. Après la PREMIÈRE victoire contre un boss de
## palier, la première manifestation est programmée pour l'expédition SUIVANTE, sur TOUTE route
## (J6). Elle n'est « vue » que lorsqu'elle se produit réellement devant l'équipe : une expédition
## interrompue avant (panne, échec, abandon) ne la consomme pas, elle reste programmée.
var supernatural_intro_pending: bool = false
var supernatural_intro_seen: bool = false
## Graine propre au monde (tirée à la création d'une vraie sauvegarde) : les cycles ordinaires en
## dérivent, ainsi que du numéro d'expédition — rien de ce que font les joueurs ne les influence.
var world_seed: int = 0
## V2.6 — corruption de chaque région (route), de 0 à 100 : stable < 25, contaminée 25-49, corrompue 50-74,
## abyssale >= 75. Monte un peu à chaque expédition qui la traverse et beaucoup après un échec ; baisse quand le
## chef est vaincu. Bornée, et plafonnée pendant les premières expéditions (un débutant n'est jamais bloqué).
const CORRUPTION_BASE: Dictionary = {"A": 10, "B": 20}
const CORRUPTION_STEP_VISIT: int = 4
const CORRUPTION_STEP_FAIL: int = 6
const CORRUPTION_STEP_CHIEF: int = -12
const CORRUPTION_BEGINNER_CAP: int = 30
const CORRUPTION_BEGINNER_RUNS: int = 3
var corruption: Dictionary = CORRUPTION_BASE.duplicate()
## Manifestations réellement observées (indices de progression surnaturelle, jamais expliqués).
var phenomena_witnessed: int = 0
var witness_log: Array[Dictionary] = []
## Issues des expéditions (distinctes [V]) : « palier franchi », « fin du contenu disponible »
## (retour provisoire), échec, abandon après panne. expeditions_completed n'est JAMAIS incrémenté en V1.
var content_end_returns: int = 0
## Découvertes importantes (J7) : lieux de trouvailles déjà découverts. Conservées après un échec ;
## aucune puissance permanente (un journal de ce qui est su, jamais un détecteur de secrets).
var discoveries: Array[String] = []
const AMBER_PIPE: int = 1
const AMBER_RUBBING: int = 2
const AMBER_STONE: int = 4
const AMBER_CLUES: int = AMBER_PIPE | AMBER_RUBBING
var amber_progress: int = 0
## Piste du filet d'avant (MistMystery) : champ facultatif, indépendant de amber_progress.
var mist_progress: int = 0
var expedition_log: Array[Dictionary] = []
## Défaites (non canoniques : retraites) de chaque chef. Pas de mort définitive ni de successeur V1.
var chief_defeats: Dictionary = {PUITS: 0, CRETES: 0}
## Catalogue PERMANENT des techniques débloquées (possibilités, pas puissance brute) — J5-b.
var techniques_unlocked: Array[StringName] = []
## Force perdue par une communauté quand son chef est mis hors de combat [P].
const CHIEF_DEFEAT_STRENGTH_LOSS: int = 2


static func opposing(faction: StringName) -> StringName:
	if faction == PUITS:
		return CRETES
	if faction == CRETES:
		return PUITS
	return &""


## Occupant du repaire (titre court pour le HUD).
static func chief_label(faction: StringName) -> String:
	return {PUITS: "Geôlier", CRETES: "chef des Crêtes"}.get(faction, "chef ?")


static func faction_name(faction: StringName) -> String:
	return NAMES.get(faction, "?")


func water(f: StringName) -> int:
	return int(factions[f]["water"])


func strength(f: StringName) -> int:
	return int(factions[f]["strength"])


## Attitude persistante d'une communauté envers l'équipe (négatif = rancune).
func attitude(f: StringName) -> int:
	return int(relations[f]["debt"]) - int(relations[f]["grudge"])


## Une rancune lourde rend la communauté hostile dès le début d'un nouvel épisode [T].
func hostile_from_start(f: StringName) -> bool:
	return attitude(f) <= -6


## Début d'expédition : prépare l'épisode du conflit à partir de l'état du monde.
## Retourne un plan (données) ; ne modifie que les compteurs de départ.
func begin_expedition() -> Dictionary:
	expeditions_started += 1
	var intro_now: bool = supernatural_intro_pending and not supernatural_intro_seen
	return {"conflict": plan_conflict(), "supernatural_intro": intro_now, "expedition": expeditions_started,
		"phenomena": plan_phenomena(intro_now)}


## Manifestations de l'expédition qui commence : {secteur: identifiant de disposition}.
## - Première expédition et toute expédition avant la 1re victoire de palier : AUCUNE.
## - Introduction : la même manifestation logique est posée sur le PREMIER secteur de chaque route
##   (A et B) : quelle que soit la sortie prise au refuge, elle est sur le chemin, avant toute
##   bifurcation ; l'équipe n'en verra qu'une (jamais dupliquée).
## - Ensuite : cycles ordinaires tirés d'une graine du monde, indépendants des actes des joueurs
##   (la route n'est pas encore choisie au moment du tirage) ; probabilité et nombre croissants
##   avec l'évolution du monde, sans jamais devenir certains.
func plan_phenomena(intro_now: bool) -> Dictionary:
	if intro_now:
		return PhenomenaDefs.intro_plan()
	if not supernatural_intro_seen:
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world_seed, expeditions_started, "cycles"])
	var p: float = cycle_chance()
	var out: Dictionary = {}
	for sector: StringName in PhenomenaDefs.cycle_sectors():
		if rng.randf() < p:
			var layouts: Array = PhenomenaDefs.cycle_layouts(sector)
			out[sector] = layouts[rng.randi_range(0, layouts.size() - 1)]
	return out


## Chance qu'un secteur éligible soit touché par un cycle ordinaire [T] : croît avec les paliers
## franchis et le nombre d'expéditions depuis l'introduction, bornée (jamais certaine).
func cycle_chance() -> float:
	if not supernatural_intro_seen:
		return 0.0
	var since: int = 0
	if not witness_log.is_empty():
		since = expeditions_started - int(witness_log[0].get("expedition", expeditions_started))
	return clampf(0.3 + 0.1 * float(maxi(tier_boss_defeats - 1, 0)) + 0.04 * float(maxi(since, 0)), 0.3, 0.75)


## Une manifestation s'est réellement produite devant l'équipe.
func record_phenomenon_witnessed(sector: StringName, layout: StringName, intro: bool) -> void:
	if intro:
		supernatural_intro_pending = false
		supernatural_intro_seen = true
	phenomena_witnessed += 1
	witness_log.append({"expedition": expeditions_started, "sector": sector, "layout": layout, "intro": intro})
	while witness_log.size() > HISTORY_MAX:
		witness_log.remove_at(1)  # la première (introduction) est toujours conservée


## Issue d'une expédition au retour au refuge. "fin_contenu" = palier franchi PUIS retour par le
## dispositif provisoire (fin du contenu disponible) ; jamais une expédition complète réussie.
func record_expedition_end(outcome: String, info: Dictionary = {}) -> void:
	if outcome == HAUTCREUX_TRAVERSE:
		for previous: Dictionary in expedition_log:
			if previous.get("expedition", -1) == expeditions_started:
				return
		expeditions_completed += 1
		hautcreux_completed += 1
	if outcome == "fin_contenu":
		content_end_returns += 1
		prototype_content_end = true
	var entry: Dictionary = info.duplicate(true)
	entry["outcome"] = outcome
	if outcome == HAUTCREUX_TRAVERSE:
		entry["outcome_label"] = "Hautcreux traversé"
	entry["expedition"] = expeditions_started
	expedition_log.append(entry)
	while expedition_log.size() > HISTORY_MAX:
		expedition_log.pop_front()


## Qui attaque ? La communauté qui manque le plus d'eau pille l'autre. Égalité : celle qui a été
## pillée la dernière fois (revanche). Première expédition : forme pédagogique fixe, les Crêtes
## (assoiffées) pillent la réserve du Puits.
func plan_conflict() -> Dictionary:
	var attacker: StringName = CRETES
	if conflicts_resolved > 0:
		var wp: int = water(PUITS)
		var wc: int = water(CRETES)
		if wp < wc:
			attacker = PUITS
		elif wc < wp:
			attacker = CRETES
		else:
			attacker = opposing(last_attacker) if last_attacker != &"" else CRETES
	var defender: StringName = opposing(attacker)
	# Une garnison partielle garde la réserve ; les assaillants ne frappent qu'en supériorité
	# numérique (moment choisi) : sans intervention, ils l'emportent [V].
	var garrison: int = clampi(int(round(strength(defender) / 4.0)), 2, 4)
	var raiders: int = garrison + 1
	var carriers: int = 2
	# Charges réellement présentes dans les cuves (au moins une : la dernière réserve).
	var reserve_loads: int = clampi(ceili(water(defender) / float(WATER_PER_LOAD)), 1, 6)
	return {
		"attacker": attacker, "defender": defender, "post_owner": carrefour_owner(),
		"garrison": garrison, "raiders": raiders, "carriers": carriers,
		"reserve": water(defender), "reserve_loads": reserve_loads, "loads_to_win": mini(2, reserve_loads),
		"hostile_from_start": {PUITS: hostile_from_start(PUITS), CRETES: hostile_from_start(CRETES)},
		"seed": expeditions_started * 7919 + conflicts_resolved * 31 + tension,
	}


## Conséquences persistantes d'un épisode résolu (sur place ou hors présence des héros).
func apply_conflict(result: Dictionary) -> void:
	var attacker: StringName = result["attacker"]
	var defender: StringName = result["defender"]
	var winner: StringName = result["winner"]
	var stolen: int = 0
	# Les charges sorties du carrefour sont perdues pour les défenseurs, quelle que soit l'issue ;
	# une victoire des assaillants emporte au moins une charge, un sac de la réserve davantage.
	stolen = WATER_PER_LOAD * int(result.get("loads", 0))
	if winner == attacker:
		stolen = maxi(stolen, WATER_SACK if bool(result.get("sacked", false)) else WATER_PER_LOAD)
	stolen = mini(stolen, water(defender))
	_add(defender, "water", -stolen)
	_add(attacker, "water", stolen)
	_add(attacker, "strength", -int(result.get("attacker_losses", 0)))
	_add(defender, "strength", -int(result.get("defender_losses", 0)))
	var memory: Dictionary = result.get("knowledge", {})
	if memory.is_empty():
		var seen: Dictionary = result.get("team_hits", {})
		memory = {"grudge": seen, "debt": seen}
	apply_faction_memory(memory)
	tension += 1
	last_attacker = attacker
	conflicts_resolved += 1
	history.append({"attacker": attacker, "winner": winner, "stolen": stolen,
		"alignment": result.get("alignment", &"undecided"), "where": result.get("where", "")})
	while history.size() > HISTORY_MAX:
		history.pop_front()


## Les entrées sont indexées par le camp touché, y compris pour la dette du camp opposé.
func apply_faction_memory(memory: Dictionary, already_applied: Dictionary = {}) -> void:
	for kind: String in ["grudge", "debt"]:
		var hits: Dictionary = memory.get(kind, {})
		var previous: Dictionary = already_applied.get(kind, {})
		for target: StringName in FACTIONS:
			var delta := mini(int(hits.get(target, 0)), 6) - mini(int(previous.get(target, 0)), 6)
			var informed := target if kind == "grudge" else opposing(target)
			if delta > 0:
				relations[informed][kind] = int(relations[informed][kind]) + delta


## Le dernier vainqueur contrôle le poste. Sans historique, l’eau départage les camps.
func carrefour_owner() -> StringName:
	if not history.is_empty():
		var winner := StringName(String(history.back().get("winner", "")))
		if FACTIONS.has(winner):
			return winner
	return CRETES if water(CRETES) > water(PUITS) else PUITS


## Fin d'expédition (quelle qu'en soit l'issue) : consommation et regain, le besoin revient.
func end_expedition() -> void:
	for f: StringName in FACTIONS:
		_add(f, "water", WATER_PURIFY - WATER_UPKEEP)
		if water(f) >= THIRST_LEVEL:
			_add(f, "strength", STRENGTH_REGEN)


## Victoire contre un boss de palier = « palier franchi ». La « fin du contenu disponible » n'est
## marquée qu'au RETOUR provisoire (record_expedition_end « fin_contenu », cahier 03 §A).
func record_tier_boss_victory() -> void:
	tier_boss_defeats += 1
	if tier_boss_defeats == 1 and not supernatural_intro_seen:
		supernatural_intro_pending = true


func _add(f: StringName, key: String, amount: int) -> void:
	var lo: int = 0 if key == "water" else STRENGTH_MIN
	var hi: int = WATER_MAX if key == "water" else STRENGTH_MAX
	factions[f][key] = clampi(int(factions[f][key]) + amount, lo, hi)


func amber_site(sector: StringName) -> int:
	match sector:
		&"b1":
			return AMBER_PIPE
		&"a1":
			if supernatural_intro_seen and expeditions_started > 1:
				return AMBER_RUBBING
		SectorDefs.START:
			return AMBER_STONE
	return 0


func can_examine_amber(site: int) -> bool:
	match site:
		AMBER_PIPE:
			return (amber_progress & AMBER_PIPE) == 0
		AMBER_RUBBING:
			return supernatural_intro_seen and expeditions_started > 1 and (amber_progress & AMBER_RUBBING) == 0
		AMBER_STONE:
			return amber_niche_ready()
	return false


func amber_niche_ready() -> bool:
	return (amber_progress & AMBER_CLUES) == AMBER_CLUES and (amber_progress & AMBER_STONE) == 0


## Appelé par l'examen autoritaire du décor, jamais par sa pose.
func examine_amber(sector: StringName) -> bool:
	var site := amber_site(sector)
	if not can_examine_amber(site):
		return false
	amber_progress |= site
	if site == AMBER_STONE and not techniques_unlocked.has(TechniqueDefs.AMBER):
		techniques_unlocked.append(TechniqueDefs.AMBER)
	return true


## Les identités tombées restent dans le monde, indépendamment de la taille du journal courant.
var fallen_members: Array[Dictionary] = []
var _fallen_keys: Dictionary = {}


func remember_fallen(entry: Dictionary) -> bool:
	var clan: Variant = entry.get("clan")
	var seed_value: Variant = entry.get("seed")
	if not (clan is String or clan is StringName) or not ClanMember.CLANS.has(StringName(clan)):
		return false
	if not (seed_value is int) or seed_value < 0:
		return false
	var key: String = "%s:%d" % [clan, seed_value]
	if _fallen_keys.has(key):
		return false
	_fallen_keys[key] = true
	fallen_members.append(entry.duplicate(true))
	return true


func living_member(member: Dictionary) -> Dictionary:
	while not member.is_empty() and _fallen_keys.has("%s:%d" % [member["clan"], member["seed"]]):
		member = ClanMember.successor(member)
	return member


## P04 · G02 : fusion monotone du registre (l'état ne baisse jamais).
func memory_merge(other: Dictionary) -> void:
	WorldMemory.merge(world_memory, other)


func to_dict() -> Dictionary:
	var out := _to_dict_base()
	# Clés ajoutées seulement si elles servent : sans reçu, la sauvegarde reste identique à l'ancienne.
	if not world_memory.is_empty():
		out[WorldMemory.KEY] = WorldMemory.export(world_memory)
	if not world_memory_rejected.is_empty():
		out[WorldMemory.QUARANTINE_KEY] = world_memory_rejected.duplicate(true)
	return out


func _to_dict_base() -> Dictionary:
	return {"factions": factions.duplicate(true), "relations": relations.duplicate(true), "tension": tension,
		"last_attacker": last_attacker, "history": history.duplicate(true),
		"expeditions_started": expeditions_started, "conflicts_resolved": conflicts_resolved,
		"tier_boss_defeats": tier_boss_defeats, "prototype_content_end": prototype_content_end,
		"expeditions_completed": expeditions_completed, "hautcreux_completed": hautcreux_completed,
		"supernatural_intro_pending": supernatural_intro_pending, "supernatural_intro_seen": supernatural_intro_seen,
		"chief_defeats": chief_defeats.duplicate(), "techniques_unlocked": techniques_unlocked.duplicate(),
		"world_seed": world_seed, "phenomena_witnessed": phenomena_witnessed, "witness_log": witness_log.duplicate(true),
		"content_end_returns": content_end_returns, "expedition_log": expedition_log.duplicate(true),
		"fallen_members": fallen_members.duplicate(true), "discoveries": discoveries.duplicate(), "amber_progress": amber_progress,
		"mist_progress": mist_progress, "corruption": corruption.duplicate()}


static func from_dict(d: Dictionary) -> WorldState:
	var w := WorldState.new()
	w.factions = _dict(d.get("factions"), w.factions).duplicate(true)
	w.relations = _dict(d.get("relations"), w.relations).duplicate(true)
	w.tension = _int(d.get("tension"))
	w.last_attacker = StringName(String(d.get("last_attacker", ""))) if (d.get("last_attacker", "") is String or d.get("last_attacker", "") is StringName) else &""
	for entry: Dictionary in _dicts(d.get("fallen_members")):
		w.remember_fallen(entry)
	w.history.assign(_dicts(d.get("history")))
	w.expeditions_started = _int(d.get("expeditions_started"))
	var cor: Dictionary = _dict(d.get("corruption"), CORRUPTION_BASE)
	for r: String in CORRUPTION_BASE:
		w.corruption[r] = clampi(_int(cor.get(r, CORRUPTION_BASE[r])), 0, 100)
	w.conflicts_resolved = _int(d.get("conflicts_resolved"))
	w.tier_boss_defeats = _int(d.get("tier_boss_defeats"))
	w.prototype_content_end = d.get("prototype_content_end", false) == true
	w.expeditions_completed = _int(d.get("expeditions_completed", 0))
	w.hautcreux_completed = clampi(_int(d.get("hautcreux_completed", 0)), 0, maxi(0, w.expeditions_completed))
	w.supernatural_intro_pending = d.get("supernatural_intro_pending", false) == true
	w.supernatural_intro_seen = d.get("supernatural_intro_seen", false) == true
	var cd: Dictionary = _dict(d.get("chief_defeats"), w.chief_defeats)
	for f: StringName in FACTIONS:
		w.chief_defeats[f] = _int(cd.get(f, 0))
	var techs: Variant = d.get("techniques_unlocked", [])
	for tech: Variant in (techs if techs is Array else []):
		if tech is String or tech is StringName:
			w.techniques_unlocked.append(StringName(String(tech)))
	w.world_seed = _int(d.get("world_seed"))
	w.phenomena_witnessed = _int(d.get("phenomena_witnessed"))
	w.witness_log.assign(_dicts(d.get("witness_log")))
	w.content_end_returns = _int(d.get("content_end_returns"))
	w.expedition_log.assign(_dicts(d.get("expedition_log")))
	var disc: Variant = d.get("discoveries", [])
	for x: Variant in (disc if disc is Array else []):
		if x is String and not w.discoveries.has(x):
			w.discoveries.append(x)
	# Données invalides (sauvegarde altérée) : jamais de plantage, valeurs ramenées dans leurs bornes.
	for f: StringName in FACTIONS:
		if not w.factions.has(f) or not (w.factions[f] is Dictionary):
			w.factions[f] = {"water": 50, "strength": 12}
		for k: String in ["water", "strength"]:
			if not (w.factions[f] as Dictionary).has(k) or not (w.factions[f][k] is int or w.factions[f][k] is float):
				w.factions[f][k] = 50 if k == "water" else 12
		if not w.relations.has(f) or not (w.relations[f] is Dictionary):
			w.relations[f] = {"grudge": 0, "debt": 0}
		for k: String in ["grudge", "debt"]:
			if not (w.relations[f] as Dictionary).has(k):
				w.relations[f][k] = 0
		w._add(f, "water", 0)
		w._add(f, "strength", 0)
	# Jalons réconciliés : un palier franchi sans introduction vue la garde programmée.
	if w.tier_boss_defeats > 0 and not w.supernatural_intro_seen:
		w.supernatural_intro_pending = true
	var valid: Array[StringName] = []
	for tech: StringName in w.techniques_unlocked:
		if TechniqueDefs.ALL.has(tech) and not valid.has(tech):
			valid.append(tech)
	w.amber_progress = _int(d.get("amber_progress")) & AMBER_CLUES
	if w.amber_progress == AMBER_CLUES and (_int(d.get("amber_progress")) & AMBER_STONE) != 0:
		w.amber_progress |= AMBER_STONE
		if not valid.has(TechniqueDefs.AMBER):
			valid.append(TechniqueDefs.AMBER)
	w.techniques_unlocked = valid
	w.mist_progress = MistMystery.sanitize(d.get("mist_progress", 0))
	# P04 · G02 : clé absente = registre vide ; entrée invalide écartée (quarantaine), jamais réparée.
	var parsed: Dictionary = WorldMemory.parse(d.get(WorldMemory.KEY), d.get(WorldMemory.QUARANTINE_KEY))
	w.world_memory = parsed["anchors"]
	w.world_memory_rejected = parsed["rejected"]
	return w


## Chef mis hors de combat au repaire : il se retire (il reviendra) ; sa communauté perd un peu
## de force (conséquence persistante, jamais l'anéantissement).
func record_chief_defeat(f: StringName) -> void:
	if not chief_defeats.has(f):
		return
	chief_defeats[f] = int(chief_defeats[f]) + 1
	_add(f, "strength", -CHIEF_DEFEAT_STRENGTH_LOSS)
	for tech: StringName in TechniqueDefs.unlocked_by_chief(f):
		if not techniques_unlocked.has(tech):
			techniques_unlocked.append(tech)


# --- Lecture défensive d'une sauvegarde (valeurs de mauvais type ignorées, jamais de plantage) ---

static func _int(v: Variant) -> int:
	return maxi(int(v), 0) if (v is int or v is float) else 0


static func _dict(v: Variant, fallback: Dictionary) -> Dictionary:
	return v if v is Dictionary else fallback


static func _dicts(v: Variant) -> Array:
	var out: Array = []
	if v is Array:
		for e: Variant in v:
			if e is Dictionary:
				out.append(e)
	return out


## Première découverte d'un lieu ? (mémorisée dans le monde, conservée après un échec).
func record_discovery(id: String) -> bool:
	if discoveries.has(id):
		return false
	discoveries.append(id)
	return true


# --- Corruption régionale (V2.6) ---------------------------------------------------

func corruption_of(route: String) -> int:
	return int(corruption.get(route, 0))


## Variation bornée ; pendant les premières expéditions, la corruption ne dépasse pas le plafond débutant.
func shift_corruption(route: String, delta: int) -> void:
	if not CORRUPTION_BASE.has(route):
		return
	var historical_completed: int = expeditions_completed - hautcreux_completed
	var cap: int = CORRUPTION_BEGINNER_CAP if historical_completed < CORRUPTION_BEGINNER_RUNS else 100
	var v: int = clampi(corruption_of(route) + delta, 0, 100)
	corruption[route] = mini(v, maxi(cap, corruption_of(route)))


static func corruption_stage(value: int) -> String:
	if value >= 75:
		return "abyssale"
	if value >= 50:
		return "corrompue"
	if value >= 25:
		return "contaminée"
	return "stable"
