#!/usr/bin/env python3
"""Parcours automatique complet de la VERSION NAVIGATEUR (Chromium sans écran, Playwright) — CI uniquement.

Usage : python3 tools/parcours_web.py URL DOSSIER [--terrain classique|creuse] [--route A|B] [--heros sabreur|mage] [--budget SECONDES]

Étapes : chargement -> présentation -> menu -> « Jouer en solo » -> cartons -> refuge -> début guidé (gestes AU CLAVIER :
bouger, sauter, descendre, attaquer le pantin, zone, esquiver le sac) -> pilote automatique du jeu (?autopilote=1,
HeroBot + RouteRunner) : refuge -> route -> carrefour -> repaire (chef) -> retour -> sauvegarde après rechargement.
Le jeu expose son état dans window.__etat (tools : scripts/ai/parcours_web.gd, actif seulement avec ?autopilote=1).
Captures à chaque étape, erreurs console, temps de chargement, rapport rapport.md. Code de sortie 0 = tout passe.
"""
import argparse, asyncio, json, os, sys, time
from playwright.async_api import async_playwright

ap = argparse.ArgumentParser()
ap.add_argument("url"); ap.add_argument("out")
ap.add_argument("--terrain", default="classique", choices=["classique", "creuse"])
ap.add_argument("--route", default="A", choices=["A", "B"])
ap.add_argument("--heros", default="sabreur", choices=["sabreur", "mage"])
ap.add_argument("--budget", type=int, default=1500, help="durée maximale du pilote automatique (s)")
args = ap.parse_args()
OUT = args.out
os.makedirs(OUT, exist_ok=True)

LIST_FILES = """async () => { const out = [];
 for (const d of await indexedDB.databases()) {
  const db = await new Promise((r, j) => { const q = indexedDB.open(d.name); q.onsuccess = () => r(q.result); q.onerror = j; });
  for (const s of db.objectStoreNames) {
   const keys = await new Promise(r => { const q = db.transaction(s).objectStore(s).getAllKeys(); q.onsuccess = () => r(q.result); });
   out.push(...keys.map(String)); }
  db.close(); }
 return out; }"""

T0 = time.time()
logs: list[str] = []
steps: list[dict] = []   # {nom, ok, duree, note}
fails: list[str] = []
timings: dict = {}
contexte: dict = {"mode": "solo"}
shots: list[str] = []


def now() -> float:
    return time.time() - T0


def say(msg: str) -> None:
    print(f"[{now():6.1f}s] {msg}", flush=True)


def record(nom: str, ok: bool, t_start: float, note: str = "") -> None:
    steps.append({"nom": nom, "ok": ok, "duree": round(time.time() - t_start, 1), "note": note})
    say(("OK    " if ok else "ECHEC ") + nom + (f" — {note}" if note else ""))
    if not ok:
        fails.append(f"{nom} : {note}" if note else nom)


async def shot(pg, name: str) -> None:
    path = f"{OUT}/{len(shots) + 1:02d}_{name}.png"
    try:
        await pg.screenshot(path=path, timeout=30000)
        shots.append(path)
    except Exception as e:  # une capture ratée ne doit jamais faire échouer le parcours
        say(f"capture impossible ({name}) : {e}")


async def etat(pg):
    try:
        return await pg.evaluate("window.__etat || null")
    except Exception:
        return None


async def wait_log(needle: str, timeout_s: float, count: int = 1) -> bool:
    end = time.time() + timeout_s
    while time.time() < end:
        if sum(needle in l for l in logs) >= count:
            return True
        await asyncio.sleep(0.25)
    return False


async def until(pg, pred, timeout_s: float, poll: float = 0.1):
    end = time.time() + timeout_s
    while time.time() < end:
        s = await etat(pg)
        if s is not None and pred(s):
            return s
        await asyncio.sleep(poll)
    return None


async def tap(pg, key: str, ms: int = 80) -> None:
    await pg.keyboard.down(key); await pg.wait_for_timeout(ms); await pg.keyboard.up(key)


async def release_all(pg) -> None:
    for k in ("KeyA", "KeyD", "KeyS", "KeyW", "KeyJ", "KeyK", "KeyL", "Space"):
        await pg.keyboard.up(k)


async def walk_to(pg, x: float, tol: float, timeout_s: float) -> bool:
    """Marche (D / A) jusqu'à x ± tol, boucle fermée sur la position du héros."""
    end = time.time() + timeout_s
    held = None
    try:
        while time.time() < end:
            s = await etat(pg)
            if s is None or "x" not in s:
                await asyncio.sleep(0.1); continue
            dx = x - s["x"]
            if abs(dx) <= tol:
                return True
            want = "KeyD" if dx > 0 else "KeyA"
            if want != held:
                if held: await pg.keyboard.up(held)
                await pg.keyboard.down(want); held = want
            await asyncio.sleep(0.05)
        return False
    finally:
        if held: await pg.keyboard.up(held)


def fait(s, step: str) -> bool:
    return s is not None and step in (s.get("guide_fait") or [])


async def gesture_move(pg) -> bool:
    s = await until(pg, lambda s: "pantin_x" in s, 20)
    if s is None:
        return False
    await walk_to(pg, s["pantin_x"] - 40, 8, 25)
    return fait(await until(pg, lambda s: fait(s, "bouger"), 5), "bouger")


async def gesture_jump_and_down(pg) -> tuple[bool, bool]:
    """Sauter sur une surface surélevée puis redescendre (bas + saut à travers une planche, ou pas d'un gradin)."""
    end = time.time() + 60
    direction = "KeyA"
    s = await etat(pg)
    while time.time() < end and not fait(s, "sauter"):
        await pg.keyboard.down(direction)
        for _ in range(3):
            await tap(pg, "Space", 150)
            await pg.wait_for_timeout(450)
            s = await etat(pg)
            if fait(s, "sauter"):
                break
        await pg.keyboard.up(direction)
        s = await etat(pg)
        if s and s.get("x", 480) < 130: direction = "KeyD"
        elif s and s.get("x", 480) > 700: direction = "KeyA"
    jumped = fait(s, "sauter")
    await pg.wait_for_timeout(500)
    tries = 0
    while time.time() < end + 40 and jumped and not fait(s, "descendre") and tries < 8:
        tries += 1
        await pg.keyboard.down("KeyS"); await tap(pg, "Space", 120); await pg.wait_for_timeout(700); await pg.keyboard.up("KeyS")
        s = await etat(pg)
        if fait(s, "descendre"):
            break
        await tap(pg, "KeyD", 400)   # variante creusée : redescendre en marchant hors du gradin
        await pg.wait_for_timeout(700)
        s = await etat(pg)
        if not fait(s, "descendre") and s and s.get("sol") and s.get("y", 0) > 290:
            # retour au sol sans avoir « descendu » : remonter pour réessayer
            await pg.keyboard.down("KeyA")
            for _ in range(3):
                await tap(pg, "Space", 150); await pg.wait_for_timeout(450)
            await pg.keyboard.up("KeyA")
    s = await etat(pg)
    return jumped, fait(s, "descendre")


async def gesture_attack(pg) -> bool:
    s = await until(pg, lambda s: "pantin_x" in s, 10)
    if s is None:
        return False
    end = time.time() + 40
    while time.time() < end and not fait(s, "attaquer"):
        await walk_to(pg, s["pantin_x"] - 22, 5, 15)
        for _ in range(4):
            await tap(pg, "KeyJ", 90); await pg.wait_for_timeout(330)
        s = await etat(pg) or s
    return fait(s, "attaquer")


async def gesture_zone(pg) -> bool:
    s = await etat(pg)
    end = time.time() + 25
    while time.time() < end and not fait(s, "zone"):
        await tap(pg, "KeyK", 90); await pg.wait_for_timeout(700)
        s = await etat(pg)
    return fait(s, "zone")


async def gesture_dodge(pg) -> bool:
    s = await until(pg, lambda s: "sac_x" in s, 10)
    if s is None:
        return False
    await walk_to(pg, s["sac_x"] + 12, 6, 20)
    end = time.time() + 60
    while time.time() < end and not fait(s, "esquiver"):
        s = await etat(pg) or s
        if s.get("sac_phase") == 1:      # balancement annoncé : on esquive
            await tap(pg, "KeyL", 90)
            await pg.wait_for_timeout(400)
        else:
            await pg.wait_for_timeout(60)
        s = await etat(pg) or s
    return fait(s, "esquiver")


async def main() -> int:
    url = f"{args.url}?autopilote=1&historique=1&route={args.route}&heros={args.heros}" + ("&terrain=creuse" if args.terrain == "creuse" else "")
    say(f"parcours : {url}")
    async with async_playwright() as p:
        b = await p.chromium.launch(args=["--use-gl=swiftshader", "--enable-unsafe-swiftshader", "--disable-dev-shm-usage", "--no-sandbox"])
        pg = await (await b.new_context(viewport={"width": 960, "height": 540})).new_page()
        pg.on("console", lambda m: logs.append(f"[{m.type}] {m.text}"))
        pg.on("pageerror", lambda e: logs.append(f"[pageerror] {e}"))

        # 1. Chargement
        t = time.time()
        await pg.goto(url, wait_until="load", timeout=180000)
        timings["page_chargee_s"] = round(time.time() - t, 1)
        ok = await wait_log("Godot Engine v", 120)
        timings["moteur_demarre_s"] = round(time.time() - t, 1)
        record("chargement : le moteur démarre", ok, t, f"page {timings['page_chargee_s']} s, moteur {timings['moteur_demarre_s']} s")
        if not ok:
            await shot(pg, "ECHEC_moteur"); await b.close(); return finish(b)
        await pg.wait_for_timeout(8000)
        await shot(pg, "presentation")

        # 2. Présentation -> menu -> Jouer en solo
        t = time.time()
        await pg.mouse.click(480, 270)
        await pg.keyboard.press("Enter"); await pg.wait_for_timeout(2500)
        await shot(pg, "menu")
        await pg.keyboard.press("ArrowDown"); await pg.wait_for_timeout(800)
        await pg.keyboard.press("Enter")
        t_play = time.time()
        await pg.wait_for_timeout(3000)
        await shot(pg, "cartons")
        for _ in range(3):
            await tap(pg, "Enter")
            await pg.wait_for_timeout(300)
        s = await until(pg, lambda s: s.get("secteur") == "refuge", 120)
        timings["jouer_vers_refuge_s"] = round(time.time() - t_play, 1)
        record("menu -> Jouer en solo -> refuge (cartons compris)", s is not None, t, f"{timings['jouer_vers_refuge_s']} s")
        if s is None:
            await shot(pg, "ECHEC_refuge"); await b.close(); return finish(b)
        await pg.wait_for_timeout(1500)
        await shot(pg, "refuge")
        s = await etat(pg) or s
        record(f"héros joué = {args.heros}", s.get("heros") == args.heros, time.time(), f"état : {s.get('heros')}")

        # 3. Début guidé, gestes réels au clavier
        for nom, fn in (("bouger", gesture_move),):
            t = time.time(); record(f"guidé : {nom}", await fn(pg), t); await shot(pg, f"guide_{nom}")
        t = time.time(); j, d = await gesture_jump_and_down(pg)
        record("guidé : sauter", j, t); record("guidé : descendre", d, t); await shot(pg, "guide_sauter_descendre")
        t = time.time(); record("guidé : attaquer le pantin (3 coups)", await gesture_attack(pg), t); await shot(pg, "guide_attaquer")
        t = time.time(); record("guidé : attaque de zone", await gesture_zone(pg), t); await shot(pg, "guide_zone")
        t = time.time(); record("guidé : esquiver le sac", await gesture_dodge(pg), t); await shot(pg, "guide_esquiver")
        await release_all(pg)

        # 4. Pilote automatique : refuge -> ... -> repaire -> retour
        say("pilote automatique : signal de départ")
        await pg.evaluate("window.__autopilote_go = true")
        t_pilot = time.time()
        last_sector, last_change, last_pos, last_move = "refuge", time.time(), None, time.time()
        sector_log: list[dict] = []
        seen_lair, shot_t = False, time.time()
        s = None
        while time.time() - t_pilot < args.budget:
            await asyncio.sleep(1.0)
            s = await etat(pg)
            if s is None:
                continue
            for key in ("seed", "heros", "route", "camp"):
                value = s.get(key)
                if value not in (None, "", "undecided"):
                    contexte[key] = value
            if s["secteur"] != last_sector:
                dur = time.time() - last_change
                sector_log.append({"de": last_sector, "vers": s["secteur"], "apres_s": round(dur, 1), "image_max_ms": s.get("image_max_ms")})
                say(f"secteur {last_sector} -> {s['secteur']} après {dur:.0f} s (plus longue image {s.get('image_max_ms')} ms)")
                last_sector, last_change = s["secteur"], time.time()
                await pg.wait_for_timeout(2500)
                await shot(pg, f"secteur_{s['secteur']}")
                shot_t = time.time()
                seen_lair = seen_lair or s["secteur"] == "repaire"
            elif time.time() - shot_t > 90:
                await shot(pg, f"en_cours_{s['secteur']}"); shot_t = time.time()
            pos = (s["secteur"], round(s.get("x", 0) / 12), round(s.get("y", 0) / 12))
            if pos != last_pos:
                last_pos, last_move = pos, time.time()
            elif time.time() - last_move > 150:
                await shot(pg, f"ECHEC_bloque_{s['secteur']}")
                record("pilote : progression", False, t_pilot, f"BLOQUÉ dans « {s['secteur']} » à ({s.get('x')},{s.get('y')}) depuis 150 s, pv {s.get('pv')}, ennemis restants {s.get('restants')}")
                break
            if s.get("boucle_finie"):
                break
        else:
            await shot(pg, "ECHEC_budget")
            record("pilote : parcours terminé dans le temps imparti", False, t_pilot,
                   f"budget {args.budget} s épuisé dans « {s['secteur'] if s else '?'} » ; visites {s.get('visites') if s else '?'}")
        visites = (s or {}).get("visites", [])
        timings["secteurs"] = sector_log
        record("pilote : accès au carrefour", "carrefour" in visites, t_pilot, f"visites : {visites}" if "carrefour" not in visites else "")
        record("pilote : accès au repaire du chef", "repaire" in visites, t_pilot, f"visites : {visites}" if "repaire" not in visites else "")
        issues = (s or {}).get("issues", [])
        say(f"issues : {issues}")
        chef = [i for i in issues if i.startswith("repaire")]
        timings["issues"] = issues
        timings["boucle_finie"] = bool((s or {}).get("boucle_finie"))
        victoire = "repaire:victory" in issues and timings["boucle_finie"] and (s or {}).get("secteur") == "refuge"
        record("pilote : chef vaincu (repaire:victory) ET retour au refuge", victoire, t_pilot,
               "" if victoire else f"issues {issues}, boucle finie {timings['boucle_finie']}, secteur final {(s or {}).get('secteur')}")
        say(f"chef : {'combat engagé, issues ' + str(chef) if chef else 'aucune issue enregistrée au repaire'} ; boucle finie : {timings['boucle_finie']}")

        # 5. Sauvegarde et rechargement
        t = time.time()
        files = await pg.evaluate(LIST_FILES)
        saves = [f for f in files if f.endswith("/save/monde.sav") or f.endswith("/save/profil.sav")]
        record("sauvegarde présente après le parcours", len(saves) >= 2, t, f"{saves}")
        t_rl = time.time()
        await pg.reload(wait_until="load")
        ok = await wait_log("Godot Engine v", 120, count=2)
        timings["rechargement_moteur_s"] = round(time.time() - t_rl, 1)
        await pg.wait_for_timeout(10000)
        after = [f for f in await pg.evaluate(LIST_FILES) if f in saves]
        record("sauvegarde conservée après rechargement de la page", ok and sorted(after) == sorted(saves), t,
               f"moteur relancé en {timings['rechargement_moteur_s']} s ; avant {len(saves)} fichiers, après {len(after)}")
        await shot(pg, "apres_rechargement")
        await b.close()
    return finish(None)


def finish(_b) -> int:
    fatal = [l for l in logs if l.startswith("[pageerror]") or "SCRIPT ERROR" in l or "ERROR:" in l]
    other_err = [l for l in logs if l.startswith("[error]") and l not in fatal]
    warns = [l for l in logs if l.startswith("[warning]")]
    if fatal:
        fails.append(f"{len(fatal)} erreur(s) moteur/JS : " + " | ".join(fatal[:5]))
    utiles = [l for l in logs if "[parcours]" in l or l.startswith(("[error]", "[pageerror]", "[warning]"))]
    with open(f"{OUT}/console.log", "w") as f:
        f.write("\n".join(l[:400] for l in utiles))
    lines = [f"# Parcours web — terrain {args.terrain}, route {args.route}, héros {args.heros}", "", "## Étapes", ""]
    lines += [f"- {'OK' if s['ok'] else 'ECHEC'} — {s['nom']} ({s['duree']} s){' : ' + s['note'] if s['note'] else ''}" for s in steps]
    lines += ["", "## Temps mesurés", "", "```json", json.dumps(timings, ensure_ascii=False, indent=1), "```", "",
              f"## Console : {len(fatal)} erreur(s) moteur/JS, {len(other_err)} autre(s) erreur(s) navigateur, {len(warns)} avertissement(s)", ""]
    lines += [f"- {l[:300]}" for l in (fatal + other_err)[:25]]
    lines += ["", "## Résultat", "", ("ÉCHEC : " + " ; ".join(fails)) if fails else "TOUT PASSE"]
    rapport = "\n".join(lines)
    open(f"{OUT}/rapport.md", "w").write(rapport)
    with open(f"{OUT}/preuves-web.json", "w", encoding="utf-8") as f:
        json.dump({"contexte": contexte, "route_visee": args.route, "terrain": args.terrain, "heros_vise": args.heros,
                   "steps": steps, "captures": [os.path.basename(path) for path in shots],
                   "ok": not fails}, f, ensure_ascii=False, indent=2)
    summ = os.environ.get("GITHUB_STEP_SUMMARY")
    if summ:
        open(summ, "a").write(rapport + "\n")
    print("\n" + "\n".join(l for l in logs if "[parcours]" in l)[-3000:])
    print("\n" + rapport)
    return 1 if fails else 0


sys.exit(asyncio.run(main()))
