class_name PlayerProfile
extends RefCounted
## Profil du joueur (unité 7, cahier 03 §F « profile : héros et possibilités débloquées par joueur »).
## Fichier SÉPARÉ du monde (user://profil.sav, même enveloppe atomique/versionnée que SaveStore).
## Appartient au PROFIL (suit le joueur d'un monde à l'autre, d'une machine à elle-même) :
## - le catalogue permanent des techniques débloquées (possibilités, jamais de puissance brute) ;
## - de petites statistiques (expéditions terminées).
## Reste dans le MONDE de l'hôte : communautés, rapports, jalons, découvertes, graine.
## Reste dans les RÉGLAGES (appareil) : options, commandes, accessibilité (reglages.cfg).
## Reste dans l'expédition : reliques, technique équipée, PV (run_state).

const KIND: String = "profil"
## Version du CONTENU du profil (distincte du format d'enveloppe de SaveStore).
const VERSION: int = 2  # V2.5 : carnet de progression (ProgressBook)
const FILE: String = "profil.sav"
const _G09_FIELD := "p04_g09"

var members: Dictionary = {}
var techniques: Array[StringName] = []
var expeditions_played: int = 0
## V2.5 : progression permanente (XP, talents, voies, arme, or, essence) ; absente des profils V1 = carnet neuf.
var progress: Dictionary = ProgressBook.fresh()
## Clés « graine:numéro » des expéditions déjà comptées (dernières seulement) : rejouer la validation
## d'une expédition après une panne ne la compte jamais deux fois.
var counted: Array[String] = []
const COUNTED_MAX: int = 24
## Diagnostic : "", "neuf", "relu", "migre", "secours" ou "illisible" (fichier mis de côté, profil neuf).
var origin: String = ""
## Diagnostic de session uniquement : aucune nouvelle écriture si la copie des octets a échoué.
var archive_blocked: bool = false
var read_problem: String = ""
## Refonte : quête de la Faucheuse (ReaperQuest.to_dict). Vide tant qu'aucune âme n'est gagnée :
## l'ancien profil reste écrit à l'identique.
var reaper_quest: Dictionary = {}
## Reçus V4 facultatifs. Les garder tant qu'un hôte peut renvoyer le gain.
# Sans preuve de retrait par l'émetteur, un reçu reste rejouable indéfiniment.
# Passé ce seuil, seuls les reçus déjà présents sont acquittés : aucun nouveau
# crédit sans son reçu exact, et les anciens profils plus gros restent lisibles.
const MAX_NEW_COOP_RECEIPTS: int = 100_000
const COOP_RECEIPT_CAP_ERROR := "profil : plafond des reçus coop atteint ; nouveau gain conservé chez l’hôte"
var coop_receipts: Dictionary = {}
var last_coop_reward_cap: bool = false
var retenue_note: bool = false
## P04 · G07 (essai) : carnet personnel des repères (Carnet) et invites déjà montrées à ce profil.
var carnet: Dictionary = {}
var hints_seen: Array[String] = []

## Conteneur délibérément opaque : clé absente ≠ valeur vide ou nulle.
## Seul l’outil G09 interprète son contenu. Le jeu conserve les données telles quelles.
var _g09_field: Dictionary = {}


## Chemin du profil : dans le dossier de sauvegarde, à côté du monde. « Nouveau monde » l'épargne
## (SaveStore.archive saute les fichiers dont le nom commence par FILE).
static func path_for(save_dir: String) -> String:
	return save_dir.path_join(FILE)


func member_for(clan: StringName) -> Dictionary:
	if not members.has(clan):
		members[clan] = ClanMember.fresh(clan)["seed"]
	return ClanMember.read(clan, members[clan])


func reconcile_members(world: WorldState) -> bool:
	var changed := false
	for clan: StringName in ClanMember.CLANS:
		if not members.has(clan):
			continue
		var seed_value: int = world.living_member(member_for(clan))["seed"]
		changed = changed or members[clan] != seed_value
		members[clan] = seed_value
	return changed


func ensure_members() -> bool:
	var changed: bool = members.size() != ClanMember.CLANS.size()
	for clan: StringName in ClanMember.CLANS:
		member_for(clan)
	return changed


func to_dict() -> Dictionary:
	var d: Dictionary = {"version": VERSION, "members": members.duplicate(), "techniques": techniques.duplicate(), "expeditions_played": expeditions_played, "counted": counted.duplicate(), "progress": progress.duplicate(true)}
	if not reaper_quest.is_empty():
		d["reaper_quest"] = reaper_quest.duplicate(true)
	if not coop_receipts.is_empty():
		d["coop_receipts"] = coop_receipts.duplicate()
	if retenue_note:
		d["retenue_note"] = true
	if not carnet.is_empty():
		d["carnet"] = carnet.duplicate()
	if not hints_seen.is_empty():
		d["hints_seen"] = hints_seen.duplicate()
	d.merge(_g09_field.duplicate(true))
	return d


## P04 · G07 : vrai la première fois seulement (la clé n'est gardée que si elle n'est pas vide).
func mark_hint(id: String) -> bool:
	if id.is_empty() or hints_seen.has(id):
		return false
	hints_seen.append(id)
	return true


## Lecture défensive : types invalides, techniques inconnues et doublons ignorés ; version future
## acceptée en lecture (champs inconnus ignorés). Jamais de plantage.
static func from_dict(d: Dictionary) -> PlayerProfile:
	var p := PlayerProfile.new()
	if d.has(_G09_FIELD):
		p._g09_field = {_G09_FIELD: d[_G09_FIELD]}.duplicate(true)
	p.retenue_note = d.get("retenue_note", false) == true
	var roster: Variant = d.get("members")
	if roster is Dictionary:
		for clan: StringName in ClanMember.CLANS:
			var member := ClanMember.read(clan, roster.get(clan))
			if not member.is_empty():
				p.members[clan] = member["seed"]
	var raw: Variant = d.get("techniques", [])
	if raw is Array:
		p.add_techniques(raw)
	var n: Variant = d.get("expeditions_played", 0)
	p.expeditions_played = maxi(int(n), 0) if (n is int or n is float) else 0
	var c: Variant = d.get("counted", [])
	for k: Variant in (c if c is Array else []):
		if k is String and not p.counted.has(k):
			p.counted.append(k)
	p.progress = ProgressBook.sanitize(d.get("progress", {}))
	var rq := ReaperQuest.from_dict(d.get("reaper_quest"))
	if rq.souls_count() > 0 or rq.reaper_unlocked():
		p.reaper_quest = rq.to_dict()
	p.carnet = Carnet.sanitize(d.get("carnet", {}))
	var seen: Variant = d.get("hints_seen", [])
	for k: Variant in (seen if seen is Array else []):
		if k is String and not k.is_empty() and k.length() <= 64 and not p.hints_seen.has(k):
			p.hints_seen.append(k)
	var receipts: Variant = d.get("coop_receipts", {})
	if receipts is Dictionary:
		for id: Variant in receipts:
			if id is String and not id.is_empty() and id.length() <= 128 and receipts.get(id, false) == true:
				p.coop_receipts[id] = true
	return p


## Applique un lot sur une copie. Le profil actif ne change qu'après l'écriture
## commune aux gains et à leurs reçus. Un lot déjà enregistré est confirmable tel quel.
func commit_coop_rewards(path: String, batch: Dictionary, legacy_notices: Array[Dictionary] = []) -> Array[String]:
	var confirmed: Array[String] = []
	last_coop_reward_cap = false
	if path.is_empty() or archive_blocked:
		if archive_blocked and read_problem.begins_with(SaveStore.PROFILE_BUDGET_ERROR):
			SaveStore.last_error = read_problem
		return confirmed
	var next: PlayerProfile = null
	var staged_notices: Array[Dictionary] = []
	var changed := false
	var cap_reached := false
	for id: Variant in batch:
		var reward: Variant = batch.get(id, {})
		if not id is String or id.is_empty() or id.length() > 128 or not reward is Dictionary:
			continue
		var current: Dictionary = coop_receipts if next == null else next.coop_receipts
		if not current.has(id):
			if current.size() >= MAX_NEW_COOP_RECEIPTS:
				cap_reached = true
				continue
			if next == null:
				next = from_dict(to_dict())
			var hero_id := StringName(str(reward.get("hero", "")))
			var biome := StringName(str(reward.get("soul_biome", "")))
			if reward.get("retenue_note", false) == true:
				next.retenue_note = true
			elif biome != &"":
				var species := StringName(str(reward.get("soul_boss", "")))
				if ReaperQuest.MINIBOSS_BY_BIOME.get(biome, &"") != species or species == &"":
					continue
				next.record_soul(biome, species)
			elif ProgressDefs.TREES.has(hero_id):
				var legacy: bool = id.begins_with("legacy:")
				var level_before := ProgressBook.level(next.progress, hero_id) if legacy else 0
				var paths_before: Array = ProgressBook.hero(next.progress, hero_id)["paths"].duplicate() if legacy else []
				ProgressBook.apply_coop_reward(next.progress, hero_id, reward)
				# L'or hors salles est permanent et appartient au même reçu que l'XP.
				# Les lots de salles n'ont jamais cette clé (or dans le portefeuille).
				var legacy_gold: Variant = reward.get("legacy_gold", 0)
				if legacy and legacy_gold is int and legacy_gold > 0:
					ProgressBook.add_rewards(next.progress, hero_id, 0, mini(legacy_gold, 5000), 0)
				if legacy:
					var level_after := ProgressBook.level(next.progress, hero_id)
					var opened: Array[StringName] = []
					for path_id: StringName in ProgressBook.hero(next.progress, hero_id)["paths"]:
						if not paths_before.has(path_id):
							opened.append(path_id)
					if level_after > level_before or not opened.is_empty():
						staged_notices.append({"level": level_after if level_after > level_before else 0,
							"paths": opened})
			else:
				continue
			next.coop_receipts[id] = true
			changed = true
		confirmed.append(id)
	if changed:
		if not SaveStore.write(path, KIND, next.to_dict(), true):
			confirmed.clear()
			return confirmed
		progress = next.progress
		reaper_quest = next.reaper_quest
		coop_receipts = next.coop_receipts
		retenue_note = next.retenue_note
		legacy_notices.append_array(staged_notices)
	last_coop_reward_cap = cap_reached
	return confirmed


## Refonte : enregistre l'âme d'un mini-boss de biome. Vrai si c'est une nouvelle âme.
func record_soul(biome_id: StringName, miniboss_id: StringName) -> bool:
	var rq := ReaperQuest.from_dict(reaper_quest)
	if not rq.record_miniboss(biome_id, miniboss_id):
		return false
	reaper_quest = rq.to_dict()
	return true


func souls_count() -> int:
	return ReaperQuest.from_dict(reaper_quest).souls_count()


static func expedition_key(world_seed: int, expedition: int) -> String:
	return "%d:%d" % [world_seed, expedition]


## Compte une expédition terminée, une seule fois par clé. Retourne vrai si elle vient d'être comptée.
func count_expedition(key: String) -> bool:
	if counted.has(key):
		return false
	counted.append(key)
	while counted.size() > COUNTED_MAX:
		counted.pop_front()
	expeditions_played += 1
	return true


## Rejoue les gains acquis aux seuils ou inscrits dans la clôture du monde.
func apply_expedition_rewards(raw: Variant) -> void:
	if not raw is Array:
		return
	for reward: Variant in raw:
		if not reward is Dictionary:
			continue
		var hero_id: Variant = reward.get("hero", &"")
		var xp: Variant = reward.get("xp", 0)
		var essence: Variant = reward.get("essence", 0)
		var stats: Variant = reward.get("stats", {})
		if not (hero_id is StringName or hero_id is String) or not xp is int or not essence is int or not stats is Dictionary:
			continue
		var valid_stats := {}
		for stat: Variant in stats:
			var amount: Variant = stats.get(stat, 0)
			if (stat is StringName or stat is String) and amount is int:
				valid_stats[stat] = amount
		ProgressBook.add_rewards(progress, StringName(hero_id), xp, 0, essence, valid_stats)


## Fusionne un monde (dictionnaire de WorldState) dans le profil : techniques sans doublon et
## expéditions du journal du monde non encore comptées. `migrating` : on marque les clés sans
## incrémenter (le compteur vient alors de expeditions_started). Retourne vrai si le profil a changé.
func absorb_world(wd: Dictionary, migrating: bool = false) -> bool:
	var changed: bool = false
	var w: Variant = wd.get("techniques_unlocked", [])
	if add_techniques(w if w is Array else []) > 0:
		changed = true
	var seed_v: Variant = wd.get("world_seed", 0)
	var seed_i: int = int(seed_v) if (seed_v is int or seed_v is float) else 0
	var log_v: Variant = wd.get("expedition_log", [])
	for e: Variant in (log_v if log_v is Array else []):
		if not (e is Dictionary) or not (e.get("expedition", null) is int):
			continue
		if e.get("outcome", "") == WorldState.HAUTCREUX_TRAVERSE and not retenue_note:
			retenue_note = true
			changed = true
		var key: String = expedition_key(seed_i, int(e["expedition"]))
		if migrating:
			if not counted.has(key):
				counted.append(key)
		elif count_expedition(key):
			apply_expedition_rewards(e.get("profile_rewards", []))
			changed = true
	return changed


## Avant « Nouveau monde » : le monde actuel est fusionné dans le profil, écrit puis RELU ; vrai
## seulement si le profil relu contient bien tout. Faux = ne pas archiver (rien n'est perdu).
static func secure_before_archive(save_dir: String) -> bool:
	var wd: Dictionary = SaveStore.read(SaveStore.world_path(save_dir), "monde").get("world", {})
	var path: String = path_for(save_dir)
	if wd.is_empty() and not FileAccess.file_exists(path):
		return true
	var p := load_or_migrate(path, wd)
	p.absorb_world(wd)
	p.reconcile_members(WorldState.from_dict(wd))
	if not p.save(path):
		return false
	var back := SaveStore.read(path, KIND)
	if back.is_empty() or SaveStore.last_error != "":
		return false
	var q := from_dict(back)
	if q._g09_field != p._g09_field:
		return false
	for t: StringName in p.techniques:
		if not q.techniques.has(t):
			return false
	return q.expeditions_played == p.expeditions_played and q.members == p.members


## Ajoute des techniques valides sans doublon ; retourne le nombre d'ajouts réels.
func add_techniques(ids: Array) -> int:
	var added: int = 0
	for v: Variant in ids:
		if not (v is String or v is StringName):
			continue
		var id := StringName(String(v))
		if TechniqueDefs.ALL.has(id) and not techniques.has(id):
			techniques.append(id)
			added += 1
	return added


## Filtre commun aux deux sens du protocole. Le catalogue borne le résultat et le travail.
static func network_techniques(raw: Variant) -> Array[StringName]:
	var result: Array[StringName] = []
	if not (raw is Array) or raw.size() > TechniqueDefs.ALL.size():
		return result
	for id: Variant in raw:
		if not (id is String or id is StringName) or id.length() > 64:
			continue
		var key := StringName(id)
		if TechniqueDefs.ALL.has(key) and not result.has(key):
			result.append(key)
	return result


## Copie un fichier brut, sans le décoder. Aucun historique n'est écrasé et l'appelant
## ne peut retirer l'original que si la copie est relue et identique.
static func archive_unreadable(path: String) -> String:
	var stamp := Time.get_datetime_string_from_system(true).replace(":", "-")
	var nonce := "%s-%d-%d" % [stamp, OS.get_process_id(), Time.get_ticks_usec()]
	var digest := FileAccess.get_sha256(path)
	if digest.is_empty():
		return ""
	for index: int in range(32):
		var destination := "%s.%s-%d.illisible" % [path, nonce, index]
		if FileAccess.file_exists(destination) or DirAccess.dir_exists_absolute(destination):
			continue
		if DirAccess.copy_absolute(path, destination) != OK or FileAccess.get_sha256(destination) != digest \
				or FileAccess.get_sha256(path) != digest:
			return ""
		return destination
	return ""


## Charge le profil ou récupère les informations disponibles dans le monde existant.
## Une candidate ayant refusé G09 peut lire un secours en mémoire, mais ne doit
## ni archiver ni remplacer l'un des fichiers pendant la session.
static func load_or_migrate(path: String, world_dict: Dictionary, protect_original: bool = false) -> PlayerProfile:
	var d := SaveStore.read(path, KIND)
	var problem := SaveStore.last_error
	var principal_exists := FileAccess.file_exists(path)
	var backup_exists := FileAccess.file_exists(path + ".bak")
	if not d.is_empty():
		var p := from_dict(d)
		p.origin = "secours" if problem != "" else "relu"
		p.read_problem = problem
		p.archive_blocked = protect_original
		if not protect_original and p.origin == "secours" and principal_exists:
			p.archive_blocked = archive_unreadable(path).is_empty()
		return p
	var p := PlayerProfile.new()
	p.archive_blocked = protect_original
	if problem.begins_with(SaveStore.PROFILE_BUDGET_ERROR):
		p.origin = "illisible"
		p.read_problem = problem
		p.archive_blocked = true
		return p
	p.origin = "illisible" if principal_exists or backup_exists else "neuf"
	p.read_problem = problem if p.origin == "illisible" else ""
	if not protect_original and principal_exists and archive_unreadable(path).is_empty():
		p.archive_blocked = true
	if not protect_original and backup_exists and archive_unreadable(path + ".bak").is_empty():
		p.archive_blocked = true
	if not world_dict.is_empty():
		var w: Variant = world_dict.get("techniques_unlocked", [])
		p.add_techniques(w if w is Array else [])
		var started: Variant = world_dict.get("expeditions_started", 0)
		p.expeditions_played = maxi(int(started), 0) if (started is int or started is float) else 0
		p.absorb_world(world_dict, true)
		if p.origin == "neuf":
			p.origin = "migre"
	return p


func save(path: String) -> bool:
	if archive_blocked:
		SaveStore.last_error = read_problem if read_problem.begins_with(SaveStore.PROFILE_BUDGET_ERROR) else 			"copie de sécurité impossible ; fichier de profil d’origine conservé"
		return false
	return SaveStore.write(path, KIND, to_dict())


## V3 : la Faucheuse est-elle débloquée pour ce joueur ? (quête du Sanctuaire, étape V3.6 ; d'ici là : non)
func faucheuse_unlocked() -> bool:
	return ReaperQuest.from_dict(reaper_quest).reaper_unlocked()  # vrai seulement après le boss secret (pas encore en jeu)
