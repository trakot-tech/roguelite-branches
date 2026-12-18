class_name SaveStore
extends RefCounted

const LocalData = preload("res://scripts/core/local_data_reader.gd")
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

## Réutilise uniquement une enveloppe déjà décodée et strictement identique.
## Un write relit le temporaire, le principal et le secours : mêmes octets,
## pas besoin de reparcourir tout le corps. Ni checksum seul ni rejet en cache.
const DECODE_CACHE_LIMIT: int = 3
const DECODE_CACHE_TEXT_LIMIT: int = 128 * 1024
static var _decoded_cache: Dictionary = {}

const PROFILE_BUDGET_ERROR := "profil hors budget de lecture"
const FORMAT: int = 1
const WORLD_FILE: String = "monde.sav"
const RECOVERY_FILE: String = "reprise.sav"
const DEFEAT_KIND: String = "reprise_defaite"
const DEFEAT_RUN_ID: String = "defeat_run_id"
static var _web_defeat_purges: Dictionary = {}
static var _web_defeat_next_sync_ms: int = 0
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

const WEB_DEFEAT_REMOVE: String = """
((key) => {
	try { localStorage.removeItem(key); }
	catch {}
})(%s)
"""

# IDBFS de Godot 4.7. La demande force_fs_sync() ne fournit aucun accusé de réception.
# Vérifier le principal dans une transaction de lecture après le remplacement atomique.
const WEB_RECOVERY_CHECK: String = """
((path, spec) => {
	const {expected, absent = [], also = {}, background = false, write_receipt = false, profile_ack = false} =
		typeof spec === "string" ? {expected: spec} : spec;
	// Existing checks outside the Organica Web preview stay unchanged.
	const preview = path.slice(0, path.lastIndexOf("/")).endsWith("/organica_web");
	// IDBFS can return a signed Wasm view. Compare the raw octets (e.g. UTF-8 accents).
	const matchesBytes = (contents, expected) => {
		const actual = (preview || profile_ack) && ArrayBuffer.isView(contents)
			? new Uint8Array(contents.buffer, contents.byteOffset, contents.byteLength) : contents;
		return actual?.length === expected.length && expected.every((byte, i) => byte === actual[i]);
	};
	const states = (window.__rbFileSync ??= new Map());
	const previous = states.get(path);
	if (profile_ack && previous?.profile_ack && previous.expected === expected
		&& (previous.status === "confirmed" || previous.status === "pending")) return;
	previous?.cancel();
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
	const write = {path, profile_ack, expected: profile_ack ? expected : null, status: "pending", cancel: () => finish("superseded")};
	states.set(path, write);
	if (path.endsWith("/reprise.sav")) window.__rbRecoverySync = write;
	if (!background) window.addEventListener("beforeunload", warnBeforeLeaving);
	const timeout = setTimeout(() => finish("failed"), write_receipt ? 20000 : 10000);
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
			if (write_receipt && write.status === "pending") {
				// Le fichier existe déjà dans la FS de Godot. Le dépôt direct
				// évite de perdre le sync du reçu derrière un autre sync en vol.
				const contents = await new Promise((resolve, reject) => {
					const tx = db.transaction("FILE_DATA", "readwrite");
					const store = tx.objectStore("FILE_DATA");
					store.put({timestamp: new Date(), mode: 0o100644, contents: bytes}, path);
					const verify = store.get(path);
					tx.oncomplete = () => resolve(verify.result?.contents);
					tx.onabort = () => reject(tx.error);
				});
				finish(matchesBytes(contents, bytes) ? "confirmed" : "failed");
				return;
			}
			while (write.status === "pending") {
				const entry = await new Promise((resolve, reject) => {
					const tx = db.transaction("FILE_DATA");
					const store = tx.objectStore("FILE_DATA");
					const read = store.get(path);
					const missing = absent.map(file => store.get(file));
					const companions = Object.entries(also).map(([file, value]) => [store.get(file), new TextEncoder().encode(value)]);
					const matches = ([request, expected]) => matchesBytes(request.result?.contents, expected);
					tx.oncomplete = () => resolve(missing.every(entry => entry.result === undefined) && companions.every(matches)
						? read.result : undefined);
					tx.onabort = () => reject(tx.error);
				});
				const contents = entry?.contents;
				if (matchesBytes(contents, bytes)) {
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
static var test_track_write_ticks: bool = false
static var test_write_ticks: Array[int] = []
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
## Un fichier de préparation privé peut différer le sync Web jusqu'à son installation finale.
static func write(path: String, kind: String, payload: Dictionary, terminal: bool = false, keep_previous: bool = true,
		validate: Callable = Callable(), sync_web: bool = true) -> bool:
	if test_count_all_writes:
		test_all_write_calls += 1
	if not test_count_write_path.is_empty() and path == test_count_write_path:
		test_count_write_calls += 1
		if test_track_write_ticks:
			test_write_ticks.append(Time.get_ticks_msec())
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
	if sync_web and OS.has_feature("web") and path.begins_with("user://"):
		# Demander la persistance du fichier final après le remplacement et le secours.
		JavaScriptBridge.force_fs_sync()
		if kind == "reprise" or kind == DEFEAT_KIND:
			_web_check_file(path, FileAccess.get_file_as_string(path))
	last_error = ""
	return true


static func _envelope(kind: String, body: String) -> Dictionary:
	return {"format": FORMAT, "kind": kind, "check": body.hash(), "body": body}


static func new_defeat_run_id() -> String:
	# Ni le monde ni le compteur (que peut ramener un .bak) ne servent de nonce.
	var bytes := Crypto.new().generate_random_bytes(16)
	assert(bytes.size() == 16)
	return bytes.hex_encode()


static func _defeat_run_id_valid(run_id: Variant) -> bool:
	# Le format vide reste réservé aux sauvegardes antérieures, sans nonce.
	if not run_id is String:
		return false
	if run_id == "":
		return true
	if run_id.length() != 32:
		return false
	for i: int in run_id.length():
		if not run_id.substr(i, 1) in "0123456789abcdef":
			return false
	return true


static func same_defeat_run(a: Variant, b: Variant) -> bool:
	return a is String and b is String and a == b


static func _web_defeat_key(path: String, world_seed: int, expedition: int, run_id: String) -> String:
	var scope := "rb:defaite:%s:%d:%d" % [path.sha256_text(), world_seed, expedition]
	return scope if run_id.is_empty() else scope + ":" + run_id


## Avant de toucher à la reprise, enregistrer l'issue par une voie indépendante.
## Sur le Web : la copie IDBFS possède son propre suivi ; vrai signifie reçu synchrone.
static func record_recovery_defeat(path: String, world_seed: int, expedition: int,
		fallen: Array[Dictionary], run_id: String = "", outcome: String = "echec") -> bool:
	if expedition <= 0 or not _defeat_run_id_valid(run_id):
		return false
	var marker := {"world_seed": world_seed, "expedition": expedition, DEFEAT_RUN_ID: run_id,
		"fallen": fallen}
	if outcome == "abandon":
		marker["outcome"] = "abandon"
	var receipt_path := path + ".defaite"
	if _web_path(path):
		# Ne pas confondre l'accusé d'un ancien reçu avec celui de cette écriture.
		cancel_web_recovery_check(receipt_path)
		var key := _web_defeat_key(path, world_seed, expedition, run_id)
		var envelope := var_to_str(_envelope(DEFEAT_KIND, var_to_str(marker)))
		# Le pont Web peut rendre le booléen JS sous forme d'entier.
		var expression := WEB_DEFEAT_WRITE % [JSON.stringify(key), JSON.stringify(envelope)]
		var durable: Variant = JavaScriptBridge.eval("(%s) ? 'confirmed' : 'failed'" % expression, true)
		var ok := write(receipt_path, DEFEAT_KIND, marker, false, false)
		if durable is String and durable == "confirmed":
			return true
		if ok:
			_web_check_file(receipt_path, {"expected": FileAccess.get_file_as_string(receipt_path),
				"write_receipt": true})
		return false
	return write(receipt_path, DEFEAT_KIND, marker, false, false)


## Un reçu s'applique aussi au secours d'une visite antérieure de la même
## expédition. Il ne rend pas une sauvegarde absente ou étrangère récupérable.
static func apply_recovery_defeat(path: String, snap: Dictionary) -> Dictionary:
	var saved_run: Variant = snap.get("run")
	var saved_world: Variant = snap.get("world")
	if not saved_run is Dictionary or not saved_world is Dictionary:
		return snap
	var seed_value: Variant = saved_world.get("world_seed")
	var expedition: Variant = saved_run.get("expedition")
	var run_id: Variant = saved_run.get(DEFEAT_RUN_ID, "")
	if not seed_value is int or not expedition is int or expedition <= 0 or not _defeat_run_id_valid(run_id):
		return snap
	var read_error := last_error  # préserver le diagnostic principal/secours
	var marker: Dictionary = {}
	if _web_path(path):
		var saved: Variant = JavaScriptBridge.eval(WEB_DEFEAT_READ %
			JSON.stringify(_web_defeat_key(path, seed_value, expedition, run_id)), true)
		if saved is String and not saved.is_empty():
			marker = _decode_envelope(saved, DEFEAT_KIND)
	if not _recovery_defeat_matches(marker, seed_value, expedition, run_id):
		marker = read(path + ".defaite", DEFEAT_KIND)
	last_error = read_error
	if _recovery_defeat_matches(marker, seed_value, expedition, run_id):
		var terminal := snap.duplicate(true)
		terminal["failed"] = true
		terminal["fallen_this_run"] = marker["fallen"]
		if marker.get("outcome") == "abandon":
			terminal["rescue_abandon"] = true
		return terminal
	return snap


static func _recovery_defeat_matches(marker: Dictionary, world_seed: int, expedition: int,
		run_id: String) -> bool:
	return marker.get("world_seed") is int and marker.get("world_seed") == world_seed \
		and marker.get("expedition") is int and marker.get("expedition") == expedition \
		and same_defeat_run(marker.get(DEFEAT_RUN_ID, ""), run_id) and marker.get("fallen") is Array


# Les deux fichiers sont synchronisés par IDBFS depuis le FS de Godot. Une seule
# transaction vérifie leurs instantanés binaires; aucun effacement ne précède son succès.
const WEB_ORGANICA_ARCHIVE_CHECK: String = """
((key, expected) => {
	const states = (window.__rbFileSync ??= new Map());
	states.get(key)?.cancel();
	const warning = event => {
		event.preventDefault();
		event.returnValue = "";
	};
	const finish = status => {
		if (state.status !== "pending") return;
		state.status = status;
		clearTimeout(timer);
		window.removeEventListener("beforeunload", warning);
	};
	const state = {status: "pending", cancel: () => finish("superseded")};
	const timer = setTimeout(() => finish("failed"), 10000);
	states.set(key, state);
	window.addEventListener("beforeunload", warning);
	const files = Object.entries(expected);
	(async () => {
		let db;
		try {
			db = await new Promise((resolve, reject) => {
				const request = indexedDB.open("/userfs");
				request.onupgradeneeded = () => request.transaction.abort();
				request.onerror = () => reject(request.error);
				request.onsuccess = () => resolve(request.result);
			});
			while (state.status === "pending") {
				const contents = await new Promise((resolve, reject) => {
					const tx = db.transaction("FILE_DATA", "readonly");
					const store = tx.objectStore("FILE_DATA");
					const reads = files.map(([path]) => store.get(path));
					tx.oncomplete = () => resolve(reads.map(read => read.result?.contents));
					tx.onabort = () => reject(tx.error);
				});
				const matches = await Promise.all(contents.map(async (value, index) => {
					if (!ArrayBuffer.isView(value)) return false;
					const raw = new Uint8Array(value.buffer, value.byteOffset, value.byteLength);
					const hash = new Uint8Array(await crypto.subtle.digest("SHA-256", raw));
					const hex = Array.from(hash, byte => byte.toString(16).padStart(2, "0")).join("");
					return hex === files[index][1];
				}));
				if (matches.every(Boolean)) {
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


static func _web_path(path: String) -> bool:
	return OS.has_feature("web") and path.begins_with("user://")


static func _web_check_file(path: String, spec: Variant) -> void:
	JavaScriptBridge.eval(WEB_RECOVERY_CHECK % [
		JSON.stringify(ProjectSettings.globalize_path(path)), JSON.stringify(spec)], true)


## L'ACK réseau exige le profil principal exact dans IndexedDB, y compris au renvoi
## d'un ID déjà en mémoire. Un changement de fichier invalide le contrôle précédent.
static func coop_profile_synced(path: String, ids: Array[String]) -> bool:
	if not OS.has_feature("web"):
		return true
	if not _web_path(path) or ids.is_empty():
		return false
	var file := LocalData.read_text(path, LocalData.PROFILE_SAVE_LIMIT)
	if not file.has("text") or file["text"].is_empty():
		return false
	var current: String = file["text"]
	var previous_error := last_error
	var payload := _decode_envelope(current, "profil")
	last_error = previous_error
	var receipts: Variant = payload.get("coop_receipts")
	if not receipts is Dictionary or not ids.all(func(id: String) -> bool: return receipts.get(id) == true):
		return false
	if web_recovery_status(path) == "failed":
		JavaScriptBridge.force_fs_sync()
	_web_check_file(path, {"expected": current, "profile_ack": true, "background": true})
	return web_recovery_status(path) == "confirmed"


## État de la dernière écriture de ce fichier dans IndexedDB, distinct des autres.
static func web_recovery_status(path: String) -> String:
	if not _web_path(path):
		return ""
	var status: Variant = JavaScriptBridge.eval(
		"window.__rbFileSync?.get(%s)?.status ?? ''" % JSON.stringify(ProjectSettings.globalize_path(path)), true)
	return String(status) if status is String else "failed"


static func cancel_web_recovery_check(path: String) -> void:
	if _web_path(path):
		JavaScriptBridge.eval("((path) => {const files = window.__rbFileSync; if (files) { files.get(path)?.cancel(); files.delete(path); }})(%s)" %
			JSON.stringify(ProjectSettings.globalize_path(path)), true)


## Sur Web, une transaction doit voir le monde clos et l’ancienne reprise absente.
## L’essai qui enchaîne deux expéditions peut prouver à la place une nouvelle reprise distincte.
static func retire_closed_defeat(path: String, world_pathname: String, world_seed: int,
		expedition: int, run_id: String, replacement_id: String = "") -> void:
	if expedition <= 0 or not _defeat_run_id_valid(run_id) or not FileAccess.file_exists(world_pathname):
		return
	var read_error := last_error
	var absent: Array[String] = []
	var also := {}
	if replacement_id == "":
		if FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak"):
			return
		absent.assign([ProjectSettings.globalize_path(path), ProjectSettings.globalize_path(path) + ".bak"])
	else:
		if not _web_path(path) or replacement_id == run_id or not _defeat_run_id_valid(replacement_id):
			return
		# Chaque fichier encore présent doit appartenir à la nouvelle expédition, pas au reçu clos.
		for candidate: String in [path, path + ".bak"]:
			if candidate != path and not FileAccess.file_exists(candidate):
				absent.append(ProjectSettings.globalize_path(candidate))
				continue
			var snap := _read_one(candidate, "reprise")
			last_error = read_error
			if (not snap.get("run") is Dictionary or snap["run"].get(DEFEAT_RUN_ID) != replacement_id
					or not snap.get("world") is Dictionary or snap["world"].get("world_seed") != world_seed
					or snap.get("failed", false) != false):
				return
			also[ProjectSettings.globalize_path(candidate)] = FileAccess.get_file_as_string(candidate)

	var side_path := path + ".defaite"
	var has_receipt := FileAccess.file_exists(side_path) \
		and _recovery_defeat_matches(read(side_path, DEFEAT_KIND), world_seed, expedition, run_id)
	if not has_receipt and _web_path(path):
		var raw: Variant = JavaScriptBridge.eval(WEB_DEFEAT_READ % JSON.stringify(
			_web_defeat_key(path, world_seed, expedition, run_id)), true)
		has_receipt = raw is String and not raw.is_empty() \
			and _recovery_defeat_matches(_decode_envelope(raw, DEFEAT_KIND), world_seed, expedition, run_id)
	var closed := has_receipt and _world_has_defeat_closure(world_pathname, world_seed, expedition, run_id)
	last_error = read_error
	if not closed:
		return
	if not _web_path(path):
		_remove_closed_defeat(path, world_seed, expedition, run_id)
		return
	_web_defeat_purges[path] = {"world_path": world_pathname, "world_seed": world_seed,
		"expedition": expedition, DEFEAT_RUN_ID: run_id}
	_web_check_file(world_pathname, {"expected": FileAccess.get_file_as_string(world_pathname),
		"absent": absent, "also": also, "background": true})
	JavaScriptBridge.force_fs_sync()


## Une fermeture avant le nettoyage asynchrone ne perd pas le reçu. Au
## prochain démarrage, retenter seulement si le monde clôturé est encore présent.
static func retire_orphaned_defeat(path: String, world_pathname: String, replacement_id: String = "") -> void:
	var read_error := last_error
	var marker := read(path + ".defaite", DEFEAT_KIND)
	last_error = read_error
	if marker.get("world_seed") is int and marker.get("expedition") is int \
			and _defeat_run_id_valid(marker.get(DEFEAT_RUN_ID, "")):
		retire_closed_defeat(path, world_pathname, marker["world_seed"],
			marker["expedition"], marker.get(DEFEAT_RUN_ID, ""), replacement_id)


static func _world_has_defeat_closure(path: String, seed_value: int, expedition: int, run_id: String) -> bool:
	# La copie de secours est utile en lecture, mais ne prouve pas l'issue de cette écriture.
	var saved: Variant = _read_one(path, "monde").get("world")
	if not saved is Dictionary or not saved.get("world_seed") is int or saved["world_seed"] != seed_value:
		return false
	var history: Variant = saved.get("expedition_log", [])
	if not history is Array:
		return false
	return history.any(func(e: Variant) -> bool: return e is Dictionary \
		and e.get("expedition") is int and e["expedition"] == expedition \
		and same_defeat_run(e.get(DEFEAT_RUN_ID, ""), run_id))


## La vérification traverse les changements d'arène ; ne jamais supprimer sur timeout.
static func pump_closed_defeat_purges() -> void:
	for path: String in _web_defeat_purges.keys():
		var entry: Dictionary = _web_defeat_purges[path]
		var status := web_recovery_status(entry["world_path"])
		if status == "pending":
			retry_web_defeat_sync()
			continue
		_web_defeat_purges.erase(path)
		if status == "confirmed":
			_remove_closed_defeat(path, entry["world_seed"], entry["expedition"], entry[DEFEAT_RUN_ID])


## Godot n'enfile pas forcément un nouveau sync demandé pendant son sync
## précédent. Relancer à cadence bornée uniquement pendant cette vérification.
static func retry_web_defeat_sync() -> void:
	var now := Time.get_ticks_msec()
	if OS.has_feature("web") and now >= _web_defeat_next_sync_ms:
		_web_defeat_next_sync_ms = now + 1000
		JavaScriptBridge.force_fs_sync()


static func _remove_closed_defeat(path: String, seed_value: int, expedition: int, run_id: String) -> void:
	var receipt_path := path + ".defaite"
	var previous_error := last_error
	# Ne jamais effacer le fichier d'une autre expédition entre-temps.
	if _recovery_defeat_matches(read(receipt_path, DEFEAT_KIND), seed_value, expedition, run_id):
		clear(receipt_path)
		if _web_path(receipt_path):
			JavaScriptBridge.force_fs_sync()
	last_error = previous_error
	if _web_path(path):
		JavaScriptBridge.eval(WEB_DEFEAT_REMOVE % JSON.stringify(
			_web_defeat_key(path, seed_value, expedition, run_id)), true)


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
	# Un principal historique trop grand peut contenir des reçus absents du secours.
	# Ni revenir silencieusement en arrière ni rendre un profil neuf réinscriptible.
	if kind == "profil" and last_error.begins_with(PROFILE_BUDGET_ERROR):
		return {}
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
	var file := LocalData.read_text(path, LocalData.PROFILE_SAVE_LIMIT if kind == "profil" else LocalData.SAVE_LIMIT)
	if not file.has("text"):
		var problem: String = file.get("error", "")
		if kind == "profil" and problem == "taille hors limites":
			last_error = "%s (%s)" % [PROFILE_BUDGET_ERROR, problem]
		else:
			last_error = "contenu non autorisé (%s)" % problem
		return {}
	return _decode_envelope(file["text"], kind, expected_body, validate)


static func _decode_envelope(text: String, kind: String, expected_body: String = "", validate: Callable = Callable()) -> Dictionary:
	var cached: Variant = _decoded_cache.get(text)
	if cached is Dictionary and cached["kind"] == kind:
		if expected_body != "" and cached["body"] != expected_body:
			last_error = "le fichier relu ne contient pas la nouvelle écriture"
			return {}
		var copy: Dictionary = cached["payload"].duplicate(true)
		return _validate_payload(copy, validate)
	var profile := kind == "profil"
	var limit: int = LocalData.PROFILE_SAVE_LIMIT if profile else LocalData.SAVE_LIMIT
	var decoded := LocalData.decode(text, limit)
	if not decoded.has("value"):
		last_error = "contenu non autorisé (%s)" % decoded.get("error")
		return {}
	if not decoded["value"] is Dictionary:
		last_error = "illisible"
		return {}
	var e: Dictionary = decoded["value"]
	if e.size() != 4 or not e.get("format") is int or e["format"] != FORMAT 			or not e.get("kind") is String or e["kind"] != kind:
		last_error = "format ou nature inattendus"
		return {}
	if not e.get("body") is String or not e.get("check") is int:
		last_error = "contenu invalide"
		return {}
	var body: String = e["body"]
	if body.hash() != e["check"]:
		last_error = "somme de contrôle invalide (fichier altéré)"
		return {}
	if expected_body != "" and body != expected_body:
		last_error = "le fichier relu ne contient pas la nouvelle écriture"
		return {}
	decoded = LocalData.decode(body, limit, profile)
	if not decoded.has("value"):
		var problem: String = decoded.get("error", "")
		if profile and problem in [LocalData.RECEIPT_LIMIT_ERROR, LocalData.STRUCTURE_LIMIT_ERROR, "taille hors limites"]:
			last_error = "%s (%s)" % [PROFILE_BUDGET_ERROR, problem]
		else:
			last_error = "contenu non autorisé (%s)" % problem
		return {}
	if not decoded["value"] is Dictionary:
		last_error = "contenu invalide"
		return {}
	var payload: Dictionary = decoded["value"]
	if text.length() <= DECODE_CACHE_TEXT_LIMIT and text.to_utf8_buffer().size() <= DECODE_CACHE_TEXT_LIMIT:
		if _decoded_cache.size() >= DECODE_CACHE_LIMIT:
			_decoded_cache.erase(_decoded_cache.keys()[0])
		_decoded_cache[text] = {"kind": kind, "body": body, "payload": payload.duplicate(true)}
	return _validate_payload(payload, validate)


static func _validate_payload(payload: Dictionary, validate: Callable) -> Dictionary:
	if validate.is_valid() and not validate.call(payload):
		last_error = "contenu de reprise invalide"
		return {}
	return payload


## L'essai Organica conserve les octets même s'ils ne sont plus décodables.
## Seuls le principal et son secours sont archivés, côte à côte dans le dossier isolé.
static func prepare_organica_archive(path: String) -> Dictionary:
	last_error = ""
	var dir := path.get_base_dir()
	var test_dir := not OS.has_feature("web") and dir.begins_with("user://test_organica_web_") \
		and dir.get_file() == dir.trim_prefix("user://")
	if path.get_file() != RECOVERY_FILE or (dir != "user://organica_web" and not test_dir):
		last_error = "chemin de reprise isolé requis"
		return {}
	var sources: Dictionary = {}
	for src: String in [path, path + ".bak"]:
		if FileAccess.file_exists(src):
			var digest := FileAccess.get_sha256(src)
			if digest.is_empty():
				last_error = "reprise illisible pour la copie brute"
				return {}
			sources[src] = digest
	if sources.is_empty():
		last_error = "aucune reprise à archiver"
		return {}
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var suffix: String
	var collision := true
	while collision:
		suffix = ".%s_%s.illisible" % [stamp, Crypto.new().generate_random_bytes(8).hex_encode()]
		collision = false
		for src: String in sources:
			if FileAccess.file_exists(src + suffix) or FileAccess.file_exists(src + suffix + ".tmp") \
					or DirAccess.dir_exists_absolute(src + suffix) or DirAccess.dir_exists_absolute(src + suffix + ".tmp"):
				collision = true
	var archived: Dictionary = {}
	for src: String in sources:
		var dest := src + suffix
		var tmp := dest + ".tmp"
		if DirAccess.copy_absolute(src, tmp) != OK or FileAccess.get_sha256(tmp) != sources[src] \
				or DirAccess.rename_absolute(tmp, dest) != OK or FileAccess.get_sha256(dest) != sources[src]:
			for made: String in archived:
				DirAccess.remove_absolute(made)
			DirAccess.remove_absolute(tmp)
			DirAccess.remove_absolute(dest)
			last_error = "copie et relecture de l’archive impossibles"
			return {}
		archived[dest] = sources[src]
	var key: String = archived.keys()[0]
	if _web_path(path):
		var web_hashes := {}
		for dest: String in archived:
			web_hashes[ProjectSettings.globalize_path(dest)] = archived[dest]
		JavaScriptBridge.eval(WEB_ORGANICA_ARCHIVE_CHECK % [
			JSON.stringify(ProjectSettings.globalize_path(key)), JSON.stringify(web_hashes)], true)
		JavaScriptBridge.force_fs_sync()
	return {"key": key, "sources": sources, "archives": archived}


static func organica_archive_status(prepared: Dictionary) -> String:
	if prepared.is_empty():
		return "failed"
	var key: String = prepared["key"]
	if not _web_path(key):
		return "confirmed"
	var status := web_recovery_status(key)
	return status if not status.is_empty() else "failed"


static func retire_archived_organica_recovery(path: String, prepared: Dictionary) -> bool:
	last_error = ""
	if organica_archive_status(prepared) != "confirmed":
		last_error = "archive non confirmée"
		return false
	var sources: Dictionary = prepared["sources"]
	for src: String in [path, path + ".bak"]:
		if FileAccess.file_exists(src) != sources.has(src) \
				or (sources.has(src) and FileAccess.get_sha256(src) != sources[src]):
			last_error = "la reprise a changé pendant l’archivage"
			return false
	for archived: String in prepared["archives"]:
		if FileAccess.get_sha256(archived) != prepared["archives"][archived]:
			last_error = "l’archive relue a changé"
			return false
	cancel_web_recovery_check(prepared["key"])
	clear(path)
	if FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak"):
		last_error = "ancien fichier conservé : retrait incomplet"
		return false
	return true

## Efface un point de reprise (retour au refuge, abandon) : fichier, temporaire et secours.
static func clear(path: String) -> void:
	for p: String in [path, path + ".tmp", path + ".bak", path + ".bak.tmp", path + ".rest.tmp"]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	cancel_web_recovery_check(path)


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
