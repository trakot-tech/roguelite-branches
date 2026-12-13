#!/usr/bin/env python3
"""Duo natif vérifiant un silence avant le premier accusé et la confirmation de carte."""
from pathlib import Path
import os
import socket
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
GODOT = os.environ.get("GODOT", "godot")


def run(root):
    root.mkdir(exist_ok=True, parents=True)
    env = dict(os.environ, XDG_DATA_HOME=str(root / "xdg"))
    (root / "xdg").mkdir()
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        probe.bind(("127.0.0.1", 0))
        port = probe.getsockname()[1]
    procs = []

    def start(role):
        mode = ["--host", "--bind=127.0.0.1"] if role == "host" else [
            "--join=127.0.0.1", "--stay", "--token=cb33-premier-ack",
        ]
        profile = root / ("hote" if role == "host" else "invite")
        output = root / f"{role}.log"
        with output.open("w") as log:
            proc = subprocess.Popen(
                [GODOT, "--headless", "--path", str(ROOT), "--log-file", str(root / f"{role}-engine.log"),
                 "--script", "res://tests/cb33_first_ack_process.gd", "--", *mode,
                 "--no-guide", "--no-journal", f"--port={port}", f"--save-dir={profile}",
                 f"--cb33-role={role}", f"--cb33-marks={root}"],
                stdout=log, stderr=subprocess.STDOUT, env=env,
            )
        procs.append((proc, output))
        return proc

    try:
        hote = start("host")
        wait_until = time.monotonic() + 15
        while not (root / "host-ready").exists() and time.monotonic() < wait_until and hote.poll() is None:
            time.sleep(0.03)
        if not (root / "host-ready").exists():
            raise RuntimeError("l'hôte n'a pas ouvert le transport")
        if start("quiet").wait(timeout=45) != 0:
            raise RuntimeError("l'invité n'a pas reçu la déconnexion attendue")
        relance = start("return")
        if hote.wait(timeout=45) != 0 or relance.wait(timeout=45) != 0:
            raise RuntimeError("la relance n'a pas été admise correctement")
    finally:
        for proc, log in procs:
            if proc.poll() is None:
                proc.kill()
                proc.wait(timeout=5)
            print(log.read_text(), end="")


if __name__ == "__main__":
    if not sys.platform.startswith("linux"):
        sys.exit("Recette Linux : données utilisateur isolées avec XDG_DATA_HOME.")
    parent = os.environ.get("CB33_REPORT_DIR")
    if parent:
        d = Path(parent).resolve()
        d.mkdir(exist_ok=True, parents=True)
        run(d / "first-ack")
    else:
        with tempfile.TemporaryDirectory(prefix="rb-cb33-") as work:
            run(Path(work))
