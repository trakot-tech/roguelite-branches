class_name NpcLines
extends RefCounted
## Répliques des PNJ (data/narration/pnj.json, transposition de docs/narration/PNJ.md) et choix de la réplique
## selon l’état persistant du monde (WorldState).
##
## Sélection (PNJ.md §1) : à l'arrivée dans le secteur, parmi les répliques du PNJ dont les conditions sont vraies,
## la priorité la plus haute (égalité : la première du fichier). Reparler pendant la visite : `*.repete` si elle
## existe, sinon les répliques d'ambiance, dans un ordre tiré de la graine de l'expédition (identique en coop).
##
## Repli « sans une_fois » (§1 bis) : la liste des répliques lues n'est pas stockée. Une réplique `une_fois` n'est
## retenue qu'à SA première occasion, déduite de données existantes : `exp_min: k` -> exactement k expéditions ;
## `surnaturel_vu` -> l'introduction a été vue pendant l'expédition précédente (witness_log) ; `chef_X_vaincu_min`
## -> PREMIÈRE défaite du chef X (chief_defeats == 1), survenue pendant l'expédition précédente (expedition_log).
## Sinon elle reviendrait à chaque visite. Limite : la lecture elle-même n'est pas sauvegardée ; une relance du jeu
## dans la même fenêtre (reprise, ou nouvelle visite du secteur) peut faire redire la réplique une fois de plus.

const PATH: String = "res://data/narration/pnj.json"
## Clés de condition comprises (les suffixes _min / _max s'appliquent aux clés numériques).
const KEYS: Array[String] = ["premiere", "exp", "dernier_retour", "echecs", "dernier_camp", "dernier_camp_defini",
	"dernier_cause", "dernier_vainqueur", "dernier_attaquant", "paliers", "chef_puits_vaincu", "chef_cretes_vaincu",
	"rancoeur_puits", "rancoeur_cretes", "dette_puits", "dette_cretes", "eau_puits", "eau_cretes", "surnaturel_vu", "coop", "niche_ambre_prete", "niche_ambre_ouverte", "souvenir_clan", "releve_clan", "retenue_note", "refuge_v4",
	"piquet_vu", "filet_ancien", "essai_cloche_retour", "essai_cloche_depart"]
## Format écran (PNJ.md §0.5) : 1 à 3 lignes de 60 caractères au plus par boîte.
const MAX_LINES: int = 3
const MAX_CHARS: int = 60

## Répliques d'ambiance des PNJ NON interactifs (bulles courtes, une à la fois, tirées dans l'ordre).
const AMBIENT: Dictionary = {
	&"residente": [
		"Ça fait du bien de rentrer.",
		"Il fait bon ici, à cette heure.",
		"Le bois est enfin au sec.",
		"On rallume les lanternes.",
	],
}

static var _lines: Array = []
static var _by_id: Dictionary = {}


static func all() -> Array:
	if _lines.is_empty():
		_load()
	return _lines


static func _load() -> void:
	_lines = []
	_by_id = {}
	var data: Variant = null
	var res := load(PATH) as JSON if ResourceLoader.exists(PATH) else null
	if res != null:
		data = res.data
	else:
		var f := FileAccess.open(PATH, FileAccess.READ)
		if f != null:
			data = JSON.parse_string(f.get_as_text())
	if not (data is Dictionary) or not ((data as Dictionary).get("repliques") is Array):
		push_error("PNJ : répliques illisibles (%s)" % PATH)
		return
	for e: Variant in data["repliques"]:
		if e is Dictionary and (e as Dictionary).has("id") and (e as Dictionary).get("texte") is Array:
			_lines.append(e)
			_by_id[String(e["id"])] = e


## Répliques d'ambiance du PNJ (vide s'il n'en a pas).
static func ambient(npc: StringName) -> Array:
	return AMBIENT.get(npc, [])


static func line(id: String) -> Dictionary:
	all()
	return _by_id.get(id, {})


## Indice d'une réplique dans le fichier (transmis à l'invité à la place de l'identifiant).
static func index_of(id: String) -> int:
	var lines: Array = all()
	for i: int in lines.size():
		if String(lines[i]["id"]) == id:
			return i
	return -1


static func by_index(i: int) -> Dictionary:
	var lines: Array = all()
	return lines[i] if i >= 0 and i < lines.size() else {}


static func for_npc(npc: StringName) -> Array:
	var out: Array = []
	for e: Dictionary in all():
		if String(e.get("pnj", "")) == String(npc):
			out.append(e)
	return out


# --- Contexte : l'état du monde vu par les PNJ ------------------------------------------------

## Valeurs des conditions, lues dans le monde. `extra` : {"coop": bool, "cause": "engagement"|"inaction"|""}.
## Pendant une expédition (refuge compris : le départ est déjà compté), les expéditions « déjà commencées » sont
## celles d'avant : expeditions_started - 1.
static func context(world: WorldState, extra: Dictionary = {}) -> Dictionary:
	var c: Dictionary = {}
	var n_exp: int = maxi(world.expeditions_started - 1, 0)
	c["exp"] = n_exp
	c["premiere"] = n_exp == 0
	var elog: Array = world.expedition_log
	var last: Dictionary = elog[-1] if not elog.is_empty() else {}
	c["dernier_retour"] = outcome_key(String(last.get("outcome", "")))
	c["souvenir_clan"] = not world.fallen_members.is_empty()
	c["releve_clan"] = c["souvenir_clan"] and int(world.fallen_members[-1].get("expedition", -1)) == n_exp
	var echecs: int = 0
	for e: Dictionary in elog:
		if String(e.get("outcome", "")) == "echec":
			echecs += 1
	c["echecs"] = echecs
	var h: Dictionary = world.history[-1] if not world.history.is_empty() else {}
	var al: String = String(h.get("alignment", ""))
	c["dernier_camp"] = al if al == "puits" or al == "cretes" else "aucun"
	c["dernier_camp_defini"] = c["dernier_camp"] != "aucun"
	c["dernier_vainqueur"] = String(h.get("winner", ""))
	c["dernier_attaquant"] = String(h.get("attacker", ""))
	var cause: String = String(extra.get("cause", ""))
	if cause == "" and not h.is_empty():
		cause = guess_cause(world, h)
	c["dernier_cause"] = cause
	c["paliers"] = world.tier_boss_defeats
	c["chef_puits_vaincu"] = int(world.chief_defeats.get(WorldState.PUITS, 0))
	c["chef_cretes_vaincu"] = int(world.chief_defeats.get(WorldState.CRETES, 0))
	for f: StringName in WorldState.FACTIONS:
		c["rancoeur_%s" % f] = int(world.relations[f]["grudge"])
		c["dette_%s" % f] = int(world.relations[f]["debt"])
		c["eau_%s" % f] = world.water(f)
	c["surnaturel_vu"] = world.supernatural_intro_seen
	c["niche_ambre_prete"] = world.amber_niche_ready()
	c["niche_ambre_ouverte"] = (world.amber_progress & WorldState.AMBER_STONE) != 0
	c["piquet_vu"] = (world.mist_progress & MistMystery.CLUES) != 0
	c["filet_ancien"] = MistMystery.trial_done(world.mist_progress)
	c["coop"] = bool(extra.get("coop", false))
	# Premières occasions (repli « sans une_fois »).
	var first_seen: int = int((world.witness_log[0] as Dictionary).get("expedition", -99)) if not world.witness_log.is_empty() else -99
	c["_surnaturel_frais"] = world.supernatural_intro_seen and first_seen == world.expeditions_started - 1
	var chief: String = String(last.get("chief_defeated", ""))
	c["_chef_puits_frais"] = chief == "puits"
	c["_chef_cretes_frais"] = chief == "cretes"
	return c


## Issue enregistrée -> vocabulaire de PNJ.md. Seul le retour provisoire après la défaite du chef (« fin_contenu »)
## est une victoire de palier ; « retour » (retour au refuge sans chef vaincu) ne dit rien de l'issue.
static func outcome_key(outcome: String) -> String:
	match outcome:
		WorldState.HAUTCREUX_TRAVERSE:
			return WorldState.HAUTCREUX_TRAVERSE
		"fin_contenu":
			return "victoire"
		"echec":
			return "echec"
		"abandon":
			return "abandon"
	return "aucun"


## Cause du dernier camp quand elle n'est pas connue en mémoire (jeu relancé depuis) : soutenir les DÉFENSEURS
## suppose un coup volontaire ; soutenir les assaillants sans n'avoir jamais frappé les défenseurs = inaction.
static func guess_cause(world: WorldState, h: Dictionary) -> String:
	var al: String = String(h.get("alignment", ""))
	var att: String = String(h.get("attacker", ""))
	if al != "puits" and al != "cretes":
		return ""
	if al != att:
		return "engagement"
	var defender: StringName = WorldState.opposing(StringName(att))
	return "inaction" if int(world.relations[defender]["grudge"]) == 0 else "engagement"


# --- Conditions et sélection -----------------------------------------------------------------

static func matches(e: Dictionary, ctx: Dictionary) -> bool:
	var cond: Dictionary = e.get("quand", {})
	for k: String in cond:
		if not cond_ok(k, cond[k], ctx):
			return false
	if bool(e.get("une_fois", false)) and not first_occasion(cond, ctx):
		return false
	return true


static func cond_ok(k: String, v: Variant, ctx: Dictionary) -> bool:
	if k.ends_with("_min") or k.ends_with("_max"):
		var base: String = k.substr(0, k.length() - 4)
		if not ctx.has(base):
			return false
		return int(ctx[base]) >= int(v) if k.ends_with("_min") else int(ctx[base]) <= int(v)
	if not ctx.has(k):
		return false
	var have: Variant = ctx[k]
	if have is bool or v is bool:
		return bool(have) == bool(v)
	if have is int or have is float:
		return (v is int or v is float) and int(have) == int(v)
	return String(have) == String(v)


static func first_occasion(cond: Dictionary, ctx: Dictionary) -> bool:
	if cond.has("exp_min") and int(ctx["exp"]) != int(cond["exp_min"]):
		return false
	if cond.get("surnaturel_vu", false) == true and not bool(ctx.get("_surnaturel_frais", false)):
		return false
	# Chef vaincu : seulement sa PREMIÈRE défaite (compteur chief_defeats == seuil), juste après (expedition_log).
	for f: String in ["puits", "cretes"]:
		var k: String = "chef_%s_vaincu_min" % f
		if cond.has(k) and (not bool(ctx.get("_chef_%s_frais" % f, false)) or int(ctx.get("chef_%s_vaincu" % f, 0)) != int(cond[k])):
			return false
	return true


## Réplique principale de la visite (identifiant), "" si aucune.
static func pick_main(npc: StringName, ctx: Dictionary) -> String:
	var best: Dictionary = {}
	for e: Dictionary in for_npc(npc):
		if matches(e, ctx) and (best.is_empty() or int(e.get("priorite", 0)) > int(best.get("priorite", 0))):
			best = e
	return String(best.get("id", ""))


## Répliques des visites suivantes de la même visite : `*.repete` si elle existe, sinon l'ambiance (ordre tiré
## de `seed`, déterministe). La réplique principale en est exclue.
static func pick_repeats(npc: StringName, ctx: Dictionary, main: String, seed_value: int) -> Array[String]:
	var rep: Array[String] = []
	var amb: Array[String] = []
	for e: Dictionary in for_npc(npc):
		var id: String = String(e["id"])
		if id == main or not matches(e, ctx):
			continue
		if id.ends_with(".repete"):
			rep.append(id)
		elif id.contains(".ambiance."):
			amb.append(id)
	if not rep.is_empty():
		return rep
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i: int in range(amb.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: String = amb[i]
		amb[i] = amb[j]
		amb[j] = tmp
	return amb


static var _tokens: RegEx


## Texte brut. Un remplacement est copié tel quel, sans être parcouru à son tour.
static func substitute(template: String, values: Dictionary) -> String:
	if _tokens == null:
		_tokens = RegEx.create_from_string("\\{(echecs|interact|heros|clan|tombe)\\}")
	var out := ""
	var cursor := 0
	for hit: RegExMatch in _tokens.search_all(template):
		var key := hit.get_string(1)
		out += template.substr(cursor, hit.get_start() - cursor)
		out += String(values.get(key, hit.get_string()))
		cursor = hit.get_end()
	return out + template.substr(cursor)


## Boîtes d'une réplique, prêtes à afficher.
static func boxes(id: String, vars: Dictionary = {}) -> Array[String]:
	var out: Array[String] = []
	var values := {"echecs": str(int(vars.get("echecs", 0))), "interact": InputHints.key(&"interact"),
		"heros": vars.get("heros", "voyageur"), "clan": vars.get("clan", "ton clan"),
		"tombe": vars.get("tombe", "le membre tombé")}
	for t: Variant in line(id).get("texte", []):
		out.append(substitute(String(t), values))
	return out
