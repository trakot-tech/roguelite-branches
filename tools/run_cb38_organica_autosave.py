#!/usr/bin/env python3
"""Real Linux Godot processes; isolated XDG; external SIGKILL after witness."""
import argparse
import json
import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import time

HOME = Path(__file__).resolve().parents[1]
SCRIPT = HOME / "tests" / "cb38_organica_autosave_process.gd"


def read(path):
    return json.loads(path.read_text()) if path.is_file() else {}


def run(root, folder, role, seed, control=False):
    env = dict(os.environ, GODOT_SILENCE_ROOT_WARNING="1")
    for key in ("XDG_DATA_HOME", "XDG_CACHE_HOME", "XDG_CONFIG_HOME"):
        home = folder / key.lower()
        home.mkdir(exist_ok=True)
        env[key] = str(home)
    mode = ["--solo", "--no-guide"] if role == "off" else ["--organica-bloc"]
    cmd = [os.environ.get("GODOT", "godot"), "--headless", "--path", str(root),
           "--script", str(SCRIPT), "--", *mode, f"--cb38-role={role}",
           f"--cb38-proof={folder}", f"--cb38-seed={seed}"]
    log = folder / (role + ".log")
    with log.open("w") as stream, subprocess.Popen(cmd, cwd=root, env=env, stdout=stream, stderr=subprocess.STDOUT) as child:
        deadline = time.monotonic() + 55
        ready = {}
        while child.poll() is None and time.monotonic() < deadline:
            if role == "write":
                ready = read(folder / "ready.json")
                if ready:
                    child.send_signal(signal.SIGKILL)
                    break
            time.sleep(0.025)
        if child.poll() is None:
            try:
                child.wait(timeout=1)
            except subprocess.TimeoutExpired:
                child.kill()
                child.wait()
                return {"ok": False, "reason": "external deadline", "log": str(log)}
        rc = child.returncode
    result = read(folder / (role + ".json"))
    if role == "write":
        if control:
            seam = read(folder / "seam.json")
            result["ok"] = bool(rc == 1 and seam and result.get("stage") == 4 and result.get("durable", {}).get("room") != seam.get("target"))
            result["physical_seam"] = seam
        elif ready:
            result = dict(ready, ok=rc == -signal.SIGKILL, stopped_with="SIGKILL")
        else:
            result["ok"] = False
    else:
        result["ok"] = rc == 0 and result.get("ok", False)
    return dict(result, rc=rc, log=str(log))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=HOME)
    parser.add_argument("--seeds", default="51803,91827")
    parser.add_argument("--baseline", action="store_true", help="Require a real seam plus absence of its durable position on the old build.")
    parser.add_argument("--no-off", action="store_true")
    args = parser.parse_args()
    if not sys.platform.startswith("linux") or not (args.root / "project.godot").is_file():
        parser.error("Linux and an imported Godot project are required")
    root = args.root.resolve()
    out = Path(tempfile.mkdtemp(prefix="rb-cb38-", dir="/tmp"))
    print("CB38 proof:", out, flush=True)
    results = {}
    if not args.no_off and not args.baseline:
        folder = out / "off"
        folder.mkdir()
        results["off"] = run(root, folder, "off", 0)
    for seed in map(int, args.seeds.split(",")):
        folder = out / str(seed)
        folder.mkdir()
        write = run(root, folder, "write", seed, args.baseline)
        results[f"{seed}-write"] = write
        if write["ok"] and not args.baseline:
            results[f"{seed}-resume"] = run(root, folder, "resume", seed)
        print(f"CB38 seed {seed}:", json.dumps(write, sort_keys=True), flush=True)
    (out / "result.json").write_text(json.dumps(results, indent=2, sort_keys=True) + "\n")
    print("CB38RESULT", json.dumps(results, sort_keys=True), flush=True)
    return 0 if all(case["ok"] for case in results.values()) else 1


if __name__ == "__main__":
    sys.exit(main())
