#!/usr/bin/env python3
"""Teste la vérification IndexedDB réelle, pas le transport coop ni un export du jeu."""
from argparse import ArgumentParser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
from pathlib import Path
import tempfile
from threading import Thread

from playwright.sync_api import sync_playwright


class Server(BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Type", "text/html")
        self.end_headers()
        self.wfile.write(b"<!doctype html><title>CB16</title>")

    def log_message(self, *_):
        pass


def run(chromium, profile):
    source = (Path(__file__).resolve().parents[1] / "scripts/core/save_store.gd").read_text()
    expr = source.split('const WEB_RECOVERY_CHECK: String = """', 1)[1].split('"""', 1)[0].strip()
    path = "/userfs/test/profil.sav"
    old = '{"xp":0,"notice":"ancienne"}'
    receipt = '{"xp":10,"coop_receipts":["legacy:cb16"],"notice":"reçu été"}'
    next_receipt = '{"xp":20,"coop_receipts":["legacy:cb16","legacy:cb16-b"]}'
    writer = """async ([path, value]) => {
        const db = await new Promise((ok, no) => {
            const req = indexedDB.open("/userfs");
            req.onupgradeneeded = () => req.result.createObjectStore("FILE_DATA");
            req.onsuccess = () => ok(req.result);
            req.onerror = () => no(req.error);
        });
        try {
            await new Promise((ok, no) => {
                const tx = db.transaction("FILE_DATA", "readwrite");
                const contents = new Int8Array(new TextEncoder().encode(value).buffer);
                tx.objectStore("FILE_DATA").put({contents}, path);
                tx.oncomplete = ok; tx.onabort = () => no(tx.error);
            });
        } finally { db.close(); }
    }"""
    server = ThreadingHTTPServer(("127.0.0.1", 0), Server)
    Thread(target=server.serve_forever, daemon=True).start()
    url = f"http://127.0.0.1:{server.server_port}/"
    try:
        with sync_playwright() as pw:
            def browser():
                return pw.chromium.launch_persistent_context(str(profile), executable_path=chromium)
            def load(context):
                page = context.pages[0]
                page.goto(url)
                return page
            def check(page, value):
                script = expr.replace("%s", json.dumps(path), 1).replace(
                    "%s", json.dumps({"expected": value, "profile_ack": True, "background": True}), 1)
                return page.evaluate(script + "; window.__rbFileSync.get(" + json.dumps(path) + ").status")
            context = browser()
            page = load(context)
            page.evaluate(writer, [path, old])
            assert check(page, receipt) == "pending", "pas d'ACK si vieux fichier durable"
            page.wait_for_timeout(250)
            assert check(page, receipt) == "pending", "un renvoi ne valide pas les octets anciens"
            page.evaluate(writer, [path, receipt])
            page.wait_for_function("path => window.__rbFileSync.get(path).status === 'confirmed'", arg=path)
            assert check(page, receipt) == "confirmed", "mêmes octets et caractères UTF-8 : reçu confirmé"
            assert check(page, next_receipt) == "pending", "un ancien accusé ne valide pas un nouveau profil"
            page.evaluate(writer, [path, next_receipt])
            page.wait_for_function("path => window.__rbFileSync.get(path).status === 'confirmed'", arg=path)
            context.close()
            context = browser()
            page = load(context)
            assert check(page, next_receipt) == "pending", "aucun état JS hérité après fermeture"
            page.wait_for_function("path => window.__rbFileSync.get(path).status === 'confirmed'", arg=path)
            context.close()
    finally:
        server.shutdown()
        server.server_close()
    print("CB16 IDB 5/5 : ancien, renvoi, octets exacts UTF-8, changement, redémarrage même origin")


if __name__ == "__main__":
    ap = ArgumentParser()
    ap.add_argument("--chromium")
    args = ap.parse_args()
    with tempfile.TemporaryDirectory(prefix="cb16-profile-") as directory:
        run(args.chromium, Path(directory))
