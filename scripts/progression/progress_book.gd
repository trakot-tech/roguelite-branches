class_name ProgressBook
extends RefCounted
## V2.5 — carnet de progression PERMANENTE d'un joueur (dans son profil, suit le joueur d'un monde à l'autre) :
## or et essence communs, puis par héros : XP, talents, voies débloquées et voie active, stade d'arme, défis.
## Tout passe par des fonctions qui valident (coût, prérequis, défi) : le carnet reste cohérent même lu d'un
## fichier abîmé ou reçu d'un pair. Les améliorations d'expédition n'y sont PAS (perdues au retour).

const STATS: Array[StringName] = [&"kills", &"perfect_guards", &"dodges", &"ultimates", &"elites",
	# V3.4 — défis de la Faucheuse (anciens profils : 0).
	&"raises", &"servant_kills", &"chief_with_servant", &"executions", &"edge_kills", &"chief_low_hp",
	&"perfect_dodges", &"double_kills", &"chief_flawless"]
const MAX_GOLD: int = 999999
const MAX_ESSENCE: int = 9999
const MAX_XP: int = 999999


static func fresh() -> Dictionary:
	var heroes: Dictionary = {}
	for h: StringName in ProgressDefs.TREES:
		heroes[h] = fresh_hero()
	return {"gold": 0, "essence": 0, "heroes": heroes}


static func fresh_hero() -> Dictionary:
	var st: Dictionary = {}
	for s: StringName in STATS:
		st[s] = 0
	return {"xp": 0, "nodes": [], "paths": [], "path": &"", "weapon": 0, "stats": st}


## Lecture défensive (fichier ou réseau) : types, bornes, identifiants connus, prérequis et coûts revérifiés.
static func sanitize(raw: Variant) -> Dictionary:
	var out := fresh()
	if not raw is Dictionary:
		return out
	var d: Dictionary = raw
	out["gold"] = clampi(int(d.get("gold", 0)), 0, MAX_GOLD)
	out["essence"] = clampi(int(d.get("essence", 0)), 0, MAX_ESSENCE)
	var heroes: Variant = d.get("heroes", {})
	if not heroes is Dictionary:
		return out
	for h: StringName in ProgressDefs.TREES:
		var src: Variant = (heroes as Dictionary).get(h, (heroes as Dictionary).get(String(h), {}))
		if not src is Dictionary:
			continue
		var hr: Dictionary = out["heroes"][h]
		hr["xp"] = clampi(int(src.get("xp", 0)), 0, MAX_XP)
		var st: Variant = src.get("stats", {})
		if st is Dictionary:
			for s: StringName in STATS:
				hr["stats"][s] = clampi(int((st as Dictionary).get(s, (st as Dictionary).get(String(s), 0))), 0, MAX_XP)
		# Voies d'abord (V3.4 : un talent de la Faucheuse exige sa voie débloquée).
		_refresh_paths(out, h)
		var paths: Variant = src.get("paths", [])
		if paths is Array:
			for p: Variant in paths:
				var pid := StringName(str(p))
				if ProgressDefs.PATHS.has(pid) and ProgressDefs.PATHS[pid]["hero"] == h and not hr["paths"].has(pid):
					hr["paths"].append(pid)  # déblocage déjà acquis (défi réussi auparavant)
		# Talents : dans l'ordre de l'arbre, seulement si prérequis présent et points suffisants.
		var wanted: Array = src.get("nodes", []) if src.get("nodes", []) is Array else []
		for n: Dictionary in ProgressDefs.TREES[h]:
			if wanted.has(n["id"]) or wanted.has(String(n["id"])):
				unlock_node(out, h, n["id"])
		choose_path(out, h, StringName(str(src.get("path", ""))))
		hr["weapon"] = clampi(int(src.get("weapon", 0)), 0, ProgressDefs.weapon_stages(h).size() - 1)
	return out


static func hero(book: Dictionary, h: StringName) -> Dictionary:
	return book["heroes"].get(h, {})


static func level(book: Dictionary, h: StringName) -> int:
	return ProgressDefs.level_for(int(hero(book, h).get("xp", 0)))


static func spent(book: Dictionary, h: StringName) -> int:
	var total: int = 0
	for id: StringName in hero(book, h).get("nodes", []):
		total += int(ProgressDefs.node(h, id).get("cost", 0))
	return total


static func free_points(book: Dictionary, h: StringName) -> int:
	return ProgressDefs.points_for(level(book, h)) - spent(book, h)


## Pourquoi un talent n'est pas prenable (texte court) ; vide = prenable.
static func node_block(book: Dictionary, h: StringName, id: StringName) -> String:
	var n := ProgressDefs.node(h, id)
	if n.is_empty():
		return "inconnu"
	var hr := hero(book, h)
	if hr["nodes"].has(id):
		return "acquis"
	var path: StringName = n.get("path", &"")
	if path != &"" and not hr["paths"].has(path):
		return "voie « %s » à débloquer" % ProgressDefs.PATHS[path]["label"]
	if n["req"] != &"" and not hr["nodes"].has(n["req"]):
		return "exige « %s »" % ProgressDefs.node(h, n["req"])["label"]
	if free_points(book, h) < int(n["cost"]):
		return "%d point(s) requis" % int(n["cost"])
	return ""


static func unlock_node(book: Dictionary, h: StringName, id: StringName) -> bool:
	if node_block(book, h, id) != "":
		return false
	hero(book, h)["nodes"].append(id)
	return true


## Remise à zéro des talents (gratuite au refuge : la progression ne se perd jamais).
static func reset_nodes(book: Dictionary, h: StringName) -> void:
	hero(book, h)["nodes"] = []


static func choose_path(book: Dictionary, h: StringName, id: StringName) -> bool:
	var hr := hero(book, h)
	if id == &"":
		hr["path"] = &""
		return true
	if not hr["paths"].has(id):
		return false
	hr["path"] = id
	return true


static func weapon_cost(book: Dictionary, h: StringName) -> int:
	var next: int = int(hero(book, h)["weapon"]) + 1
	var stages := ProgressDefs.weapon_stages(h)
	return -1 if next >= stages.size() else int(stages[next]["cost"])


static func upgrade_weapon(book: Dictionary, h: StringName) -> bool:
	var cost := weapon_cost(book, h)
	if cost < 0 or int(book["essence"]) < cost:
		return false
	book["essence"] = int(book["essence"]) - cost
	hero(book, h)["weapon"] = int(hero(book, h)["weapon"]) + 1
	return true


## Récompenses d'une victoire (ou d'un lot) : XP au héros joué, or et essence au joueur. Retourne les voies
## nouvellement débloquées (défis réussis).
static func add_rewards(book: Dictionary, h: StringName, xp: int, gold: int, essence: int, stats: Dictionary = {}) -> Array[StringName]:
	var hr := hero(book, h)
	if hr.is_empty():
		return []
	hr["xp"] = clampi(int(hr["xp"]) + maxi(xp, 0), 0, MAX_XP)
	book["gold"] = clampi(int(book["gold"]) + maxi(gold, 0), 0, MAX_GOLD)
	book["essence"] = clampi(int(book["essence"]) + maxi(essence, 0), 0, MAX_ESSENCE)
	for s: Variant in stats:
		var key := StringName(str(s))
		if STATS.has(key):
			hr["stats"][key] = clampi(int(hr["stats"][key]) + maxi(int(stats[s]), 0), 0, MAX_XP)
	return _refresh_paths(book, h)


## Les gains de l'essai suivent les mêmes plafonds et compteurs que les gains ordinaires.
static func apply_coop_reward(book: Dictionary, hero_id: StringName, reward: Dictionary) -> void:
	var stats: Dictionary = {}
	var raw: Variant = reward.get("stats", {})
	if raw is Dictionary:
		for stat: StringName in STATS:
			var count: Variant = raw.get(stat, 0)
			if count is int and count > 0:
				stats[stat] = mini(count, MAX_XP)
	var xp: Variant = reward.get("xp", 0)
	var essence: Variant = reward.get("essence", 0)
	add_rewards(book, hero_id, clampi(xp, 0, MAX_XP) if xp is int else 0, 0,
		clampi(essence, 0, MAX_ESSENCE) if essence is int else 0, stats)


static func _refresh_paths(book: Dictionary, h: StringName) -> Array[StringName]:
	var hr := hero(book, h)
	var fresh_paths: Array[StringName] = []
	for p: StringName in ProgressDefs.paths_of(h):
		if hr["paths"].has(p):
			continue
		for ch: Dictionary in ProgressDefs.challenges_of(p):  # V3.4 : un défi réussi suffit
			if int(hr["stats"].get(ch["stat"], 0)) >= int(ch["goal"]):
				hr["paths"].append(p)
				fresh_paths.append(p)
				break
	return fresh_paths


## Équipe tombée : la moitié de l'or gagné pendant l'expédition est perdue (le reste et tout le permanent restent).
static func lose_run_gold(book: Dictionary, gold_earned: int) -> int:
	var lost: int = mini(int(book["gold"]), roundi(gold_earned * (1.0 - ProgressDefs.GOLD_KEPT_ON_WIPE)))
	book["gold"] = int(book["gold"]) - lost
	return lost


## Résumé compact transmis à l'hôte (ce qui change le combat) : talents, voie, arme du héros joué.
static func combat_summary(book: Dictionary, h: StringName) -> Dictionary:
	var hr := hero(book, h)
	return {"nodes": (hr.get("nodes", []) as Array).duplicate(), "path": hr.get("path", &""), "weapon": hr.get("weapon", 0)}
