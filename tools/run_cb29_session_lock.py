#!/usr/bin/env python3
"""Vraies sessions Godot natives, exclusivement avec une sauvegarde et des logs jetables."""
import hashlib
import os
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
GODOT = os.environ.get("GODOT", "godot")
REPORT = os.environ.get("CB29_REPORT_DIR")
NO_GUIDE = ["--no-guide", "--no-journal"]


def disk_state(path):
    return {
        str(f.relative_to(path)): (hashlib.sha256(f.read_bytes()).hexdigest(), f.stat().st_mtime_ns)
        if f.is_file() else ("dir", f.stat().st_mtime_ns)
        for f in [path, *path.rglob("*")]
    }


def wait_file(proc, directory, file, seconds=20):
    destination = directory / file
    until = time.monotonic() + seconds
    while time.monotonic() < until:
        if destination.exists():
            return destination.read_text()
        if proc.poll() is not None:
            break
        time.sleep(0.04)
    raise RuntimeError(f"{directory.name}: {file} absent, code {proc.poll()}")


def main(root):
    processes = []
    profiles = root / "data"
    profiles.mkdir()
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        probe.bind(("127.0.0.1", 0))
        port = probe.getsockname()[1]

    def run(name, role, *args):
        d = root / name
        d.mkdir()
        cmd = [GODOT, "--headless", "--path", str(ROOT), "--log-file", str(d / "godot.log"),
               "--script", "res://tests/cb29_session_process.gd", "--", *NO_GUIDE,
               f"--cb29-role={role}", f"--cb29-control={d}", f"--port={port}", *args]
        with (d / "console.log").open("w") as log:
            proc = subprocess.Popen(cmd, stdout=log, stderr=subprocess.STDOUT,
                                    env=dict(os.environ, XDG_DATA_HOME=str(profiles)))
        processes.append((proc, d))
        return proc, d

    def result(proc, directory):
        if proc.wait(timeout=20) != 0:
            raise RuntimeError((directory / "console.log").read_text())

    try:
        # Même XDG et vraie sauvegarde par défaut du menu, pas de répertoire réel utilisateur.
        host, hd = run("hote", "host", "--host", "--bind=127.0.0.1")
        assert wait_file(host, hd, "ready") == "user://save"
        roots = list(profiles.rglob("save"))
        assert len(roots) == 1, roots
        save = roots[0]
        before = disk_state(save)
        checked = []
        for name, role, args in [
            ("solo_bloque", "refuse", ["--solo", f"--save-dir={save}/./"]),
            ("invite_bloque", "refuse", ["--join=127.0.0.1"]),
            ("archive_bloquee", "archive", []),
        ]:
            proc, d = run(name, role, *args)
            result(proc, d)
            assert "écritures SaveStore : 0" in (d / "console.log").read_text(), name
            assert disk_state(save) == before, f"{name}: dossier de l'hôte modifié"
            checked.append(name)
        alias = root / "alias"
        alias.symlink_to(save, target_is_directory=True)
        proc, d = run("lien_bloque", "refuse", "--solo", f"--save-dir={alias}")
        result(proc, d)
        assert disk_state(save) == before, "le lien modifie la sauvegarde"
        checked.append("lien_bloque")
        # Une reprise hôte visible ne doit pas montrer « Abandonner » à la deuxième copie.
        (hd / "seed-recovery").touch()
        wait_file(host, hd, "recovery-seeded")
        occupied = disk_state(save)
        proc, d = run("reprise_hote_bloquee", "refuse", "--solo")
        result(proc, d)
        assert disk_state(save) == occupied, "le point de reprise a changé"
        checked.append("reprise_hote_bloquee")
        (hd / "clear-recovery").touch()
        wait_file(host, hd, "recovery-cleared")
        print("CB29 OK refus sans écriture :", ", ".join(checked), flush=True)

        guest_save = root / "autre_profil"
        guest, gd = run("invite_distinct", "guest", "--join=127.0.0.1",
                        f"--save-dir={guest_save}", "--token=cb29-guest-fixture")
        assert wait_file(guest, gd, "ready") == str(guest_save)
        assert any(guest_save.glob("*.sav")), "profil invité absent"
        (gd / "quit").touch()
        result(guest, gd)
        print("CB29 OK duo réel avec un dossier explicite distinct", flush=True)

        (hd / "retour").touch()
        wait_file(host, hd, "menu")
        resumed, rd = run("libere_menu", "solo", "--solo")
        assert wait_file(resumed, rd, "ready") == "user://save"
        assert host.poll() is None
        (hd / "quit").touch()
        result(host, hd)
        # Interruption brutale, sans la sortie Godot ni le nettoyage de l'arène.
        resumed.kill()
        assert resumed.wait(timeout=5) != 0
        after_crash, ad = run("apres_crash", "solo", "--solo")
        assert wait_file(after_crash, ad, "ready") == "user://save"
        (ad / "quit").touch()
        result(after_crash, ad)
        after_close, cd = run("apres_fermeture", "solo", "--solo")
        assert wait_file(after_close, cd, "ready") == "user://save"
        (cd / "quit").touch()
        result(after_close, cd)
        print("CB29 OK solo, retour au menu, arrêt brutal et fermeture normale", flush=True)
    finally:
        for proc, d in processes:
            if proc.poll() is None:
                proc.kill()
                proc.wait(timeout=5)
            log = (d / "console.log").read_text()
            if "SCRIPT ERROR:" in log or "Parse Error:" in log:
                print(log)
            if REPORT:
                report = Path(REPORT)
                report.mkdir(exist_ok=True, parents=True)
                (report / (d.name + ".log")).write_text(log)


if __name__ == "__main__":
    if not sys.platform.startswith("linux"):
        sys.exit("Recette Linux uniquement : elle isole user:// avec XDG_DATA_HOME.")
    with tempfile.TemporaryDirectory(prefix="rb-save-session-") as work:
        main(Path(work))
