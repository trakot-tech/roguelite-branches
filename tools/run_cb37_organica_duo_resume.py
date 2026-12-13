#!/usr/bin/env python3
"""CB37 native playtest: two pairs in succession, one shared host save and returning token."""
import argparse, hashlib, json, os, socket, subprocess, sys, tempfile, time
from pathlib import Path
here = Path(__file__).resolve().parents[1]
ap = argparse.ArgumentParser(description=__doc__)
ap.add_argument("--project", default=str(here))
ap.add_argument("--out")
ap.add_argument("--variant", choices=["same", "adjacent"], default="same")
a = ap.parse_args()
if not sys.platform.startswith('linux'):
    ap.error('Cette recette isole les données du client Linux avec XDG.')
project = Path(a.project).resolve()
out = Path(a.out).resolve() if a.out else Path(tempfile.mkdtemp(prefix="rb-cb37-duo-"))
out.mkdir(exist_ok=True, parents=True)
if any(out.iterdir()):
    ap.error('--out doit désigner un dossier neuf ou vide.')
with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
    probe.bind(("127.0.0.1", 0))
    port = probe.getsockname()[1]
print("CB37 duo proof:", out, flush=True)
procs = []
game = os.environ.get("GODOT", "godot")
token = "cb37-same-invited-profile"
def start(role, phase, sha=""):
    env = dict(os.environ, GODOT_SILENCE_ROOT_WARNING="1")
    for xdg in ["XDG_CACHE_HOME", "XDG_CONFIG_HOME", "XDG_DATA_HOME"]:
        path = out / (role + "-" + xdg.lower())
        path.mkdir(exist_ok=True)
        env[xdg] = str(path)
    role_args = ["--host", "--bind=127.0.0.1", "--hero=sabreur"] if role == "host" else [
        "--join=127.0.0.1", "--hero=mage", f"--token={token}", "--stay"]
    args = [game,"--headless","--max-fps","60","--path",str(project),"--script",str(here/"tests/cb37_organica_duo_resume_process.gd"),"--",*role_args,
            "--coop-biomes-trial","--organica-trial","--organica-bloc","--resume", "--no-guide","--no-journal",
            "--lag=80","--loss=0.02",f"--port={port}",f"--save-dir={out / (role + '-save')}",
            f"--cb37-duo-role={role}",f"--cb37-duo-phase={phase}",f"--cb37-duo-variant={a.variant}",f"--cb37-duo-out={out}",f"--cb37-duo-sha={sha}"]
    with (out / f"{phase}-{role}.log").open("w") as log:
        proc = subprocess.Popen(args, stdout=log, stderr=subprocess.STDOUT, env=env)
    procs.append(proc)
    return proc
def wait_file(name, proc, sec=90):
    stop = time.monotonic() + sec
    f = out / name
    while not f.is_file() and proc.poll() is None and time.monotonic() < stop:
        time.sleep(0.06)
    assert f.is_file(), (name, proc.poll(), out)
    return json.loads(f.read_text())
def phase(name, sha=""):
    h = start("host", name, sha)
    wait_file(f"{name}-host-ready", h)
    g = start("guest", name, sha)
    assert h.wait(timeout=108) == 0, (name, "host", out)
    assert g.wait(timeout=40) == 0, (name, "guest", out)
    for role in ["host", "guest"]:
        log = (out / f"{name}-{role}.log").read_text()
        assert "SCRIPT ERROR:" not in log and "Parse Error" not in log, log
    return h, g
try:
    h, g = phase("first")
    before = wait_file("first-before", h)
    quit_info = wait_file("first-host-quit", h)
    save = Path(quit_info["save_dir"]).resolve()
    assert save.is_relative_to(out), save
    checkpoint = save / "reprise.sav"
    original_sha = hashlib.sha256(checkpoint.read_bytes()).hexdigest()
    wanted = {"positions": before["host"]["positions"], "rooms": before["host"]["rooms"], "save_dir": str(save)}
    (out / "resume-wanted").write_text(json.dumps(wanted))
    print("CB37 host confirmed, durable SHA", original_sha, "positions", wanted, flush=True)
    h, g = phase("resume", original_sha)
    results = {r: wait_file(f"resume-{r}-result", p) for r, p in [("host", h), ("guest", g)]}
    assert all(r["ok"] for r in results.values()), results
    result = {"ok": True, "checkpoint_sha256": original_sha, "before": before, "after": results}
    (out / "result.json").write_text(json.dumps(result, indent=2))
    print("CB37RESULT", json.dumps(result), flush=True)
finally:
    for p in procs:
        if p.poll() is None:
            p.kill()
            p.wait(timeout=7)
