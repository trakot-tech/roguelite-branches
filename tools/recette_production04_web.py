#!/usr/bin/env python3
"""Vérifie Refuge → Geôlier → Refuge sur un export Web local du profil Production 04.

python tools/recette_production04_web.py /chemin/export /chemin/preuves [--chromium /chemin/binaire]

Playwright Chromium doit être installé. La fumée utilise les commandes moteur du
HeroBot après le lancement automatique du solo par MainMenu, pas un joueur humain.
Le contrôle OFF (ainsi que l'isolation PC/coop/Organica) reste dans la suite native.
"""
import argparse
import functools
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
import json
from pathlib import Path
import tempfile
import threading
import time
from urllib.parse import urlencode

QUERY = {
    "production04": 1,
    "fumee_puits": 1,
    "graine": 51803,
    "heros": "sabreur",
    "detour": 0,
    "biome": "puits",
}
ROUTE = (
    "refuge", "puits_entree", "puits_cachot",
    "puits_descente", "puits_antre", "puits_sortie", "refuge",
)
FLAGS = frozenset({
    "sabreur_p04", "sabreur_b04", "sabreur_m02", "sabreur_m03",
    "mage_p04", "mage_b04", "faucheuse_p04", "faucheuse_b04",
    "faucheuse_m05", "pression", "hud_g10",
})


def problems(result, *, profile=True):
    """Le succès requiert toutes les observations du moteur, pas le seul 'ok'."""
    if not isinstance(result, dict):
        return ["aucune preuve structurée du moteur"]
    errors = []
    expected_fields = {
        "ok": True, "seed": 51803, "hero": "sabreur",
        "biome": "puits", "detour": False, "secret": False,
    }
    if profile:
        expected_fields.update(profile_active=True, boss_id="boss_geolier", outcome="fin_contenu")
    else:
        for key in ("profile_active", "profile_flags"):
            if key in result:
                errors.append(f"preuve candidate inattendue dans la fumée OFF : {key}")
    for key, expected in expected_fields.items():
        actual = result.get(key)
        if type(actual) is not type(expected) or actual != expected:
            errors.append(f"{key}: attendu {expected!r}, observé {actual!r}")
    if profile:
        flags = result.get("profile_flags")
        if not isinstance(flags, dict) or set(flags) != FLAGS:
            errors.append(f"clés du profil incorrectes : {flags!r}")
        elif off := sorted(key for key in FLAGS if flags[key] is not True):
            errors.append(f"interrupteurs P04 non observés ON : {off}")
    visits = result.get("visits")
    if isinstance(visits, list) and all(isinstance(visit, dict) for visit in visits):
        traversals = [(visit.get("room"), visit.get("destination")) for visit in visits]
        if traversals != list(zip(ROUTE, ROUTE[1:])):
            errors.append(f"trajet non conforme : {traversals!r}")
        if any(not isinstance(visit.get("entry"), str) or not visit["entry"] for visit in visits):
            errors.append("seuil d'arrivée absent du journal des traversées")
    else:
        errors.append("journal des traversées absent ou mal formé")
    if profile:
        actions = result.get("bot_actions")
        if not isinstance(actions, dict) or not any(
            type(actions.get(key)) is int and actions[key] > 0
            for key in ("combo", "attaque", "lourde", "technique")
        ):
            errors.append(f"aucune action offensive du Sabreur : {actions!r}")
    if result.get("issue"):
        errors.append(f"jeu : {result['issue']}")
    return errors


class QuietHandler(SimpleHTTPRequestHandler):
    def log_message(self, *_):
        pass


def run(export, output, chromium, timeout, *, profile=True, live=False):
    from playwright.sync_api import sync_playwright

    output.mkdir(parents=True, exist_ok=True)
    evidence_path = output / "production04-web.json"
    screenshot = output / "production04-web.png"
    log = []
    runtime_errors = []
    evidence = {"ok": False, "profile_requested": profile, "route": list(ROUTE), "proof": None}
    live_path = output / "production04-web.live.log"

    def note(message):
        log.append(message)
        if live:
            with live_path.open("a", encoding="utf-8") as stream:
                stream.write(message + "\n")
            if message.startswith("runner:") or "FUMEE PUITS : secteur=" in message or "SCRIPT ERROR" in message:
                print(message, flush=True)
    start = time.monotonic()
    try:
        handler = functools.partial(QuietHandler, directory=export)
        with ThreadingHTTPServer(("127.0.0.1", 0), handler) as server:
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            try:
                params = QUERY if profile else {key: value for key, value in QUERY.items() if key != "production04"}
                url = f"http://127.0.0.1:{server.server_port}/index.html?{urlencode(params)}"
                with sync_playwright() as pw:
                    browser = pw.chromium.launch(
                        executable_path=chromium,
                        args=["--use-angle=swiftshader", "--enable-unsafe-swiftshader",
                              "--disable-dev-shm-usage", "--no-sandbox"],
                    )
                    try:
                        context = browser.new_context(viewport={"width": 960, "height": 540})
                        page = context.new_page()
                        page.on("console", lambda msg: note(f"{msg.type}: {msg.text}"))
                        def page_error(err):
                            runtime_errors.append(str(err))
                            note(f"pageerror: {err}")
                        page.on("pageerror", page_error)
                        try:
                            note("runner: ouverture Chromium sur l’export local")
                            page.goto(url, wait_until="load", timeout=60_000)
                            note("runner: état DOM load ; attente du moteur et de son verdict")
                            page.wait_for_function(
                                "() => window.__fumee_puits != null", timeout=timeout * 1000
                            )
                            evidence["proof"] = page.evaluate("window.__fumee_puits")
                        finally:
                            try:
                                page.screenshot(path=screenshot, timeout=15_000)
                            except Exception as exc:
                                evidence["screenshot_error"] = str(exc)
                    finally:
                        browser.close()
            finally:
                server.shutdown()
                thread.join()
    except Exception as exc:
        runtime_errors.append(str(exc))
    errors = problems(evidence["proof"], profile=profile) + runtime_errors
    if any("SCRIPT ERROR" in line for line in log):
        errors.append("erreur GDScript ; voir production04-web.log")
    evidence.update(ok=not errors, errors=errors, wall_seconds=round(time.monotonic() - start, 2))
    (output / "production04-web.log").write_text("\n".join(log + runtime_errors) + "\n", encoding="utf-8")
    # Remplacement atomique : une heure de rendu interrompue ne crée pas un faux JSON de succès.
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=output, delete=False) as report:
        json.dump(evidence, report, ensure_ascii=False, indent=2)
        report.write("\n")
    Path(report.name).replace(evidence_path)
    for error in errors:
        print(f"ÉCHEC : {error}")
    if evidence["ok"]:
        status = "Production 04 active" if profile else "fumée sans le profil candidat"
        print(f"OK : {status}, Geôlier vaincu, retour au Refuge (fin de contenu).")
    return 0 if evidence["ok"] else 1


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("export", type=Path, help="dossier local de l'export Godot Web")
    parser.add_argument("output", type=Path, help="dossier pour preuves JSON, journal et capture")
    parser.add_argument("--chromium", type=Path, help="exécutable Chromium ; défaut Playwright")
    parser.add_argument("--timeout", type=int, default=1000, help="attente du verdict moteur en secondes")
    parser.add_argument("--live", action="store_true", help="journaliser en continu la console Godot/Chromium")
    parser.add_argument("--off-baseline", action="store_true",
                        help="même trajet local sans la clé Production 04 ; ne remplace pas le test moteur OFF")
    args = parser.parse_args()
    export = args.export.resolve()
    for name in ("index.html", "index.pck", "index.wasm"):
        if not (export / name).is_file():
            parser.error(f"export incomplet : {export / name}")
    output = args.output.resolve()
    if output == export or export in output.parents:
        parser.error("garder les preuves en dehors de l'export servi")
    if args.timeout <= 0:
        parser.error("--timeout doit être positif")
    if any((output / name).exists() for name in ("production04-web.json", "production04-web.log", "production04-web.png",
                                                "production04-web.live.log")):
        parser.error("un rapport existe déjà : choisir un autre dossier pour cette exécution")
    return run(export, output, args.chromium.resolve() if args.chromium else None, args.timeout,
               profile=not args.off_baseline, live=args.live)


if __name__ == "__main__":
    raise SystemExit(main())
