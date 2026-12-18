#!/usr/bin/env node
// Test of the exact production JS with fake browser storage, NOT a browser/IDBFS qualification.
import assert from "node:assert/strict";
import { createHash, webcrypto } from "node:crypto";
import { readFileSync } from "node:fs";
import { runInNewContext } from "node:vm";

const source = readFileSync(new URL("../scripts/core/save_store.gd", import.meta.url), "utf8");
const check = source.match(/const WEB_ORGANICA_ARCHIVE_CHECK: String = """\n([\s\S]*?)\n"""/)?.[1];
assert.ok(check);
const key = "/userfs/organica_web/reprise.sav.fixture.illisible";
const backup = "/userfs/organica_web/reprise.sav.bak.fixture.illisible";
const bytes = [Buffer.from("Reprise interrompue – été"), Buffer.from("Secours : cœur et gelée")];
const hashes = Object.fromEntries([key, backup].map((path, i) => [path, createHash("sha256").update(bytes[i]).digest("hex")]));
const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const timeout = async (predicate) => {
	for (let i = 0; i < 80; i++) {
		if (predicate()) return;
		await sleep(10);
	}
	throw new Error("attente du témoin dépassée");
};
function fixture({unavailable = false} = {}) {
	const rows = new Map(), events = new Map(), txReads = [];
	const window = {
		addEventListener: (type, cb) => events.set(type, cb),
		removeEventListener: (type, cb) => assert.ok(events.get(type) === cb && events.delete(type)),
	};
	const fakeDb = {
		transaction(storeName, mode) {
			assert.equal(storeName, "FILE_DATA");
			assert.equal(mode, "readonly");
			const requests = new Map();
			const tx = { objectStore() { return {get(path) {
				const request = {};
				requests.set(path, request);
				return request;
			}}; } };
			queueMicrotask(() => {
				txReads.push([...requests.keys()]);
				for (const [path, request] of requests)
					request.result = rows.has(path) ? {contents: rows.get(path)} : undefined;
				tx.oncomplete();
			});
			return tx;
		},
		close() {},
	};
	const indexedDB = { open(name) {
		assert.equal(name, "/userfs");
		const request = {};
		queueMicrotask(() => {
			request.result = fakeDb;
			request.error = new Error("stockage local indisponible (témoin)");
			unavailable ? request.onerror() : request.onsuccess();
		});
		return request;
	}};
	runInNewContext(check.replace("})(%s, %s)", () => `})(${JSON.stringify(key)}, ${JSON.stringify(hashes)})`),
		{window, indexedDB, crypto: webcrypto, setTimeout, clearTimeout});
	return { rows, events, txReads, state: window.__rbFileSync.get(key) };
}

const f = fixture();
f.rows.set(key, Int8Array.from(bytes[0]));
await timeout(() => f.txReads.length >= 1);
assert.deepEqual(f.txReads[0], [key, backup]);
assert.equal(f.state.status, "pending");
assert.equal(f.events.size, 1);
f.rows.set(backup, Int8Array.from(Buffer.from("Secours ordinaire différent")));
await timeout(() => f.txReads.length >= 2);
assert.equal(f.state.status, "pending");
f.rows.set(backup, Int8Array.from(bytes[1]));
await timeout(() => f.state.status === "confirmed");
assert.equal(f.events.size, 0);
console.log("ok — deux empreintes brutes, dans la même transaction, nécessaires et suffisantes");

const blocked = fixture({unavailable: true});
await timeout(() => blocked.state.status === "failed");
assert.equal(blocked.events.size, 0);
assert.deepEqual(blocked.txReads, []);
console.log("ok — stockage indisponible : aucune confirmation");

const left = fixture();
assert.equal(left.state.status, "pending");
left.state.cancel();
await sleep(20);
assert.equal(left.state.status, "superseded");
assert.equal(left.events.size, 0);
console.log("ok — annulation avant confirmation : aucun succès annoncé");
