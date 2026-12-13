class_name P04G09WebBackup
extends RefCounted
## G09 Web : autorise uniquement une sauvegarde de précaution déjà confirmée dans
## IndexedDB. Ce helper ne modifie ni le principal, ni le montage Wasm local.
## L'appelant garde le bail, vérifie is_held() puis libère dans tous les cas.

const ACQUIRE_TIMEOUT_MS: int = 10000
const MAX_ORIGINAL_BYTES: int = 16 * 1024 * 1024
const START: String = """
((id, path, b64, timeoutMs) => {
	const locks = globalThis.navigator?.locks;
	const idb = globalThis.indexedDB;
	if (!locks || typeof locks.request !== "function" || !idb) return false;
	const states = (globalThis.__rbG09Backups ??= new Map());
	if (states.has(id)) return false;
	const backup = path + ".avant-g09";
	const limit = performance.now() + timeoutMs;
	let tx = null, timer = null, unlock;
	const released = new Promise(resolve => { unlock = resolve; });
	const state = {status:"pending", cancel:() => stop("released")};
	const onHide = () => stop("failed");
	function stop(status) {
		if (state.status !== "pending" && state.status !== "held") return;
		state.status = status;
		clearTimeout(timer);
		globalThis.removeEventListener("pagehide", onHide);
		if (tx) {
			try { tx.abort(); } catch {}
		}
		unlock();
	}
	function pending() {
		if (state.status === "pending" && performance.now() >= limit) stop("failed");
		return state.status === "pending";
	}
	function same(contents, expected) {
		let view;
		if (ArrayBuffer.isView(contents))
			view = new Uint8Array(contents.buffer, contents.byteOffset, contents.byteLength);
		else if (contents instanceof ArrayBuffer) view = new Uint8Array(contents);
		return view?.length === expected.length && expected.every((byte, i) => byte === view[i]);
	}
	function open() {
		return new Promise((resolve, reject) => {
			const req = idb.open("/userfs");
			// Ne crée pas une base si la persistance IDBFS n'est pas initialisée.
			req.onupgradeneeded = () => req.transaction.abort();
			req.onerror = () => reject(req.error);
			req.onsuccess = () => resolve(req.result);
		});
	}
	function compareAndBackup(db, expected, write) {
		return new Promise((resolve, reject) => {
			if (!pending()) { resolve(false); return; }
			const current = write
				? db.transaction("FILE_DATA", "readwrite", {durability:"strict"})
				: db.transaction("FILE_DATA", "readonly");
			tx = current;
			let principalReady = false, backupReady = false, checked = false;
			const store = current.objectStore("FILE_DATA");
			const principal = store.get(path);
			const prior = store.get(backup);
			function check() {
				if (!principalReady || !backupReady || !pending()) return;
				if (!same(principal.result?.contents, expected)) return;
				if (prior.result !== undefined) {
					checked = same(prior.result?.contents, expected);
					return; // ne remplace jamais une entrée présente, même identique
				}
				if (!write) return;
				// add n'est pas put : même un autre processus ne peut faire écraser une entrée.
				const addition = store.add({timestamp: new Date(), mode: 0o100644, contents: expected}, backup);
				addition.onsuccess = () => { checked = true; };
			}
			principal.onsuccess = () => { principalReady = true; check(); };
			prior.onsuccess = () => { backupReady = true; check(); };
			current.oncomplete = () => {
				if (tx === current) tx = null;
				resolve(checked && pending());
			};
			current.onabort = () => {
				if (tx === current) tx = null;
				reject(current.error || Error("transaction annulée"));
			};
		});
	}
	states.set(id, state);
	globalThis.addEventListener("pagehide", onHide, {once:true});
	timer = setTimeout(() => stop("failed"), timeoutMs);
	try {
		locks.request("roguelite:p04-g09:" + path, {mode:"exclusive", ifAvailable:true}, async lock => {
			if (!lock || !pending()) { stop("failed"); return; }
			let db;
			try {
				const raw = atob(b64);
				const bytes = new Uint8Array(raw.length);
				for (let i = 0; i < raw.length; i++) bytes[i] = raw.charCodeAt(i);
				db = await open();
				if (!pending() || !db.objectStoreNames.contains("FILE_DATA")
					|| !await compareAndBackup(db, bytes, true)
					|| !await compareAndBackup(db, bytes, false) || !pending()) {
					stop("failed");
					return;
				}
				state.status = "held";
				clearTimeout(timer);
			} catch {
				stop("failed");
				return;
			} finally {
				db?.close();
			}
			await released;
		}).catch(() => stop("failed"));
	} catch {
		stop("failed");
	}
	return true;
})(%s, %s, %s, %d)
"""
const STATUS := "(globalThis.__rbG09Backups?.get(%s)?.status ?? 'absent')"
const RELEASE := """((id) => {
	const states = globalThis.__rbG09Backups;
	states?.get(id)?.cancel();
	states?.delete(id);
})(%s)"""

var _lease_id: String = ""


static func acquire_and_backup(tree: SceneTree, path: String, original: PackedByteArray) -> P04G09WebBackup:
	if not OS.has_feature("web") or tree == null or not path.begins_with("user://") \
			or path.ends_with(".avant-g09") or original.is_empty() or original.size() > MAX_ORIGINAL_BYTES:
		return null
	var global_path := ProjectSettings.globalize_path(path).simplify_path()
	if not global_path.begins_with("/userfs/") or global_path.ends_with("/"):
		return null
	var lease := P04G09WebBackup.new()
	lease._lease_id = Crypto.new().generate_random_bytes(16).hex_encode()
	var deadline := Time.get_ticks_msec() + ACQUIRE_TIMEOUT_MS
	if JavaScriptBridge.eval(START % [JSON.stringify(lease._lease_id), JSON.stringify(global_path),
			JSON.stringify(Marshalls.raw_to_base64(original)), ACQUIRE_TIMEOUT_MS], true) != true:
		lease.release()
		return null
	while Time.get_ticks_msec() < deadline:
		var state := lease._status()
		if state == "held":
			return lease
		if state != "pending":
			break
		await tree.process_frame
	lease.release()
	return null


func _status() -> String:
	if _lease_id.is_empty() or not OS.has_feature("web"):
		return "absent"
	var value: Variant = JavaScriptBridge.eval(STATUS % JSON.stringify(_lease_id), true)
	return value if value is String else "absent"


func is_held() -> bool:
	return _status() == "held"


func release() -> void:
	if _lease_id.is_empty():
		return
	if OS.has_feature("web"):
		JavaScriptBridge.eval(RELEASE % JSON.stringify(_lease_id), true)
	_lease_id = ""
