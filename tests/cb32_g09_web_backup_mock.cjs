/* Node test of the actual JavaScript used by the Godot bridge; files and locks are mocked. */
"use strict";
const vm = require("node:vm");
const fs = require("node:fs");
const path = require("node:path");
const assert = require("node:assert/strict");
const {setTimeout: delay} = require("node:timers/promises");
const gd = fs.readFileSync(path.join(__dirname, "../scripts/progression/p04_g09_web_backup.gd"), "utf8");
const start = gd.match(/const START: String = """\n([\s\S]*?)\n"""/)[1];
const release = gd.match(/const RELEASE := """([\s\S]*?)"""/)[1];

const principal = "/userfs/fixture/profil.sav";
const backup = principal + ".avant-g09";
const bytes = new Uint8Array([0x00, 0x7f, 0x80, 0xc3, 0xa9, 0xff]);
const b64 = Buffer.from(bytes).toString("base64");
const record = contents => ({mode:0o100644,timestamp:new Date(1000),contents});
const view = data => new Uint8Array(data.buffer, data.byteOffset, data.byteLength);

function mock({delayOpen = 0, delayOps = 0, failAdd = false, changeVerification = false,
               apiLocks = true, apiIdb = true, failOpen = false, abortCommit = false} = {}) {
	const files = new Map([[principal, record(new Int8Array(bytes.buffer))]]);
	const writes = [];
	const lockNames = new Set();
	const listeners = new Set();
	const transactions = [];
	let adds = 0;
	let closed = 0;
	const idb = {
		open(name) {
			assert.equal(name, "/userfs");
			const req = {};
			setTimeout(() => {
				if (failOpen) {
					req.error = Error("IDB refusé");
					req.onerror();
					return;
				}
				req.result = db;
				req.onsuccess();
			}, delayOpen);
			return req;
		}
	};
	const db = {
		objectStoreNames: {contains: name => name === "FILE_DATA"},
		close() { closed++; },
		transaction(name, mode, opts) {
			assert.equal(name, "FILE_DATA");
			if (mode === "readwrite") assert.equal(opts.durability, "strict");
			transactions.push(mode);
			let aborted = false, complete = false, count = 0;
			const staged = new Map();
			const tx = {
				abort() {
					if (complete || aborted) throw Error("not active");
					aborted = true;
					setTimeout(() => this.onabort(), 0);
				},
				objectStore() {
					function schedule(fn) {
						const req = {};
						count++;
						setTimeout(() => {
							if (aborted) return;
							try {
								req.result = fn();
								req.onsuccess?.();
							} catch (error) {
								tx.error = error;
								tx.abort();
							} finally {
								count--;
							}
							if (count === 0 && !aborted) setTimeout(() => {
								if (aborted) return;
								if (abortCommit && mode === "readwrite") {
									tx.abort();
									return;
								}
								complete = true;
								for (const [k, val] of staged) {
									files.set(k, val);
									writes.push(k);
								}
								tx.oncomplete?.();
							}, 0);
						}, delayOps);
						return req;
					}
					return {
						get(key) {
							return schedule(() => {
								if (changeVerification && mode === "readonly" && key === backup) {
									return record(Uint8Array.of(42));
								}
								return files.get(key);
							});
						},
						add(value, key) {
							assert.equal(mode, "readwrite");
							assert.equal(key, backup);
							adds++;
							return schedule(() => {
								if (failAdd || files.has(key)) throw Error("IDB add refused");
								staged.set(key, value);
								return key;
							});
						}
					};
				}
			};
			return tx;
		}
	};
	const context = vm.createContext({
		ArrayBuffer, Uint8Array, atob, setTimeout, clearTimeout, performance,
		indexedDB: apiIdb ? idb : undefined,
		navigator: apiLocks ? {locks: {
			async request(name, opts, cb) {
				assert.equal(opts.mode, "exclusive");
				assert.equal(opts.ifAvailable, true);
				if (lockNames.has(name)) return cb(null);
				lockNames.add(name);
				try { await cb({name}); }
				finally { lockNames.delete(name); }
			}
		}} : {},
		addEventListener(type, cb) {
			assert.equal(type, "pagehide");
			listeners.add(cb);
		},
		removeEventListener(type, cb) {
			assert.equal(type, "pagehide");
			listeners.delete(cb);
		}
	});
	return {
		files, writes, transactions,
		get adds() { return adds; },
		get closed() { return closed; },
		get leases() { return lockNames.size; },
		start(id, ms = 1000) {
			const args = [id, principal, b64, ms].map(JSON.stringify);
			return vm.runInContext(start.replace(/%[sd]/g, () => args.shift()), context);
		},
		release(id) { vm.runInContext(release.replace("%s", JSON.stringify(id)), context); },
		status(id) { return context.__rbG09Backups?.get(id)?.status ?? "absent"; },
		hide() { for (const listener of [...listeners]) listener(); }
	};
}
async function status(m, id, expected) {
	for (let i = 0; i < 100 && m.status(id) === "pending"; i++) await delay(3);
	assert.equal(m.status(id), expected);
}
async function main() {
	let m = mock();
	const orig = m.files.get(principal);
	assert.equal(m.start("a"), true);
	await status(m, "a", "held");
	assert.deepEqual(m.writes, [backup]);
	assert.deepEqual(view(m.files.get(backup).contents), bytes);
	assert.equal(m.files.get(principal), orig);
	assert.deepEqual(m.transactions, ["readwrite", "readonly"]);
	assert.equal(m.leases, 1);
	m.start("b");
	await status(m, "b", "failed");
	assert.equal(m.leases, 1);
	m.release("a");
	await delay(0);
	assert.equal(m.leases, 0);
	m.start("c");
	await status(m, "c", "held");
	assert.equal(m.adds, 1);
	assert.deepEqual(m.writes, [backup]);
	m.hide();
	await delay(0);
	await status(m, "c", "failed");
	assert.equal(m.leases, 0);
	console.log("OK octets signés/UTF-8, commit + relecture distincts, verrou conservé, concurrent refusé, répétition sans réécriture, pagehide libère");

	m = mock();
	const wrong = record(Uint8Array.of(21));
	m.files.set(backup, wrong);
	m.start("different");
	await status(m, "different", "failed");
	assert.equal(m.files.get(backup), wrong);
	assert.equal(m.adds, 0);
	m = mock();
	m.files.set(principal, wrong);
	m.start("principal-divergent");
	await status(m, "principal-divergent", "failed");
	assert.equal(m.adds, 0);
	assert.equal(m.files.get(principal), wrong);
	assert.equal(m.files.has(backup), false);
	m = mock();
	m.files.delete(principal);
	m.start("principal-absent");
	await status(m, "principal-absent", "failed");
	assert.equal(m.adds, 0);
	console.log("OK principal divergent/absent et secours divergent refusés sans écriture");

	for (const config of [{failAdd:true}, {abortCommit:true}, {failOpen:true}]) {
		m = mock(config);
		m.start("refused");
		await status(m, "refused", "failed");
		assert.equal(m.files.has(backup), false);
		assert.deepEqual(m.writes, []);
	}
	m = mock({changeVerification:true});
	m.start("verification");
	await status(m, "verification", "failed");
	assert.deepEqual(m.writes, [backup]);
	assert.equal(m.leases, 0);
	console.log("OK refus d'ouverture/écriture/commit et relecture différente empêchent l'autorisation");

	for (const config of [{delayOpen:35}, {delayOps:35}]) {
		m = mock(config);
		m.start("late", 12);
		await status(m, "late", "failed");
		await delay(60);
		assert.equal(m.files.has(backup), false);
		assert.equal(m.adds, 0);
		assert.equal(m.closed, 1);
		assert.equal(m.leases, 0);
	}
	m = mock({delayOps:35});
	m.start("hidden");
	await delay(5);
	m.hide();
	await status(m, "hidden", "failed");
	await delay(65);
	assert.deepEqual(m.writes, []);
	assert.equal(m.leases, 0);
	assert.equal(mock({apiLocks:false}).start("missing"), false);
	assert.equal(mock({apiIdb:false}).start("missing"), false);
	console.log("OK timeout / ouverture tardive / transaction retardée / fermeture : aucun clobber ; APIs absentes refusées");
}
main().catch(error => { console.error(error); process.exitCode = 1; });
