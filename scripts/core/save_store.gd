class_name SaveStore
extends RefCounted
## Fichiers de sauvegarde (J6). Deux fichiers, deux rôles distincts [V] :
## - « monde » : sauvegarde NORMALE, écrite au refuge entre deux expéditions (monde, déblocages,
##   conséquences du conflit, jalons). Jamais écrite en pleine expédition.
## - « reprise » : point de reprise TECHNIQUE, écrit par l'hôte à l'entrée de chaque secteur
##   d'expédition, effacé au retour au refuge. Il ne sert qu'après une panne de l'hôte (aucun
##   bouton « sauvegarder/recharger » [V]) : on repart au début du dernier secteur, avec le monde,
##   l'épisode du conflit, la route et les inventaires TELS QU'ILS ÉTAIENT à cette entrée.
##
## Format : texte Godot (var_to_str : types conservés, aucun objet) dans une enveloppe versionnée
## avec somme de contrôle. Écriture atomique : fichier temporaire, puis remplacement ; la version
## précédente est gardée en « .bak » et relue si le fichier principal est illisible ou altéré.

const FORMAT: int = 1
const WORLD_FILE: String = "monde.sav"
const RECOVERY_FILE: String = "reprise.sav"
const DEFEAT_KIND: String = "reprise_defaite"
const WEB_DEFEAT_WRITE: String = """
((key, receipt) => {
	try {
		localStorage.setItem(key, receipt);
		return localStorage.getItem(key) === receipt;
	} catch { return false; }
})(%s, %s)
"""
const WEB_DEFEAT_READ: String = """
((key) => {
	try { return localStorage.getItem(key) ?? ""; }
	catch { return ""; }
})(%s)
"""

# IDBFS de Godot 4.7. La demande force_fs_sync() ne fournit aucun accusé de réception.
# Vérifier le principal dans une transaction de lecture après le remplacement atomique.
const WEB_RECOVERY_CHECK: String = """
((path, expected) => {
	const previous = window.__rbRecoverySync;
	if (previous) previous.cancel();
	const warnBeforeLeaving = event => {
		event.preventDefault();
		event.returnValue = "";
	};
	const finish = status => {
		if (write.status !== "pending") return;
		write.status = status;
		clearTimeout(timeout);
		window.removeEventListener("beforeunload", warnBeforeLeaving);
	};
	const write = {path, status: "pending", cancel: () => finish("superseded")};
	window.__rbRecoverySync = write;
	window.addEventListener("beforeunload", warnBeforeLeaving);
	const timeout = setTimeout(() => finish("failed"), 10000);
	(async () => {
		let db;
		try {
			db = await new Promise((resolve, reject) => {
				const request = indexedDB.open("/userfs");
				request.onupgradeneeded = () => request.transaction.abort();
				request.onerror = () => reject(request.error);
				request.onsuccess = () => resolve(request.result);
			});
			const bytes = new TextEncoder().encode(expected);
			while (write.status === "pending") {
				const entry = await new Promise((resolve, reject) => {
					const tx = db.transaction("FILE_DATA");
					const read = tx.objectStore("FILE_DATA").get(path);
					tx.oncomplete = () => resolve(read.result);
					tx.onabort = () => reject(tx.error);
				});
				const contents = entry?.contents;
				if (contents?.length === bytes.length && bytes.every((byte, i) => byte === contents[i])) {
					finish("confirmed");
					break;
				}
				await new Promise(resolve => setTimeout(resolve, 50));
			}
		} catch {
			finish("failed");
		} finally {
			db?.close();
		}
	})();
})(%s, %s)
"""


## Dernière erreur de lecture (diagnostic, message au joueur).
static var last_error: String = ""
## Avertissement non bloquant de la dernière écriture (ex. copie de secours impossible) : "" = aucun.
static var last_warning: String = ""
## Compteur opt-in du pilote réseau, limité au chemin testé.
static var test_count_write_path: String = ""
static var test_count_write_calls: int = 0
static var test_count_all_writes: bool = false
static var test_all_write_calls: int = 0


static func world_path(dir: String) -> String:
	return dir.path_join(WORLD_FILE)


static func recovery_path(dir: String) -> String:
	return dir.path_join(RECOVERY_FILE)


static func recovery_exists(dir: String) -> bool:
	if dir.is_empty():
		return false
	var path := recovery_path(dir)
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")


## Écrit `payload` de façon atomique. Retourne vrai si le fichier final est en place et relisible.
## Sur le Web, la persistance du point de reprise se vérifie séparément.
## Une issue terminale peut remplacer aussi le secours une fois le principal vérifié.
## Une réparation depuis le secours protège cette copie pendant le remplacement.
## Le filtre facultatif contrôle aussi l’état du principal avant sa copie en secours.
static func write(path: String, kind: String, payload: Dictionary, terminal: bool = false, keep_previous: bool = true, validate: Callable = Callable()) -> bool:
	if test_count_all_writes:
		test_all_write_calls += 1
	if not test_count_write_path.is_empty() and path == test_count_write_path:
		test_count_write_calls += 1
	last_warning = ""
	var dir: String = path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir):
		DirAccess.make_dir_recursive_absolute(dir)
	var body: String = var_to_str(payload)
	var env := _envelope(kind, body)
	var tmp: String = path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		last_error = "écriture impossible (%s)" % tmp
		return false
	f.store_string(var_to_str(env))
	f.flush()
	f.close()
	# 1. Le temporaire doit être relisible AVANT de toucher à quoi que ce soit.
	if _read_one(tmp, kind).is_empty():
		var why: String = last_error
		DirAccess.remove_absolute(tmp)
		last_error = "temporaire illisible (%s)" % why
		return false
	# 2. Copie de secours : seulement depuis un principal VALIDE (un principal altéré n'écrase jamais
	# la dernière bonne copie), via un temporaire vérifié puis renommage. Un secours impossible à
	# écrire ne bloque PAS la sauvegarde du principal : l'avertissement est consigné (last_warning)
	# et l'appelant le montre au joueur.
	var had_valid: bool = false
	if FileAccess.file_exists(path):
		had_valid = not _read_one(path, kind, "", validate).is_empty()
		if had_valid and keep_previous and not _refresh_backup(path, kind):
			last_warning = "copie de secours non mise à jour (%s)" % path.get_file()
	# 3. Remplacement par renommage. Le principal n'est JAMAIS supprimé tant que le remplacement
	# n'est pas confirmé ; s'il est déjà invalide (rien à protéger), on peut le retirer et réessayer.
	var err: Error = DirAccess.rename_absolute(tmp, path)
	if err != OK and not had_valid:
		DirAccess.remove_absolute(path)
		err = DirAccess.rename_absolute(tmp, path)
	if err != OK:
		DirAccess.remove_absolute(tmp)
		last_error = "remplacement impossible (%s) — fichier précédent conservé" % error_string(err)
		return false
	# 4. Le NOUVEAU fichier doit être relisible (pas la copie de secours) ; sinon on restaure.
	if _read_one(path, kind, body).is_empty():
		var why2: String = last_error
		var restored: bool = had_valid and _restore_from_backup(path, kind)
		last_error = "fichier écrit illisible (%s)%s" % [why2, "" if restored or not had_valid else " ET restauration du secours impossible"]
		return false
	if terminal:
		last_warning = "" if _refresh_backup(path, kind) else "issue non recopiée dans le secours"
	if OS.has_feature("web") and path.begins_with("user://"):
		# Demander la persistance du fichier final après le remplacement et le secours.
		JavaScriptBridge.force_fs_sync()
		if kind == "reprise":
			JavaScriptBridge.eval(WEB_RECOVERY_CHECK % [
				JSON.stringify(ProjectSettings.globalize_path(path)),
				JSON.stringify(FileAccess.get_file_as_string(path)),
			], true)
	last_error = ""
	return true


static func _envelope(kind: String, body: String) -> Dictionary:
	return {"format": FORMAT, "kind": kind, "check": body.hash(), "body": body}


static func _web_defeat_key(path: String, world_seed: int, expedition: int) -> String:
	# La clé ne contient que l'identité de cette sauvegarde et de cette partie.
	return "rb:defaite:%s:%d:%d" % [path.sha256_text(), world_seed, expedition]


## Avant de toucher à la reprise, enregistrer l'issue par une voie indépendante.
## Sur le Web, localStorage est synchrone : le tampon IndexedDB peut être perdu
## en fermant immédiatement l'onglet. Ne pas effacer ce reçu au Refuge avant
## la persistance du monde ; son identité le rend inoffensif pour les autres parties.
static func record_recovery_defeat(path: String, world_seed: int, expedition: int, fallen: Array[Dictionary]) -> bool:
	if expedition <= 0:
		return false
	var marker := {"world_seed": world_seed, "expedition": expedition, "fallen": fallen}
	if OS.has_feature("web") and path.begins_with("user://"):
		var key := _web_defeat_key(path, world_seed, expedition)
		var envelope := var_to_str(_envelope(DEFEAT_KIND, var_to_str(marker)))
		var durable: Variant = JavaScriptBridge.eval(WEB_DEFEAT_WRITE % [
			JSON.stringify(key), JSON.stringify(envelope)], true)
		# La copie IDBFS sert en plus si localStorage est indisponible.
		write(path + ".defaite", DEFEAT_KIND, marker, false, false)
		return durable == true
	return write(path + ".defaite", DEFEAT_KIND, marker, false, false)


## Un reçu s'applique aussi au secours d'une visite antérieure de la même
## expédition. Il ne rend pas une sauvegarde absente ou étrangère récupérable.
static func apply_recovery_defeat(path: String, snap: Dictionary) -> Dictionary:
	var saved_run: Variant = snap.get("run")
	var saved_world: Variant = snap.get("world")
	if not saved_run is Dictionary or not saved_world is Dictionary:
		return snap
	var seed_value: Variant = saved_world.get("world_seed")
	var expedition: Variant = saved_run.get("expedition")
	if not seed_value is int or not expedition is int or expedition <= 0:
		return snap
	var read_error := last_error  # préserver le diagnostic principal/secours
	var marker: Dictionary = {}
	if OS.has_feature("web") and path.begins_with("user://"):
		var saved: Variant = JavaScriptBridge.eval(WEB_DEFEAT_READ %
			JSON.stringify(_web_defeat_key(path, seed_value, expedition)), true)
		if saved is String and not saved.is_empty():
			marker = _decode_envelope(saved, DEFEAT_KIND)
	if not _recovery_defeat_matches(marker, seed_value, expedition):
		marker = read(path + ".defaite", DEFEAT_KIND)
	last_error = read_error
	if _recovery_defeat_matches(marker, seed_value, expedition):
		var terminal := snap.duplicate(true)
		terminal["failed"] = true
		terminal["fallen_this_run"] = marker["fallen"]
		return terminal
	return snap


static func _recovery_defeat_matches(marker: Dictionary, world_seed: int, expedition: int) -> bool:
	return marker.get("world_seed") is int and marker.get("world_seed") == world_seed \
		and marker.get("expedition") is int and marker.get("expedition") == expedition \
		and marker.get("fallen") is Array


## État de la dernière écriture du point de reprise dans IndexedDB.
static func web_recovery_status(path: String) -> String:
	if not OS.has_feature("web") or not path.begins_with("user://"):
		return ""
	var status: Variant = JavaScriptBridge.eval(
		"window.__rbRecoverySync?.path === %s ? window.__rbRecoverySync.status : ''" %
		JSON.stringify(ProjectSettings.globalize_path(path)), true)
	return String(status) if status is String else "failed"


## Copie `path` en `.bak` via un temporaire vérifié (le secours existant reste intact en cas d'échec).
static func _refresh_backup(path: String, kind: String) -> bool:
	var btmp: String = path + ".bak.tmp"
	if DirAccess.copy_absolute(path, btmp) != OK or _read_one(btmp, kind).is_empty():
		DirAccess.remove_absolute(btmp)
		return false
	if DirAccess.rename_absolute(btmp, path + ".bak") != OK:
		DirAccess.remove_absolute(btmp)
		return false
	return true


## Remet le secours à la place d'un principal invalide, via temporaire vérifié.
static func _restore_from_backup(path: String, kind: String) -> bool:
	var rtmp: String = path + ".rest.tmp"
	var ok: bool = DirAccess.copy_absolute(path + ".bak", rtmp) == OK and not _read_one(rtmp, kind).is_empty() \
			and DirAccess.rename_absolute(rtmp, path) == OK
	if not ok:
		DirAccess.remove_absolute(rtmp)
	return ok


## Lit un fichier ; {} si absent, illisible, d'une autre nature, d'un autre format ou altéré.
## Essaie la copie de secours si le fichier principal est inutilisable ou refusé par le filtre.
static func read(path: String, kind: String, validate: Callable = Callable()) -> Dictionary:
	var d := _read_one(path, kind, "", validate)
	if d.is_empty() and FileAccess.file_exists(path + ".bak"):
		var reason: String = last_error
		d = _read_one(path + ".bak", kind, "", validate)
		if not d.is_empty():
			last_error = "fichier principal inutilisable (%s) : copie de secours relue" % reason
	return d


static func _read_one(path: String, kind: String, expected_body: String = "", validate: Callable = Callable()) -> Dictionary:
	last_error = ""
	if not FileAccess.file_exists(path):
		last_error = "absent"
		return {}
	return _decode_envelope(FileAccess.get_file_as_string(path), kind, expected_body, validate)


static func _decode_envelope(text: String, kind: String, expected_body: String = "", validate: Callable = Callable()) -> Dictionary:
	# Une sauvegarde ne contient que des données : tout objet sérialisé est refusé d'emblée.
	var forbidden := RegEx.create_from_string("(Object|Resource|SubResource|ExtResource)\\s*\\(")
	if forbidden.search(text) != null:
		last_error = "contenu non autorisé"
		return {}
	var env: Variant = str_to_var(text)
	if not (env is Dictionary) or not (env as Dictionary).has("body"):
		last_error = "illisible"
		return {}
	var e: Dictionary = env
	if int(e.get("format", -1)) != FORMAT or String(e.get("kind", "")) != kind:
		last_error = "format ou nature inattendus"
		return {}
	var body: String = String(e["body"])
	if body.hash() != int(e.get("check", 0)):
		last_error = "somme de contrôle invalide (fichier altéré)"
		return {}
	if expected_body != "" and body != expected_body:
		last_error = "le fichier relu ne contient pas la nouvelle écriture"
		return {}
	var payload: Variant = str_to_var(body)
	if not (payload is Dictionary):
		last_error = "contenu invalide"
		return {}
	if validate.is_valid() and not validate.call(payload):
		last_error = "contenu de reprise invalide"
		return {}
	return payload


## Efface un point de reprise (retour au refuge, abandon) : fichier, temporaire et secours.
static func clear(path: String) -> void:
	for p: String in [path, path + ".tmp", path + ".bak", path + ".bak.tmp", path + ".rest.tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	if OS.has_feature("web") and path.begins_with("user://"):
		JavaScriptBridge.eval("if (window.__rbRecoverySync?.path === %s) window.__rbRecoverySync.cancel()" %
			JSON.stringify(ProjectSettings.globalize_path(path)), true)


## « Nouveau monde » (J7) : ARCHIVE le monde actuel (monde, reprise, copies de secours) dans
## user://archives_mondes/<date>/ puis vide le dossier de sauvegarde. Rien n'est effacé sans copie.
## Retourne le dossier d'archive. "" = rien à archiver (last_error vide) ou ÉCHEC (last_error
## renseigné : l'ancien monde est alors intact et l'archive partielle est retirée).
static func archive(dir: String) -> String:
	last_error = ""
	if not DirAccess.dir_exists_absolute(dir):
		return ""
	var files: Array[String] = []
	for f: String in DirAccess.get_files_at(dir):
		if not f.begins_with(PlayerProfile.FILE):  # le profil du joueur survit au changement de monde (unité 7)
			files.append(f)
	if files.is_empty():
		return ""
	var stamp: String = Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var dest: String = "user://archives_mondes".path_join("monde_" + stamp)
	var n: int = 1
	while DirAccess.dir_exists_absolute(dest):
		n += 1
		dest = "user://archives_mondes".path_join("monde_%s_%d" % [stamp, n])
	DirAccess.make_dir_recursive_absolute(dest)
	for f: String in files:
		if DirAccess.copy_absolute(dir.path_join(f), dest.path_join(f)) != OK:
			last_error = "copie impossible : " + f
			for g: String in DirAccess.get_files_at(dest):
				DirAccess.remove_absolute(dest.path_join(g))
			DirAccess.remove_absolute(dest)
			return ""
	for f: String in files:
		if DirAccess.remove_absolute(dir.path_join(f)) != OK:
			last_error = "suppression impossible : %s (l'archive complète existe : %s)" % [f, dest]
	return dest
