class_name ConflictState
extends RefCounted
## Épisode du conflit pour UNE expédition (non persistant : recréé à chaque départ du refuge).
## Trois données volontairement distinctes [V] :
## - winner      : issue de la bataille (assaillants / défenseurs), calculée par la bataille elle-même ;
## - alignment   : camp soutenu par TOUTE l'équipe, fixé par le premier engagement hostile volontaire
##                 (ou, à défaut, par l'inaction : laisser l'attaque réussir = favoriser les assaillants) ;
## - team_hits   : coups directs comptés pour l’épisode, indépendamment de la mémoire des clans.
## boss_faction  : chef du camp OPPOSÉ à l'équipe (préparé pour J5), jamais « qui tient le territoire ».

const UNDECIDED: StringName = &"undecided"

var plan: Dictionary = {}
var attacker: StringName = &""
var defender: StringName = &""

var winner: StringName = &""
var resolved: bool = false
## "battle" (sur place) ou "offscreen" (les héros sont partis / tombés / jamais arrivés).
var resolved_where: String = ""
var sacked: bool = false
var loads: int = 0
var attacker_losses: int = 0
var defender_losses: int = 0

var alignment: StringName = UNDECIDED
## "engagement" (premier coup volontaire) ou "inaction" (attaque laissée réussir).
var alignment_cause: String = ""
## Premier engagement validé par l'hôte : {"slot", "target", "tick"}.
var first_engagement: Dictionary = {}
## Engagements concurrents écartés (journal de l'arbitrage, T-06).
var overruled: Array[Dictionary] = []
var team_hits: Dictionary = {}
## Compteurs par cible. Une mémoire vide indique un épisode ancien ou construit sans directeur.
var knowledge: Dictionary = {}
var late_knowledge: Dictionary = {}
var applied_knowledge: Dictionary = {}
## La bataille a-t-elle été vue (équipe présente dans le carrefour) ?
var witnessed: bool = false
## Épisode hors expédition (secteur chargé directement par un outil/test) : jamais persisté.
var detached: bool = false
## Agressions distinctes par communauté (fenêtre OFFENSE_WINDOW par joueur) [T].
var offenses: Dictionary = {}
var _last_offense: Dictionary = {}

const OFFENSE_WINDOW: float = 0.5
const OFFENSES_TO_HOSTILE: int = 3


func setup(p: Dictionary) -> void:
	plan = p
	attacker = p["attacker"]
	defender = p["defender"]
	team_hits = {attacker: 0, defender: 0}


func is_engaged() -> bool:
	return alignment != UNDECIDED


func boss_faction() -> StringName:
	return WorldState.opposing(alignment) if is_engaged() else &""


## Une communauté attaque-t-elle les héros ? Uniquement sur des FAITS :
## - l'équipe s'est engagée contre elle (pas une simple inaction : elle ne lit pas les pensées) ;
## - rancune persistante lourde, sauf si l'équipe combat maintenant à ses côtés ;
## - agressions distinctes répétées pendant cet épisode (un combo ou une zone = une seule) [T].
func hostile_to_team(f: StringName) -> bool:
	var fought_for_it: bool = is_engaged() and alignment_cause == "engagement" and alignment == f
	if is_engaged() and alignment_cause == "engagement" and f == WorldState.opposing(alignment):
		return true
	if not fought_for_it and bool((plan.get("hostile_from_start", {}) as Dictionary).get(f, false)):
		return true
	return int(offenses.get(f, 0)) >= OFFENSES_TO_HOSTILE


## Coup d'un joueur sur une communauté APRÈS l'engagement : une agression distincte seulement
## si ce joueur ne l'a pas déjà frappée dans la dernière demi-seconde (combo, zone, tir groupé).
func record_offense(f: StringName, slot: int, clock: float) -> void:
	var key := "%s:%d" % [f, slot]
	if clock - float(_last_offense.get(key, -INF)) >= OFFENSE_WINDOW:
		offenses[f] = int(offenses.get(f, 0)) + 1
	_last_offense[key] = clock


## Arbitrage des engagements validés par l'hôte pendant UNE image (T-06), ordre déterministe :
## 1) le joueur de plus petit numéro (J1 avant J2) ;
## 2) pour ce joueur, la communauté qui a reçu le plus de ses coups dans l'image (coup de zone
##    touchant les deux camps) ; égalité stricte → les assaillants (règle fixe documentée).
## Une image plus tôt l'emporte toujours (premier arrivé, premier servi). Le premier fixe le camp ;
## les engagements contraires sont journalisés (overruled) et ne réécrivent rien.
## Candidats = un par coup porté : [{"slot", "target"}].
func arbitrate(candidates: Array[Dictionary], tick: int) -> void:
	if candidates.is_empty() or is_engaged():
		return
	var slot: int = 99
	for c: Dictionary in candidates:
		slot = mini(slot, int(c["slot"]))
	var on_att: int = 0
	var on_def: int = 0
	for c: Dictionary in candidates:
		if int(c["slot"]) == slot:
			if c["target"] == attacker:
				on_att += 1
			else:
				on_def += 1
	var target: StringName = attacker if on_att >= on_def else defender
	first_engagement = {"slot": slot, "target": target, "tick": tick}
	alignment = WorldState.opposing(target)
	alignment_cause = "engagement"
	var logged: Dictionary = {}
	for c: Dictionary in candidates:
		var key := "%d:%s" % [int(c["slot"]), c["target"]]
		if c["target"] != target and not logged.has(key):
			logged[key] = true
			overruled.append({"slot": c["slot"], "target": c["target"], "tick": tick})


func resolve(p_winner: StringName, where: String) -> void:
	if resolved:
		return
	winner = p_winner
	resolved = true
	resolved_where = where
	# Inaction : l'attaque a été laissée se dérouler sans engagement → soutien de fait aux assaillants.
	if not is_engaged():
		alignment = attacker
		alignment_cause = "inaction"


func track_knowledge() -> void:
	knowledge = {"grudge": team_hits.duplicate(), "debt": team_hits.duplicate()}
	late_knowledge = {"grudge": {}, "debt": {}}


func remember_hit(kind: String, target: StringName, late: bool, count: int = 1) -> void:
	var memory: Dictionary = late_knowledge if late else knowledge
	var hits: Dictionary = memory.get(kind, {})
	hits[target] = int(hits.get(target, 0)) + count
	memory[kind] = hits


func knows_help(faction: StringName) -> bool:
	var target := WorldState.opposing(faction)
	return int(knowledge.get("debt", {}).get(target, 0)) > 0 or int(late_knowledge.get("debt", {}).get(target, 0)) > 0


## Les rapports arrivés après la résolution complètent le plafond du pillage.
## Les coups portés après la résolution ont leurs propres compteurs.
func settle_knowledge(world: WorldState) -> void:
	if knowledge.is_empty():
		return
	world.apply_faction_memory(knowledge, applied_knowledge)
	world.apply_faction_memory(late_knowledge)
	applied_knowledge = knowledge.duplicate(true)
	late_knowledge = {"grudge": {}, "debt": {}}


func result() -> Dictionary:
	return {"attacker": attacker, "defender": defender, "winner": winner, "sacked": sacked, "loads": loads,
		"attacker_losses": attacker_losses, "defender_losses": defender_losses,
		"team_hits": team_hits.duplicate(), "knowledge": knowledge.duplicate(true),
		"alignment": alignment, "where": resolved_where}


## Résumé compact pour l'invité (méta-données fiables) : seulement ce qui change rarement
## (pas les compteurs de coups, qui renverraient toute la méta à chaque coup).
func summary() -> Dictionary:
	return {"att": attacker, "def": defender, "win": winner, "res": resolved, "al": alignment,
		"cause": alignment_cause, "bf": boss_faction(),
		"first": first_engagement.duplicate()}


## Sérialisation complète (point de reprise technique J6) : l'épisode est restauré tel qu'il était
## à l'entrée du secteur (jamais un état d'après-secteur posé dans un monde d'avant-secteur).
func to_dict() -> Dictionary:
	return {"plan": plan.duplicate(true), "winner": winner, "resolved": resolved, "where": resolved_where,
		"sacked": sacked, "loads": loads, "al": attacker_losses, "dl": defender_losses,
		"alignment": alignment, "cause": alignment_cause, "first": first_engagement.duplicate(true),
		"overruled": overruled.duplicate(true), "team_hits": team_hits.duplicate(), "witnessed": witnessed,
		"detached": detached, "offenses": offenses.duplicate(),
		"knowledge": knowledge.duplicate(true), "late_knowledge": late_knowledge.duplicate(true),
		"applied_knowledge": applied_knowledge.duplicate(true)}


static func from_dict(d: Dictionary) -> ConflictState:
	var c := ConflictState.new()
	c.setup(d["plan"])
	c.winner = d.get("winner", &"")
	c.resolved = bool(d.get("resolved", false))
	c.resolved_where = String(d.get("where", ""))
	c.sacked = bool(d.get("sacked", false))
	c.loads = int(d.get("loads", 0))
	c.attacker_losses = int(d.get("al", 0))
	c.defender_losses = int(d.get("dl", 0))
	c.alignment = d.get("alignment", UNDECIDED)
	c.alignment_cause = String(d.get("cause", ""))
	c.first_engagement = (d.get("first", {}) as Dictionary).duplicate(true)
	c.overruled.assign(d.get("overruled", []))
	c.team_hits = (d.get("team_hits", c.team_hits) as Dictionary).duplicate()
	c.knowledge = WorldState._dict(d.get("knowledge"), {}).duplicate(true)
	c.late_knowledge = WorldState._dict(d.get("late_knowledge"), {}).duplicate(true)
	c.applied_knowledge = WorldState._dict(d.get("applied_knowledge"), {}).duplicate(true)
	c.witnessed = bool(d.get("witnessed", false))
	c.detached = bool(d.get("detached", false))
	c.offenses = (d.get("offenses", {}) as Dictionary).duplicate()
	return c


## Données d'épisode lisibles (point de reprise) : plan avec deux communautés connues.
static func is_valid_dict(d: Variant) -> bool:
	if not (d is Dictionary) or not ((d as Dictionary).get("plan") is Dictionary):
		return false
	var p: Dictionary = d["plan"]
	var a: Variant = p.get("attacker", "")
	var b: Variant = p.get("defender", "")
	if not (a is String or a is StringName) or not (b is String or b is StringName):
		return false
	return WorldState.FACTIONS.has(StringName(String(a))) and WorldState.FACTIONS.has(StringName(String(b))) and String(a) != String(b)
