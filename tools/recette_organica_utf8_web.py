#!/usr/bin/env python3
"""Recette Chromium locale CB-19 ; requiert Python Playwright et Chromium.

Depuis la copie du projet plus le générateur tests/recette_organica_utf8_web.* :
  XDG_DATA_HOME="$(mktemp -d)" godot --headless --path . \
      res://tests/recette_organica_utf8_web.tscn -- /absolute/new-fixtures
  godot --headless --path . --export-release Web /absolute/export/index.html
  python tools/recette_organica_utf8_web.py --export /absolute/export \
      --fixtures /absolute/new-fixtures --artifacts /absolute/proof \
      --source scripts/core/save_store.gd --hall-ocr

L'OCR optionnel (Pillow + tesseract) vérifie le libellé de la scène rendue.
La mutation optionnelle isole seulement le comparateur JS en page vierge.
L’export ne dépend pas du générateur de fixture et n’est jamais modifié ici.
"""
import argparse
import base64, functools, json, re, threading
import time
import subprocess
from io import BytesIO
from http.server import SimpleHTTPRequestHandler,ThreadingHTTPServer
from pathlib import Path
from playwright.sync_api import sync_playwright
parser = argparse.ArgumentParser(description="Recette CB-19 sur export Godot local, via Chromium/Playwright")
parser.add_argument("--export", type=Path, required=True, help="Dossier contenant index.html + pck + wasm")
parser.add_argument("--fixtures", type=Path, required=True, help="Dossiers Godot incompatible et terminal_valid")
parser.add_argument("--chromium", type=Path, help="Binaire Chromium ; Playwright par défaut")
parser.add_argument("--artifacts", type=Path, required=True, help="Dossier des captures et du rapport JSON")
parser.add_argument("--only", choices=["incompatible", "terminal_valid"])
parser.add_argument("--source", type=Path, help="save_store.gd exact ; active le contrôle muté de la comparaison des octets")
parser.add_argument("--hall-ocr", action="store_true", help="Vérifie le HUD à l'écran avec Pillow + tesseract")
args = parser.parse_args()
export = args.export.resolve()
for name in ("index.html", "index.pck", "index.wasm"):
 if not (export / name).is_file():
  parser.error(f"Export incomplet : {export / name}")
args.artifacts.mkdir(parents=True, exist_ok=True)
class Quiet(SimpleHTTPRequestHandler):
 def log_message(self,*a): pass
 def do_GET(self):
  if self.path != "/cb19-fixture":
   return super().do_GET()
  body = "<!doctype html><meta charset=utf-8><title>Fixture isolée CB-19</title>".encode()
  self.send_response(200)
  self.send_header("Content-Type", "text/html; charset=utf-8")
  self.send_header("Content-Length", str(len(body)))
  self.end_headers()
  self.wfile.write(body)
server=ThreadingHTTPServer(("127.0.0.1",0),functools.partial(Quiet,directory=str(export)))
threading.Thread(target=server.serve_forever,daemon=True).start()
url=f"http://127.0.0.1:{server.server_port}"
PREFIX="/userfs/godot/app_userdata/Roguelite Branches (prototype)/organica_web"
DB_FUN="""async (openMode) => {
 const req=indexedDB.open('/userfs',21);
 return await new Promise((ok,fail)=>{
   req.onupgradeneeded=()=>{
     const store=req.result.createObjectStore('FILE_DATA');
     store.createIndex('timestamp','timestamp',{unique:false});
   };
   req.onerror=()=>fail(req.error);
   req.onsuccess=()=>ok(req.result);
 });
}"""
def init(page,fixture):
 page.goto(url+"/cb19-fixture")
 files={p.name:base64.b64encode(p.read_bytes()).decode() for p in (args.fixtures/fixture).glob("*.sav*")}
 assert set(files)=={"monde.sav","reprise.sav","reprise.sav.defaite","profil.sav"}, files.keys()
 page.evaluate("""async ({files,root}) => {
  const db=await ("""+DB_FUN+""")();
  await new Promise((ok,fail)=>{
    const tx=db.transaction("FILE_DATA","readwrite"),s=tx.objectStore("FILE_DATA");
    const dirs=root.split('/').slice(2);
    let p='/userfs';
    const stamp=new Date();
    for(const dir of dirs){
      p+='/'+dir;
      s.put({timestamp:stamp,mode:0o40755},p);
    }
    for (const [file,body] of Object.entries(files))
      s.put({timestamp:stamp,mode:0o100644,contents:Uint8Array.from(atob(body),c=>c.charCodeAt(0))},root+'/'+file);
    tx.oncomplete=ok; tx.onabort=()=>fail(tx.error);
  });
  db.close();
 }""",{"files":files,"root":PREFIX})
 assert page.evaluate("Object.keys(localStorage).filter(k=>k.startsWith('rb:defaite:')).length")==0
 return base64.b64decode(files["reprise.sav.defaite"]).decode()
def read(page):
 return page.evaluate("""async root => {
    const db=await ("""+DB_FUN+""")();
    const tx=db.transaction("FILE_DATA"), store=tx.objectStore("FILE_DATA");
    const names=["monde.sav","reprise.sav","reprise.sav.defaite"];
    const gets=names.map(n=>store.get(root+'/'+n));
    const rec=await new Promise((ok,fail)=>{
       tx.oncomplete=()=>ok(gets.map(g=>g.result?.contents ? new TextDecoder("utf-8", {fatal:true}).decode(g.result.contents) : ""));
       tx.onabort=()=>fail(tx.error);
    });
    db.close();
    return {world:rec[0],checkpoint:rec[1],receipt:rec[2],
      closed:window.__rbFileSync?.get(root+'/monde.sav')?.status ?? '',
      checkpointStatus:window.__rbFileSync?.get(root+'/reprise.sav')?.status ?? '',
      ls:Object.keys(localStorage).filter(k=>k.startsWith('rb:defaite:')).length};
 }""",PREFIX)
def runid(body):
 return next(iter(re.findall(r"defeat_run_id[^a-z0-9]+([0-9a-f]{32})",body)),"")
def shot(page,label):
 image=page.screenshot(path=str(args.artifacts/("cb19-"+label+".png")),timeout=20000)
 if args.hall_ocr:
  from PIL import Image
  crop=Image.open(BytesIO(image)).crop((669,93,798,109)).resize((774,96))
  raster=BytesIO()
  crop.save(raster,"PNG")
  ocr=subprocess.run(["tesseract","stdin","stdout","--psm","7"],input=raster.getvalue(),capture_output=True,check=True)
  visible=ocr.stdout.decode("utf-8").lower()
  assert "organica" in visible and "attente" in visible, f"HUD du hall non reconnu : {visible!r} ({label})"
  print(f"{label} : HUD du hall reconnu",flush=True)
def click(page,first):
 if first:
  page.goto(url+"/index.html?autopilote=1",wait_until="load")
 else:
  page.reload(wait_until="load")
 page.wait_for_selector("canvas",timeout=30000)
 page.wait_for_timeout(2800)
 if first:
  page.mouse.click(480,337)
  page.wait_for_timeout(720)
 page.mouse.click(480,267)
 page.wait_for_timeout(1400)
def wait(page, pred, seconds=25):
 end=time.monotonic()+seconds
 while time.monotonic()<end:
  value=read(page)
  if pred(value): return value
  page.wait_for_timeout(180)
 raise AssertionError({k:(len(v) if k in ["world","checkpoint","receipt"] else v) for k,v in value.items()})
def check_hall(value):
 envelope=json.loads(value["checkpoint"], strict=False)
 body=envelope["body"]
 assert re.search(r'"sector"\s*:\s*&?"organica_attente"',body), "checkpoint hors hall"
 assert '"organica_attente"' in body and value["ls"]==0
result={}
with sync_playwright() as p:
 b=p.chromium.launch(executable_path=str(args.chromium) if args.chromium else None,args=["--no-sandbox","--use-angle=swiftshader","--enable-unsafe-swiftshader"])
 for fixture in ([args.only] if args.only else ["incompatible","terminal_valid"]):
  c=b.new_context(viewport={"width":960,"height":540})
  page=c.new_page()
  page.on("pageerror",lambda e: print("PAGE ERROR",e,flush=True))
  page.on("console",lambda m: print("CONSOLE",m.type,m.text[:260],flush=True) if m.type=="error" else None)
  receipt=init(page,fixture); old=runid(receipt); assert old
  before=read(page); assert before["receipt"]==receipt and before["ls"]==0 and runid(before["checkpoint"])==old
  print(f"{fixture}: source fixture Godot, reçu seulement IndexedDB, avant bouton",flush=True)
  click(page,True)
  got=wait(page,lambda x: runid(x["checkpoint"]) not in ("",old))
  new=runid(got["checkpoint"])
  check_hall(got)
  if fixture=="incompatible":
   assert got["receipt"]==receipt and old not in got["world"] and got["ls"]==0
   print("A OK : nouveau seuil ; ancien reçu reste identique octet pour octet ; aucune clôture inventée.",flush=True)
  else:
   got=wait(page,lambda x: x["closed"] in ("confirmed","failed"))
   print("B fermeture:",got["closed"],"seuil:",got["checkpointStatus"],"reçu présent:",bool(got["receipt"]),flush=True)
   assert runid(got["checkpoint"])==new and got["world"].count(old)==1 and got["world"].count("echec")==1 and got["ls"]==0
   first_status=got["closed"]
   first_checkpoint_status=got["checkpointStatus"]
   if first_status=="failed":
    assert got["receipt"]==receipt, "reçu perdu malgré une clôture non confirmée"
    shot(page,fixture+"-avant-nouvelle-preuve")
    click(page,False)  # une seule relance : le reçu doit survivre jusqu'à la confirmation

   got=wait(page,lambda x: x["closed"]=="confirmed" and not x["receipt"])
   assert runid(got["checkpoint"])==new and got["world"].count(old)==1 and got["ls"]==0
   accents=sorted(set(ch for ch in got["world"] if ord(ch)>127))
   assert accents and "\ufffd" not in got["world"], "le monde ne contient pas d’accent UTF-8 valide"
   result[fixture]={"old_run":old,"new_run":new,"world_status":got["closed"],"world_first_status":first_status,"checkpoint_first_status":first_checkpoint_status,"accents":accents}

   print("B OK : vraie clôture unique dans le monde, IndexedDB confirme le seuil de remplacement et le reçu est purgé.",flush=True)
  if fixture=="incompatible":
   got=wait(page,lambda x: runid(x["checkpoint"])==new and x["checkpointStatus"]=="confirmed")
  saved_checkpoint=got["checkpoint"]
  saved_world=got["world"]
  shot(page,fixture+"-apres-clic")
  click(page,False)
  # La reprise valide relit le seuil sans le réécrire. Un nouvel ACK est donc
  # inutile ici ; le seuil était confirmé avant reload et on compare ses octets.
  got=wait(page,lambda x: runid(x["checkpoint"])==new)
  assert got["checkpoint"]==saved_checkpoint, "seuil modifié au rechargement"
  if fixture=="terminal_valid":
   assert got["world"]==saved_world and got["world"].count(old)==1, "clôture non durable ou répétée"
  check_hall(got)
  result.setdefault(fixture, {"old_run":old,"new_run":new})
  result[fixture].update({"checkpoint_confirmed_before_reload":(fixture=="incompatible" or first_checkpoint_status=="confirmed"),"reload_same_checkpoint":True,"hall_pin":True,"receipt_after_reload":bool(got["receipt"])})
  assert got["receipt"]==(receipt if fixture=="incompatible" else "") and got["ls"]==0
  shot(page,fixture+"-apres-rechargement")
  print(f"{fixture}: OK après vrai rechargement et nouveau clic, même nouvel identifiant durable.",flush=True)
  c.close()
 if args.source:
  # Extraire la vraie fonction sans modifier le source, le pck ni les sauvegardes.
  source=args.source.read_text(encoding="utf-8")
  compare=re.search(r"const matchesBytes = \(contents, expected\) => \{.*?\n\s*\};",source,re.S)
  assert compare is not None, "fonction de comparaison de CB-19 introuvable"
  mutated=re.sub(r"const actual = preview.*?: contents;", "const actual = contents;", compare[0],flags=re.S)
  assert mutated!=compare[0], "mutation de la conversion non appliquée"
  control=b.new_page()
  statuses=[]
  for implementation in (compare[0],mutated):
   statuses.append(control.evaluate("""() => {
    const preview=true;
    """+implementation+"""
    const bytes=new TextEncoder().encode("été — échec");
    const signed=new Int8Array(bytes.buffer);
    return {signed:signed.some(byte=>byte<0),confirmed:matchesBytes(signed,bytes)};
   }"""))
  assert statuses==[{"signed":True,"confirmed":True},{"signed":True,"confirmed":False}], statuses
  result["signed_octet_control"]={"original":statuses[0],"mutation":statuses[1],"scope":"comparison_only"}
 b.close()
(args.artifacts/"recette-utf8.json").write_text(json.dumps(result,ensure_ascii=False,indent=2)+"\n",encoding="utf-8")
server.shutdown()
server.server_close()
print(f"CB19 CHROMIUM : {len(result) - int(bool(args.source))} cas export validés",flush=True)
