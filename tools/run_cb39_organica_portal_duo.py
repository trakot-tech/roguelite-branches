#!/usr/bin/env python3
"""True two-process Linux ENet proof, fully isolated XDG and save roots."""
import argparse
import json
import os
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
import time

HERE = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--project", type=Path, default=HERE)
parser.add_argument("--out", type=Path)
parser.add_argument("--variant", choices=("same", "distinct"), default="same")
parser.add_argument("--lag", type=int, default=80)
parser.add_argument("--loss", type=float, default=0.02)
args = parser.parse_args()
if not sys.platform.startswith("linux"):
    parser.error("Linux is required to isolate client data with XDG.")
out = args.out.resolve() if args.out else Path(tempfile.mkdtemp(prefix="rb-cb39-duo-"))
out.mkdir(parents=True, exist_ok=True)
if any(out.iterdir()):
    parser.error("--out must be empty")
with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
    probe.bind(("127.0.0.1", 0))
    port = probe.getsockname()[1]
print("CB39 ENet proof:", out, flush=True)
procs = []

def start(role):
    env = dict(os.environ, GODOT_SILENCE_ROOT_WARNING="1")
    for suffix in ("data", "config", "cache"):
        path = out / (role + "-" + suffix)
        path.mkdir()
        env["XDG_" + suffix.upper() + "_HOME"] = str(path)
    mode = ["--host", "--bind=127.0.0.1", "--hero=sabreur"] if role == "host" else [
        "--join=127.0.0.1", "--hero=mage", "--token=cb39-isolated-guest", "--stay"]
    command = [os.environ.get("GODOT", "godot"), "--headless", "--max-fps", "60",
               "--path", str(args.project.resolve()), "--script", str(HERE / "tests/cb39_organica_portal_duo.gd"),
               "--", *mode, "--coop-biomes-trial", "--organica-trial", "--organica-bloc",
               "--resume", "--no-guide", "--no-journal", f"--lag={args.lag}", f"--loss={args.loss}",
               f"--port={port}", f"--save-dir={out / (role + '-save')}",
               f"--cb39-role={role}", f"--cb39-out={out}", f"--cb39-variant={args.variant}"]
    with (out / f"{role}.log").open("w") as log:
        proc = subprocess.Popen(command, stdout=log, stderr=subprocess.STDOUT, env=env)
    procs.append(proc)
    return proc

try:
    host = start("host")
    until = time.monotonic() + 30
    while not (out / "ready").is_file() and host.poll() is None and time.monotonic() < until:
        time.sleep(0.06)
    assert (out / "ready").is_file(), (out, host.poll())
    guest = start("guest")
    status = host.wait(timeout=68)
    result = json.loads((out / "host-result").read_text())
    print("CB39RESULT", json.dumps(result, ensure_ascii=False), flush=True)
    assert status == 0 and result["ok"], (out, status)
    assert guest.wait(timeout=8) == 0, out
    for role in ("host", "guest"):
        log = (out / f"{role}.log").read_text()
        assert "SCRIPT ERROR:" not in log and "Parse Error" not in log, log
finally:
    for proc in procs:
        if proc.poll() is None:
            proc.kill()
            proc.wait(timeout=7)
