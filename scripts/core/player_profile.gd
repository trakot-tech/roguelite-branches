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
const VERSION: int = 1
const FILE: String = "profil.sav"

var techniques: Array[StringName] = []
var expeditions_played: int = 0
## Clés « graine:numéro » des expéditions déjà comptées (dernières seulement) : rejouer la validation
## d'une expédition après une panne ne la compte jamais deux fois.
var counted: Array[String] = []
const COUNTED_MAX: int = 24
## Diagnostic : "", "neuf", "relu", "migre", "secours" ou "illisible" (fichier mis de côté, profil neuf).
var origin: String = ""


## Chemin du profil : dans le dossier de sauvegarde, à côté du monde. « Nouveau monde » l'épargne
## (SaveStore.archive saute les fichiers dont le nom commence par FILE).
static func path_for(save_dir: String) -> String:
	return save_dir.path_join(FILE)


func to_dict() -> Dictionary:
	return {"version": VERSION, "techniques": techniques.duplicate(), "expeditions_played": expeditions_played, "counted": counted.duplicate()}


## Lecture défensive : types invalides, techniques inconnues et doublons ignorés ; version future
## acceptée en lecture (champs inconnus ignorés). Jamais de plantage.
static func from_dict(d: Dictionary) -> PlayerProfile:
	var p := PlayerProfile.new()
	var raw: Variant = d.get("techniques", [])
	if raw is Array:
		p.add_techniques(raw)
	var n: Variant = d.get("expeditions_played", 0)
	p.expeditions_played = maxi(int(n), 0) if (n is int or n is float) else 0
	var c: Variant = d.get("counted", [])
	for k: Variant in (c if c is Array else []):
		if k is String and not p.counted.has(k):
			p.counted.append(k)
	return p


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
		var key: String = expedition_key(seed_i, int(e["expedition"]))
		if migrating:
			if not counted.has(key):
				counted.append(key)
		elif count_expedition(key):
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
	if not p.save(path):
		return false
	var back := SaveStore.read(path, KIND)
	if back.is_empty() or SaveStore.last_error != "":
		return false
	var q := from_dict(back)
	for t: StringName in p.techniques:
		if not q.techniques.has(t):
			return false
	return q.expeditions_played == p.expeditions_played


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


## Charge le profil. Absent : migration depuis le monde existant (`world_dict`, peut être vide) :
## ses techniques débloquées sont COPIÉES (le monde reste intact et jouable). Illisible : fichier
## mis de côté (.illisible), profil neuf (ou migré depuis le monde s'il y en a un).
static func load_or_migrate(path: String, world_dict: Dictionary) -> PlayerProfile:
	var d := SaveStore.read(path, KIND)
	if not d.is_empty():
		var p := from_dict(d)
		p.origin = "secours" if SaveStore.last_error != "" else "relu"
		return p
	var existed: bool = FileAccess.file_exists(path)
	if existed:
		DirAccess.copy_absolute(path, path + ".illisible")
	var p := PlayerProfile.new()
	p.origin = "illisible" if existed else "neuf"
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
	return SaveStore.write(path, KIND, to_dict())
