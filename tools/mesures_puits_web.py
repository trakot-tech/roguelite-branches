#!/usr/bin/env python3
"""Vérifie la reprise des salles après un rechargement réel de Chromium en CI."""

import argparse
import json
from pathlib import Path
from time import perf_counter

from playwright.sync_api import sync_playwright


def checkpoint(page, timeout):
    return page.wait_for_function(
        "() => window.__mesures_puits", timeout=timeout
    ).json_value()


def measure(url, output):
    console = []
    errors = []
    details = {}
    report = ["# Reprise Web des Puits", ""]
    try:
        with sync_playwright() as playwright:
            browser = playwright.chromium.launch(args=[
                "--use-gl=swiftshader", "--enable-unsafe-swiftshader",
                "--disable-dev-shm-usage", "--no-sandbox",
            ])
            page = browser.new_page()
            page.on("console", lambda message: console.append(message.text))
            page.on("pageerror", lambda error: errors.append(str(error)))
            page.goto(url)
            before = checkpoint(page, 600_000)
            details["avant"] = before
            saved = before.get("checkpoint", {})
            if (
                before["issue"] != "terminé"
                or saved.get("room") != "puits_cachot"
                or saved.get("entry") != "from_reserve"
                or saved.get("hero") != "sabreur"
                or saved.get("seed") != 1
                or not saved.get("chest_taken")
                or saved.get("gold", 0) <= 0
                or not saved.get("terrain")
                or len(saved.get("position", [])) != 2
            ):
                raise ValueError(f"Point de reprise attendu au retour de la Réserve. Issue = {before['issue']}.")
            # Le stockage Web Godot est synchronisé vers IndexedDB de manière différée.
            page.wait_for_timeout(3000)
            page.evaluate("history.replaceState(null, '', '?reprise=1')")
            start = perf_counter()
            page.reload()
            after = checkpoint(page, 120_000)
            reload_seconds = perf_counter() - start
            details["apres"] = after
            if not after.get("restored") or after.get("checkpoint") != saved:
                raise ValueError("La page rechargée ne restitue pas le dernier seuil validé.")
            if errors or any("SCRIPT ERROR" in line for line in console):
                raise ValueError("Erreur JavaScript ou GDScript dans la console Chromium.")
            report.extend([
                f"Reprise confirmée au Cachot après la Réserve, graine {saved['seed']}, Sabreur.",
                f"PV restaurés = {saved['hp']}. Or restauré = {saved['gold']}. Coffre déjà pris.",
                f"Rechargement complet = {reload_seconds:.2f} s. Restauration de l’arène = {after['ms']:.1f} ms.",
            ])
            return 0
    except Exception as error:
        report.append(f"Échec de la vérification Web. {error}")
        return 1
    finally:
        (output / "reprise-web.md").write_text("\n".join(report) + "\n", encoding="utf-8")
        (output / "reprise-web.json").write_text(json.dumps(details, indent=2), encoding="utf-8")
        (output / "chromium.log").write_text("\n".join(console + errors) + "\n", encoding="utf-8")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("url")
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    raise SystemExit(measure(args.url, args.output))
