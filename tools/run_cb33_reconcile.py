#!/usr/bin/env python3
"""Duo natif : interruption brève des commandes, transport jamais interrompu."""
import json
import os
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
GODOT = os.environ.get("GODOT", "godot")


def run(report):
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        probe.bind(("127.0.0.1", 0))
        port = probe.getsockname()[1]
    procs = []

    def start(role):
        mode = (
            ["--host", "--bind=127.0.0.1", "--hero=sabreur"] if role == "host"
            else ["--join=127.0.0.1", "--stay", "--token=cb33-reconcile-test", "--hero=mage"]
        )
        env = dict(os.environ, GODOT_SILENCE_ROOT_WARNING="1")
        for key in ("XDG_DATA_HOME", "XDG_CACHE_HOME", "XDG_CONFIG_HOME"):
            home = report / f"{role}-{key.lower()}"
            home.mkdir()
            env[key] = str(home)
        log = report / f"{role}.log"
        with log.open("w") as stream:
            proc = subprocess.Popen(
                [GODOT, "--headless", "--max-fps", "60", "--path", str(ROOT),
                 "--script", "res://tests/cb33_reconcile_process.gd", "--", *mode,
                 "--no-guide", "--no-journal", f"--port={port}", f"--save-dir={report / role}",
                 f"--cb33-role={role}", f"--cb33-markers={report}"],
                stdout=stream, stderr=subprocess.STDOUT, env=env,
            )
        procs.append((role, proc, log))
        return proc

    try:
        host = start("host")
        until = time.monotonic() + 15
        while not (report / "host-ready").exists() and time.monotonic() < until and host.poll() is None:
            time.sleep(0.03)
        if not (report / "host-ready").exists():
            raise RuntimeError("l'hôte n'a pas ouvert ENet")
        guest = start("guest")
        exit_host = host.wait(timeout=32)
        exit_guest = guest.wait(timeout=8)
        out = {"port": port, "exit_host": exit_host, "exit_guest": exit_guest}
        for role in ("host", "guest"):
            result = report / f"{role}-result"
            out[role] = json.loads(result.read_text()) if result.exists() else {}
        print("CB33RESULT", json.dumps(out, sort_keys=True))
        return 0 if exit_host == exit_guest == 0 else 1
    finally:
        for role, proc, log in procs:
            if proc.poll() is None:
                proc.kill()
                proc.wait(timeout=5)
            if proc.returncode:
                print(f"{role}: {log}", file=sys.stderr)


if __name__ == "__main__":
    if not sys.platform.startswith("linux"):
        sys.exit("Recette Linux : données utilisateur isolées avec XDG_DATA_HOME.")
    parent = os.environ.get("CB33_REPORT_DIR")
    if parent:
        Path(parent).mkdir(parents=True, exist_ok=True)
    path = Path(tempfile.mkdtemp(prefix="rb-cb33-", dir=parent)).resolve()
    print(f"CB33 preuves : {path}", flush=True)
    sys.exit(run(path))
