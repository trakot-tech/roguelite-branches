#!/usr/bin/env python3
"""Recette Chromium du pont de défaite. Usage : python3 tools/recette_defaite_web.py --serve 8759

Ouvrir /preparer. Quand le statut « confirmation en attente » apparaît,
fermer l'onglet sans attendre puis ouvrir /relire sur la même origine.
La recette exécute les expressions exactes de SaveStore. Ce n'est pas un
export du jeu ; le chemin d'arène est validé par les recettes moteur.
"""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import argparse
import hashlib
import json
import re


SOURCE = (Path(__file__).resolve().parents[1] / "scripts/core/save_store.gd").read_text()
PATH = "/userfs/test/reprise.sav"
OLD = "principal IDB sain de la visite précédente"
MARKER = "enveloppe Godot de défaite pour le monde 1234, expédition 7"
UPDATED = "nouveau principal non confirmé"
HASH = hashlib.sha256(b"user://test/reprise.sav").hexdigest()
KEY = f"rb:defaite:{HASH}:1234:7"


def bridge(name, *arguments):
    pattern = rf'const {name}: String = """(.*?)"""'
    code = re.search(pattern, SOURCE, re.S).group(1)
    return code % tuple(json.dumps(value) for value in arguments)


COMMON = """
function openDb() {
    return new Promise((ok, fail) => {
        const r = indexedDB.open("/userfs");
        r.onupgradeneeded = () => r.result.createObjectStore("FILE_DATA");
        r.onsuccess = () => ok(r.result);
        r.onerror = () => fail(r.error);
    });
}
function must(value, message) {
    if (!value) throw Error(message);
}
function report(text) {
    document.getElementById("resultat").textContent = text;
    document.title = text;
}
"""
PREPARE = f"""
const db = await openDb();
await new Promise((ok, fail) => {{
    const tx = db.transaction("FILE_DATA", "readwrite");
    tx.objectStore("FILE_DATA").put({{contents: new TextEncoder().encode({json.dumps(OLD)})}}, {json.dumps(PATH)});
    tx.oncomplete = ok; tx.onabort = () => fail(tx.error);
}});
db.close();
must(({bridge("WEB_DEFEAT_WRITE", KEY, MARKER)}), "écriture du reçu refusée");
{bridge("WEB_RECOVERY_CHECK", PATH, UPDATED)};
must(window.__rbRecoverySync.status === "pending", "confirmation non en attente");
report("Confirmation en attente : fermer cet onglet");
"""
READ = f"""
const db = await openDb();
const item = await new Promise((ok, fail) => {{
    const tx = db.transaction("FILE_DATA");
    const r = tx.objectStore("FILE_DATA").get({json.dumps(PATH)});
    tx.oncomplete = () => ok(r.result);
    tx.onabort = () => fail(tx.error);
}});
db.close();
must(new TextDecoder().decode(item?.contents) === {json.dumps(OLD)}, "principal IndexedDB inattendu");
must(({bridge("WEB_DEFEAT_READ", KEY)}) === {json.dumps(MARKER)}, "reçu perdu");
must(({bridge("WEB_DEFEAT_READ", KEY[:-1] + "8")}) === "", "autre expédition touchée");
must(({bridge("WEB_DEFEAT_READ", KEY.replace(":1234:", ":1235:"))}) === "", "autre monde touché");
must(({bridge("WEB_DEFEAT_READ", KEY.replace(HASH, "autre-dossier"))}) === "", "autre dossier touché");
Storage.prototype.setItem = Storage.prototype.getItem = () => {{ throw Error("Stockage indisponible"); }};
must(({bridge("WEB_DEFEAT_WRITE", KEY, MARKER)}) === false, "refus d'écriture masqué");
must(({bridge("WEB_DEFEAT_READ", KEY)}) === "", "refus de lecture non traité");
report("PASS : ancien principal, reçu retrouvé et identités isolées");
"""


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        phase = {"/preparer": PREPARE, "/relire": READ}.get(self.path.split("?")[0])
        if phase is None:
            self.send_error(404)
            return
        body = ("<!doctype html><meta charset=utf-8><title>Recette locale de défaite</title>"
                "<h1>Recette locale de défaite</h1><p id=resultat>En cours</p>"
                f"<script>{COMMON}\n(async () => {{ {phase} }})().catch(e => report('ECHEC : ' + e.message));</script>")
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.end_headers()
        self.wfile.write(body.encode())


def run_headless(executable):
    from threading import Thread
    from playwright.sync_api import sync_playwright

    with ThreadingHTTPServer(("127.0.0.1", 0), Handler) as server:
        Thread(target=server.serve_forever, daemon=True).start()
        base = f"http://127.0.0.1:{server.server_port}"
        try:
            with sync_playwright() as pw:
                browser = pw.chromium.launch(executable_path=executable)
                ctx = browser.new_context()
                first = ctx.new_page()
                first.goto(base + "/preparer")
                first.get_by_text("Confirmation en attente : fermer cet onglet").wait_for(timeout=5000)
                first.close(run_before_unload=False)
                again = ctx.new_page()
                again.goto(base + "/relire")
                verdict = again.get_by_text("PASS : ancien principal, reçu retrouvé et identités isolées")
                verdict.wait_for(timeout=5000)
                print(verdict.inner_text())
                browser.close()
        finally:
            server.shutdown()


def run_export(executable, directory):
    """L'export de test démarre sur res://tests/recette_defaite_web.tscn.

    Préparer une COPIE du projet : changer run/main_scene dans project.godot,
    retirer tests/* de exclude_filter du preset Web ; exporter cette copie
    avec Godot dans un dossier temporaire, jamais dans la version publiée.
    """
    from functools import partial
    from http.server import SimpleHTTPRequestHandler
    from threading import Thread
    from playwright.sync_api import sync_playwright

    with ThreadingHTTPServer(("127.0.0.1", 0), partial(SimpleHTTPRequestHandler, directory=directory)) as server:
        Thread(target=server.serve_forever, daemon=True).start()
        base = f"http://127.0.0.1:{server.server_port}/index.html"
        try:
            with sync_playwright() as pw:
                browser = pw.chromium.launch(executable_path=executable)
                for fallback in (False, True):
                    ctx = browser.new_context()
                    if fallback:
                        # Simuler un stockage refusé seulement pour les reçus de défaite ;
                        # la boîte de préférences du véritable jeu conserve son fonctionnement.
                        ctx.add_init_script("""(() => {
                            for (const method of ["setItem", "getItem", "removeItem"]) {
                                const original = Storage.prototype[method];
                                Storage.prototype[method] = function(key, ...values) {
                                    if (String(key).startsWith("rb:defaite:"))
                                        throw new DOMException("Stockage refusé (recette)", "SecurityError");
                                    return original.call(this, key, ...values);
                                };
                            }
                        })()""")
                    first = ctx.new_page()
                    first.on("pageerror", lambda error: print(f"Erreur page : {error}"))
                    first.on("console", lambda message: print(message.text, flush=True) if message.type == "error" else None)
                    first.goto(base + ("?phase=prepare_fallback" if fallback else "?phase=prepare"))
                    try:
                        first.wait_for_function(
                            "window.__recetteDefaite?.step === 'ready' && window.__rbRecoverySync?.status === 'confirmed'",
                            timeout=45000)
                    except Exception:
                        print(first.evaluate("({recette: window.__recetteDefaite, sync: window.__rbRecoverySync?.status})"))
                        raise
                    path = first.evaluate("window.__recetteDefaite.db_path")
                    # L'ancien seuil est déjà durable. Retenir la transaction jusqu'à
                    # la fermeture (reçu synchrone) ou jusqu'à l'observation du gel (repli IDB).
                    first.evaluate("""async () => {
                        const path = window.__recetteDefaite.db_path;
                        const db = await new Promise((ok, fail) => {
                            const r = indexedDB.open("/userfs");
                            r.onsuccess = () => ok(r.result); r.onerror = () => fail(r.error);
                        });
                        window.__recetteDb = db;
                        const tx = db.transaction("FILE_DATA", "readwrite");
                        tx.oncomplete = () => window.__recetteUnlocked = true;
                        tx.onabort = () => window.__recetteUnlocked = false;
                        const store = tx.objectStore("FILE_DATA");
                        await new Promise((ok, fail) => {
                            function next() {
                                if (window.__recetteUnlock) return;
                                const r = store.get(path);
                                r.onsuccess = () => { ok(); next(); };
                                r.onerror = () => fail(r.error);
                            }
                            next();
                        });
                        window.__recetteDefaiteNow();
                    }""")
                    try:
                        first.wait_for_function("window.__recetteDefaite?.step === 'fallen'", timeout=10000)
                    except Exception:
                        print(first.evaluate("({recette: window.__recetteDefaite, go: window.__recetteDefaiteNow, sync: window.__rbRecoverySync?.status})"))
                        raise
                    cut = first.evaluate("window.__recetteDefaite")
                    assert cut["before_refuge"], cut
                    if fallback:
                        assert (not cut["failed_in_memory"] and cut["receipt_status"] == "pending"
                                and cut["waiting"] and cut["waiting_hint"] and cut["local_receipts"] == 0), cut
                        first.wait_for_function("window.__recetteDefaite?.held_in_room === true", timeout=2500)
                        assert first.evaluate("!dispatchEvent(new Event('beforeunload', {cancelable: true}))")
                        first.evaluate("window.__recetteUnlock = true")
                        first.wait_for_function("window.__recetteUnlocked === true", timeout=2500)
                        first.wait_for_function("window.__recetteDefaite?.step === 'receipt_settled'", timeout=25000)
                        settled = first.evaluate("window.__recetteDefaite")
                        if settled["value"] != "confirmed":
                            print(first.evaluate("({unlock: window.__recetteUnlocked, sync: [...window.__rbFileSync]})"))
                        assert (settled["value"] == "confirmed" and settled["still_in_room"] and settled["may_close"]
                                and settled["main_healthy"]), settled
                    else:
                        assert (cut["failed_in_memory"] and cut["idb_status"] == "pending"
                                and cut["local_receipts"] == 1 and not cut["waiting"]), cut
                    first.close(run_before_unload=False)

                    again = ctx.new_page()
                    again.on("pageerror", lambda error: print(f"Erreur page : {error}"))
                    again.goto(base + "?phase=reopen")
                    again.wait_for_function("window.__recetteDefaite?.step === 'reopened'", timeout=45000)
                    result = again.evaluate("window.__recetteDefaite")
                    assert all(result[field] for field in ("old_primary_healthy", "at_refuge",
                                                           "one_defeat", "checkpoint_closed")), result
                    # La purge ne doit arriver qu'après la clôture réellement lisible
                    # et la disparition des deux points de reprise en IndexedDB.
                    again.wait_for_function(r"""async path => {
                        const fs = window.__rbFileSync;
                        if (fs?.get(path.replace(/reprise\.sav$/, "monde.sav"))?.status !== "confirmed" ||
                            Object.keys(localStorage).some(k => k.startsWith("rb:defaite:"))) return false;
                        const db = await new Promise((ok, fail) => {
                            const req = indexedDB.open("/userfs");
                            req.onsuccess = () => ok(req.result); req.onerror = () => fail(req.error);
                        });
                        try {
                            return await new Promise((ok, fail) => {
                                const tx = db.transaction("FILE_DATA");
                                const store = tx.objectStore("FILE_DATA");
                                const reads = [path, path + ".bak", path + ".defaite"].map(p => store.get(p));
                                tx.oncomplete = () => ok(reads.every(r => r.result === undefined));
                                tx.onabort = () => fail(tx.error);
                            });
                        } finally { db.close(); }
                    }""", arg=path, timeout=15000)
                    tag = "repli confirmé sans localStorage" if fallback else "reçu synchrone et fermeture immédiate"
                    print(f"PASS export Godot ({tag}) : arrêt {cut}, reprise {result}")
                    ctx.close()
                browser.close()
        finally:
            server.shutdown()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--serve", type=int, default=8759)
    parser.add_argument("--chromium", help="chemin de Chromium pour la fermeture et la relance automatiques")
    parser.add_argument("--jeu-export", type=Path, help="dossier de l'export de recette (index.html)")
    args = parser.parse_args()
    if args.chromium and args.jeu_export:
        run_export(args.chromium, args.jeu_export)
    elif args.chromium:
        run_headless(args.chromium)
    else:
        ThreadingHTTPServer(("127.0.0.1", args.serve), Handler).serve_forever()
