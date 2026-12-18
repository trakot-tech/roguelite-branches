#!/usr/bin/env python3
"""Essai de fumée de la version navigateur (Chromium sans écran, Playwright).

Usage : python3 tools/web_smoke.py URL DOSSIER_CAPTURES
Vérifie : le moteur démarre sans erreur fatale ; « Jouer en solo » mène au refuge et crée la sauvegarde ;
après rechargement de la page, la sauvegarde (monde + profil) est toujours là. Code de sortie 0 si tout passe.
"""
import asyncio, sys
from urllib.parse import parse_qsl, urlencode, urlsplit

from playwright.async_api import async_playwright

URL, OUT = sys.argv[1], sys.argv[2]
LIST_FILES = """async () => { const out = [];
 for (const d of await indexedDB.databases()) {
  const db = await new Promise((r, j) => { const q = indexedDB.open(d.name); q.onsuccess = () => r(q.result); q.onerror = j; });
  for (const s of db.objectStoreNames) {
   const keys = await new Promise(r => { const q = db.transaction(s).objectStore(s).getAllKeys(); q.onsuccess = () => r(q.result); });
   out.push(...keys.map(String)); }
  db.close(); }
 return out; }"""


async def wait_for_log(logs, needle, timeout_s, count=1):
    for _ in range(timeout_s * 2):
        if sum(needle in l for l in logs) >= count:
            return True
        await asyncio.sleep(0.5)
    return False


async def main() -> int:
    fails = []
    async with async_playwright() as p:
        b = await p.chromium.launch(args=["--use-gl=swiftshader", "--enable-unsafe-swiftshader", "--disable-dev-shm-usage", "--no-sandbox"])
        pg = await (await b.new_context(viewport={"width": 960, "height": 540})).new_page()
        logs = []
        pg.on("console", lambda m: logs.append(f"[{m.type}] {m.text}"))
        pg.on("pageerror", lambda e: logs.append(f"[pageerror] {e}"))
        url = urlsplit(URL)
        query = [pair for pair in parse_qsl(url.query, keep_blank_values=True) if pair[0] != "parcours"]
        query.append(("parcours", "1"))  # télémétrie seule, sans pilote
        await pg.goto(url._replace(query=urlencode(query)).geturl(), wait_until="load", timeout=120000)
        if not await wait_for_log(logs, "Godot Engine v", 90):
            fails.append("le moteur n'a pas démarré")
        await pg.wait_for_timeout(8000)
        await pg.screenshot(path=f"{OUT}/1_menu.png")
        await pg.mouse.click(480, 270)
        await pg.keyboard.press("Enter"); await pg.wait_for_timeout(2500)      # présentation -> menu
        await pg.keyboard.press("ArrowDown"); await pg.wait_for_timeout(800)   # Héros -> Jouer en solo
        await pg.keyboard.press("Enter")
        await pg.wait_for_timeout(3000)
        for _ in range(3):
            await pg.keyboard.press("Enter", delay=80)
            await pg.wait_for_timeout(300)
        if not await wait_for_log(logs, "[parcours] secteur=refuge ", 120):
            fails.append("Refuge non atteint après les cartons")
        await pg.keyboard.down("KeyD"); await pg.wait_for_timeout(1500); await pg.keyboard.up("KeyD")
        await pg.screenshot(path=f"{OUT}/2_refuge.png")
        # Le Refuge bourg (2560 px) est plus lourd à dessiner en rendu logiciel : la copie vers IndexedDB, faite
        # entre deux images, peut arriver quelques secondes après l'arrivée. On attend la sauvegarde (20 s au plus)
        # au lieu de la lire une seule fois ; l'exigence (monde + profil présents) est inchangée.
        saves = []
        for _ in range(40):
            files = await pg.evaluate(LIST_FILES)
            saves = [f for f in files if f.endswith("/save/monde.sav") or f.endswith("/save/profil.sav")]
            if len(saves) >= 2:
                break
            await pg.wait_for_timeout(500)
        if len(saves) < 2:
            fails.append(f"sauvegarde absente après le départ en solo ({saves})")
        await pg.reload(wait_until="load")
        if not await wait_for_log(logs, "Godot Engine v", 90, count=2):
            fails.append("le moteur n'a pas redémarré après rechargement")
        await pg.wait_for_timeout(10000)
        after = [f for f in await pg.evaluate(LIST_FILES) if f in saves]
        if sorted(after) != sorted(saves):
            fails.append("sauvegarde perdue après rechargement")
        await pg.screenshot(path=f"{OUT}/3_apres_rechargement.png")
        fatal = [l for l in logs if l.startswith("[pageerror]") or "SCRIPT ERROR" in l or ("[error]" in l and "ERROR" in l)]
        if fatal:
            fails.append("erreurs : " + " | ".join(fatal[:5]))
        await b.close()
    print("\n".join(logs[-15:]))
    print("ÉCHEC : " + " ; ".join(fails) if fails else "ESSAI NAVIGATEUR : TOUT PASSE")
    return 1 if fails else 0

sys.exit(asyncio.run(main()))
