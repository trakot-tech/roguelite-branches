#!/usr/bin/env python3
"""Deux processus de jeu ENet et deux dossiers/profils jetables séparés (Linux)."""
import hashlib
import os
from pathlib import Path
import socket
import subprocess
import sys
import tempfile

from run_cb29_session_lock import GODOT, ROOT, wait_file


def run(root):
    host_dir = root / "cb32-profile-hote"
    guest_dir = root / "cb32-profile-invite"
    data = root / "outil"
    data.mkdir()
    xdg = dict(os.environ, XDG_DATA_HOME=str(data))
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        probe.bind(("127.0.0.1", 0))
        port = probe.getsockname()[1]
    procs = []

    def fixture(action, name, directory):
        subprocess.run(
            [GODOT, "--headless", "--path", str(ROOT), "--script", "res://tests/cb32_g09_pair_profile.gd",
             "--", f"--cb32-action={action}", f"--cb32-fixture={name}", f"--cb32-dir={directory}"],
            check=True, timeout=30, env=xdg,
        )

    def start(name, role, directory, mode):
        control = root / name
        control.mkdir()
        userdata = control / "xdg"
        userdata.mkdir()
        with (control / "console.log").open("w") as log:
            proc = subprocess.Popen(
                [GODOT, "--headless", "--path", str(ROOT), "--log-file", str(control / "engine.log"),
                 "--script", "res://tests/cb29_session_process.gd", "--", *mode, "--p04-g09",
                 "--no-guide", "--no-journal", f"--port={port}", f"--save-dir={directory}",
                 f"--cb29-role={role}", f"--cb29-control={control}"],
                stdout=log, stderr=subprocess.STDOUT, env=dict(os.environ, XDG_DATA_HOME=str(userdata)),
            )
        procs.append((proc, control))
        return proc, control

    def digest(path):
        return hashlib.sha256(path.read_bytes()).hexdigest()

    fixture("seed", "avance", host_dir)
    fixture("seed", "duo", guest_dir)
    hfile = host_dir / "profil.sav"
    gfile = guest_dir / "profil.sav"
    host_before, guest_before = digest(hfile), digest(gfile)
    try:
        hote, hc = start("hote", "host", host_dir, ["--host", "--bind=127.0.0.1"])
        assert wait_file(hote, hc, "ready") == str(host_dir)
        assert not (guest_dir / "profil.sav.avant-g09").exists() and digest(gfile) == guest_before
        assert digest(host_dir / "profil.sav.avant-g09") == host_before
        print("CB32 OK hôte seul : son original est copié, profil invité intact", flush=True)
        invite, gc = start("invite", "guest", guest_dir, ["--join=127.0.0.1", "--token=cb32-g09-fixture"])
        assert wait_file(invite, gc, "ready") == str(guest_dir)
        assert digest(guest_dir / "profil.sav.avant-g09") == guest_before
        assert digest(host_dir / "profil.sav.avant-g09") == host_before
        fixture("verify", "avance", host_dir)
        fixture("verify", "duo", guest_dir)
        print("CB32 OK deux processus admis, deux migrations locales, anciens reçus du duo inchangés", flush=True)
        for p, d in reversed(procs):
            (d / "quit").touch()
            assert p.wait(timeout=20) == 0
    finally:
        for p, d in procs:
            if p.poll() is None:
                p.kill()
                p.wait(timeout=5)
            print((d / "console.log").read_text(), end="")


if __name__ == "__main__":
    if not sys.platform.startswith("linux"):
        sys.exit("Recette Linux : données utilisateur isolées avec XDG_DATA_HOME.")
    with tempfile.TemporaryDirectory(prefix="rb-cb32-") as work:
        run(Path(work))
