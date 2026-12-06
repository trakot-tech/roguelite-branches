#!/usr/bin/env python3
"""Joue le solo public depuis les exports Linux et Web, puis produit le résumé CI."""

import argparse
import json
import subprocess
from pathlib import Path
from time import monotonic
from urllib.parse import urlencode

SEEDS = (51803, 2)
HEROES = ("sabreur", "mage")
PREFIX = "FUMEE PUITS JSON "
TIMEOUT = 1000
FINAL_TIMEOUT = 3800


def linux_case(binary, output, stem, seed, hero, detour, *, biome="puits"):
    rss = output / f"{stem}.rss"
    cmd = [
        "/usr/bin/time", "-f", "%M", "-o", str(rss), "timeout", str(FINAL_TIMEOUT if biome == "final" else TIMEOUT),
        binary, "--headless", "--fixed-fps", "60", "--", "--fumee-puits",
        f"--fumee-graine={seed}", f"--hero={hero}",
    ]
    if biome in {"cretes", "foret", "final"}:
        cmd.append(f"--fumee-{biome}")
    if detour:
        cmd.append("--fumee-detour")
    run = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    (output / f"{stem}.log").write_text(run.stdout, encoding="utf-8")
    result = next(
        (json.loads(line[len(PREFIX):]) for line in run.stdout.splitlines() if line.startswith(PREFIX)),
        {"ok": False, "issue": f"aucun résultat Godot (code {run.returncode})"},
    )
    if run.returncode and result.get("ok"):
        result.update(ok=False, issue=f"sortie Linux {run.returncode}")
    if "SCRIPT ERROR" in run.stdout:
        result.update(ok=False, issue=f"{result.get('issue') or 'parcours terminé'} · erreur GDScript (journal)")
    if rss.exists():
        values = rss.read_text().splitlines()
        if values and values[-1].isdigit():
            result["rss_peak_kib"] = int(values[-1])
    return result


def chromium_rss(session):
    # Somme des RSS des processus Chromium, incluant la mémoire native/Wasm.
    total = 0
    for process in session.send("SystemInfo.getProcessInfo")["processInfo"]:
        try:
            status = Path(f"/proc/{process['id']}/status").read_text()
        except FileNotFoundError:
            continue
        for line in status.splitlines():
            if line.startswith("VmRSS:"):
                total += int(line.split()[1])
                break
    return total


def web_wait(page, session, timeout):
    deadline = monotonic() + timeout
    peak = 0
    while monotonic() < deadline:
        peak = max(peak, chromium_rss(session))
        result = page.evaluate("window.__fumee_puits || null")
        if result is not None:
            result["rss_peak_kib"] = peak
            return result
        page.wait_for_timeout(1000)
    return {"ok": False, "issue": "délai Chromium sans résultat Godot", "rss_peak_kib": peak}


def wait_for_persistent_checkpoint(page, storage):
    # evaluate attend la valeur résolue. wait_for_function testerait la promesse elle-même.
    deadline = monotonic() + 12
    observation = {}
    while monotonic() < deadline:
        observation = page.evaluate(
            """async ({path}) => {
                const state = window.__rbRecoverySync;
                const status = state?.path === path ? state.status : "absent";
                const db = await new Promise(resolve => {
                    const request = indexedDB.open("/userfs");
                    request.onupgradeneeded = () => request.transaction.abort();
                    request.onerror = () => resolve(null);
                    request.onsuccess = () => resolve(request.result);
                });
                if (!db) return {status};
                try {
                    const entry = await new Promise((resolve, reject) => {
                        const tx = db.transaction("FILE_DATA");
                        const request = tx.objectStore("FILE_DATA").get(path);
                        tx.oncomplete = () => resolve(request.result);
                        tx.onabort = () => reject(tx.error);
                    });
                    if (!entry?.contents) return {status};
                    const digest = await crypto.subtle.digest("SHA-256", entry.contents);
                    const sha256 = Array.from(new Uint8Array(digest), byte => byte.toString(16).padStart(2, "0"))
                        .join("");
                    return {status, sha256};
                } finally {
                    db.close();
                }
            }""",
            storage,
        )
        if observation.get("status") == "confirmed" and observation.get("sha256") == storage["sha256"]:
            return observation
        if observation.get("status") == "failed":
            break
        page.wait_for_timeout(100)
    return observation


def web_case(browser_type, url, output, stem, seed, hero, detour, *, checkpoint=False, biome="puits"):
    console = []
    errors = []
    browser = browser_type.launch(args=[
        "--use-gl=swiftshader", "--enable-unsafe-swiftshader",
        "--disable-dev-shm-usage", "--no-sandbox", "--enable-precise-memory-info",
    ])
    try:
        session = browser.new_browser_cdp_session()
        page = browser.new_page()
        page.on("console", lambda message: console.append(message.text))
        page.on("pageerror", lambda error: errors.append(str(error)))
        params = dict(fumee_puits=1, graine=seed, heros=hero, detour=int(detour), biome=biome)
        if checkpoint:
            params["phase"] = "checkpoint"
        page.goto(url + "?" + urlencode(params))
        result = web_wait(page, session, FINAL_TIMEOUT if biome == "final" else TIMEOUT)
        if biome == "final":
            try:
                page.screenshot(path=output / f"{stem}.png", timeout=10_000)
            except Exception as error:
                result["screenshot_error"] = str(error)
        if checkpoint and result.get("ok"):
            saved = result.get("checkpoint", {})
            if (
                saved.get("room") != "puits_cachot" or saved.get("entry") != "from_reserve"
                or saved.get("seed") != seed or saved.get("hero") != hero
                or not saved.get("chest_taken") or saved.get("gold", 0) <= 0
                or not saved.get("terrain") or len(saved.get("position", [])) != 2
            ):
                result.update(ok=False, issue="point de reprise incomplet")
            else:
                start = monotonic()
                storage = result["storage"]
                observed = wait_for_persistent_checkpoint(page, storage)
                result["storage_confirmation"] = {**observed, "seconds": monotonic() - start}
                if observed.get("sha256") != storage["sha256"]:
                    result.update(ok=False, issue="seuil du Cachot relu dans Godot mais absent d’IndexedDB")
                elif observed.get("status") != "confirmed":
                    result.update(ok=False, issue="seuil du Cachot présent dans IndexedDB sans confirmation du jeu")
                else:
                    params["phase"] = "resume"
                    page.evaluate("(query) => history.replaceState(null, '', query)", "?" + urlencode(params))
                    start = monotonic()
                    page.reload()
                    after = web_wait(page, session, 120)
                    result["resume"] = after
                    result["reload_seconds"] = monotonic() - start
                    if not after.get("ok") or after.get("checkpoint") != saved:
                        result.update(ok=False, issue=after.get("issue") or "état différent après rechargement")
        if errors or any("SCRIPT ERROR" in line for line in console):
            result.update(ok=False, issue=f"{result.get('issue') or 'parcours terminé'} · erreur de script (journal)")
        return result
    finally:
        browser.close()
        (output / f"{stem}.log").write_text("\n".join(console + errors) + "\n", encoding="utf-8")


def record(output, stem, seed, hero, detour, run, *, biome="puits"):
    try:
        result = run()
    except Exception as error:
        result = {"ok": False, "issue": str(error)}
    expected_secret = {"cretes": detour, "puits": seed % 2 == 0, "final": seed % 2 == 0}.get(biome)
    if result.get("ok") and (
        result.get("biome") != biome or result.get("seed") != seed or result.get("hero") != hero or result.get("detour") != detour
        or result.get("secret") != expected_secret
    ):
        result.update(ok=False, issue="identité du cas ou présence du secret incorrecte")
    if biome == "final" and result.get("ok"):
        if result.get("pilot_rescue_moves") != 0:
            result.update(ok=False, issue="déplacement de secours du pilote")
        elif (
            result.get("robot_victory") is not True
            or result.get("carton_dismissed") is not True
            or not 0 < (result.get("final_combat_seconds") or 0) <= result.get("seconds", 0)
        ):
            result.update(ok=False, issue="preuve de victoire autonome incomplète")
    if result.get("ok") and (
        result.get("memory_source") not in {"process_rss", "javascript_heap"}
        or not result.get("memory_start_bytes") or not result.get("memory_peak_bytes")
        or any(not visit.get("memory_bytes") for visit in result.get("visits", []))
    ):
        result.update(ok=False, issue="mesure mémoire indisponible")
    if biome == "final" and not result.get("ok"):
        result["robot_victory"] = False
    (output / f"{stem}.json").write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    return result


def display(result):
    duration = f"{result['seconds']:.1f} s" if "seconds" in result else "—"
    rss = f"{result['rss_peak_kib'] / 1024:.1f} Mio" if result.get("rss_peak_kib") else "—"
    fight = result.get("final_combat_seconds")
    if fight is not None:
        duration += f" · Veilleur {fight:.1f} s"
    status = "Réussi" if result.get("ok") else "Échec"
    issue = " ".join(str(result.get("issue") or "").split())[:300].replace("|", r"\|")
    return f"{status} · {duration} · RSS {rss}" + (f" · {issue}" if issue else "")


def matrix(output, platform, run):
    output.mkdir(parents=True, exist_ok=True)
    ok = True
    with (output / "resume.md").open("w", encoding="utf-8") as report:
        report.write(f"## Puits publics · {platform}\n\n")
        report.write("| Graine | Héros | Secret observé | Trajet direct | Détour par la Réserve |\n")
        report.write("|---:|---|---|---|---|\n")
        for seed in SEEDS:
            for hero in HEROES:
                direct = record(output, f"{seed}-{hero}-direct", seed, hero, False,
                                lambda: run(f"{seed}-{hero}-direct", seed, hero, False))
                detour = record(output, f"{seed}-{hero}-reserve", seed, hero, True,
                                lambda: run(f"{seed}-{hero}-reserve", seed, hero, True))
                observed = {case["secret"] for case in (direct, detour) if case.get("secret") is not None}
                secret = {frozenset({True}): "oui", frozenset({False}): "non",
                          frozenset({True, False}): "incohérent"}.get(frozenset(observed), "—")
                report.write(f"| {seed} | {hero} | {secret} | {display(direct)} | {display(detour)} |\n")
                report.flush()
                ok = bool(direct.get("ok") and detour.get("ok")) and ok
        if platform == "Web":
            stem = "51803-sabreur-reprise"
            resume = record(output, stem, 51803, "sabreur", True,
                            lambda: run(stem, 51803, "sabreur", True, checkpoint=True))
            report.write(f"\n**Rechargement Web · graine 51803 · Sabreur** — {display(resume)}")
            if "reload_seconds" in resume:
                report.write(f" · rechargement {resume['reload_seconds']:.2f} s")
            report.write("\n")
            ok = bool(resume.get("ok")) and ok
        for biome, title, detour_name, direct_label, detour_label in (
            ("cretes", "Crêtes publiques", "cave", "Corniche et Souverain", "Cave, liaison secrète et Souverain"),
            ("foret", "Forêt publique", "galerie", "Galerie et Esprit", "Aller-retour dans la galerie et Esprit"),
        ):
            report.write(f"\n## {title} · {platform}\n\n")
            report.write(f"| Graine | Héros | {direct_label} | {detour_label} |\n")
            report.write("|---:|---|---|---|\n")
            for seed in SEEDS:
                for hero in HEROES:
                    cases = []
                    for detour, route in ((False, "direct"), (True, detour_name)):
                        stem = f"{biome}-{seed}-{hero}-{route}"
                        case = record(output, stem, seed, hero, detour,
                                      lambda: run(stem, seed, hero, detour, biome=biome), biome=biome)
                        cases.append(display(case))
                        ok = bool(case.get("ok")) and ok
                    report.write(f"| {seed} | {hero} | {cases[0]} | {cases[1]} |\n")
                    report.flush()
    return 0 if ok else 1


def final_matrix(output, platform, run):
    output.mkdir(parents=True, exist_ok=True)
    ok = True
    with (output / "resume.md").open("w", encoding="utf-8") as report:
        report.write(f"## Puits → Crêtes → Forêt → Retenue → Refuge · {platform}\n\n")
        report.write("| Graine | Héros | Résultat |\n|---:|---|---|\n")
        for seed in SEEDS:
            for hero in HEROES:
                stem = f"final-{seed}-{hero}"
                case = record(output, stem, seed, hero, False,
                              lambda: run(stem, seed, hero, False, biome="final"), biome="final")
                report.write(f"| {seed} | {hero} | {display(case)} |\n")
                report.flush()
                ok = bool(case.get("ok")) and ok
    return 0 if ok else 1


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("platform", choices=("linux", "web"))
    parser.add_argument("target", help="Binaire Linux ou URL locale de l’export Web")
    parser.add_argument("output", type=Path)
    parser.add_argument("--final", action="store_true", help="Jouer uniquement l’expédition complète")
    args = parser.parse_args()
    play = final_matrix if args.final else matrix
    if args.platform == "linux":
        return play(args.output, "Linux",
                      lambda *case, **opts: linux_case(args.target, args.output, *case, **opts))
    from playwright.sync_api import sync_playwright

    with sync_playwright() as playwright:
        return play(args.output, "Web",
                      lambda *case, **opts: web_case(playwright.chromium, args.target, args.output, *case, **opts))


if __name__ == "__main__":
    raise SystemExit(main())
