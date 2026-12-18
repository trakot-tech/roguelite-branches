#!/usr/bin/env python3
"""Organica Bloc : vraie confirmation Quitter et nouveau processus sur le même disque."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

DEFAULT_ROOT = Path(__file__).resolve().parents[1]
SCRIPT = DEFAULT_ROOT / "tests" / "cb37_organica_resume_process.gd"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=DEFAULT_ROOT, help="Checkout du jeu à tester.")
    parser.add_argument("--case", choices=["all", "room", "upper", "off", "future"], default="all")
    parser.add_argument("--fixture", type=Path, help="Copie à réaliser d'une session room déjà produite par la recette.")
    args = parser.parse_args()
    if args.case == "future":
        if args.fixture is None or not args.fixture.resolve().as_posix().startswith("/tmp/rb-cb37-") or not (args.fixture / "expected.json").is_file():
            parser.error("--case future exige --fixture /tmp/rb-cb37-…/room")
    if not sys.platform.startswith("linux"):
        parser.error("Données de test XDG isolées : Linux.")
    root = args.root.resolve()
    out = Path(tempfile.mkdtemp(prefix="rb-cb37-", dir="/tmp"))
    print(f"CB37 preuves : {out}", flush=True)

    def launch(folder, role, seed=0, shaft=False):
        env = dict(os.environ, GODOT_SILENCE_ROOT_WARNING="1")
        for key in ("XDG_DATA_HOME", "XDG_CACHE_HOME", "XDG_CONFIG_HOME"):
            home = folder / key.lower()
            home.mkdir(exist_ok=True)
            env[key] = str(home)
        mode = ["--solo", "--no-guide"] if role == "off" else ["--organica-bloc"]
        if shaft:
            mode.append("--cb37-upper-shaft")
        cmd = [os.environ.get("GODOT", "godot"), "--headless", "--path", str(root),
               "--script", str(SCRIPT), "--", *mode, f"--cb37-role={role}",
               f"--cb37-proof={folder}", f"--cb37-seed={seed}"]
        log = folder / f"{role}.log"
        try:
            with log.open("w") as stream:
                ret = subprocess.run(cmd, stdout=stream, stderr=subprocess.STDOUT, env=env, cwd=root, timeout=70)
        except subprocess.TimeoutExpired:
            return False, {"reason": "timeout du processus", "log": str(log)}
        evidence = folder / f"{role}.json"
        data = json.loads(evidence.read_text()) if evidence.exists() else {}
        if role == "write" and ret.returncode == 0:
            evidence = folder / "confirmed.json"
            data = json.loads(evidence.read_text()) if evidence.exists() else {}
        data.update(rc=ret.returncode, log=str(log))
        return ret.returncode == 0 and data.get("ok", False), data

    def staged(name, seed, shaft):
        folder = out / name
        folder.mkdir()
        results = []
        wrote, write_result = launch(folder, "write", seed, shaft)
        results.append(write_result)
        if not wrote:
            return False, results
        ok, resumed = launch(folder, "resume", seed, shaft)
        results.append(resumed)
        if name == "room":
            legacy = out / "legacy"
            shutil.copytree(folder, legacy)
            saves = list((legacy / "xdg_data_home").rglob("organica_bloc/reprise.sav"))
            if len(saves) != 1 or not (legacy / "legacy.sav").exists():
                return False, results + [{"reason": "seuil historique naturel introuvable"}]
            for suffix in ("", ".bak"):
                source = legacy / ("legacy.sav" + suffix)
                target = Path(str(saves[0]) + suffix)
                if source.exists():
                    shutil.copyfile(source, target)
                elif target.exists():
                    target.unlink()
            old_ok, old = launch(legacy, "legacy", seed)
            results.append(old)
            future = out / "future"
            shutil.copytree(folder, future)
            future_ok, future_result = launch(future, "future", seed)
            results.append(future_result)
            ok = ok and old_ok and future_ok
        return ok, results

    results = {}
    if args.case == "future":
        future = out / "future"
        shutil.copytree(args.fixture, future)
        results["future"] = launch(future, "future", 51803)
    if args.case in ("all", "off"):
        folder = out / "off"
        folder.mkdir()
        results["off"] = launch(folder, "off")
    if args.case in ("all", "room"):
        results["room"] = staged("room", 51803, False)
    if args.case in ("all", "upper"):
        results["upper"] = staged("upper", 91827, True)
    (out / "result.json").write_text(json.dumps(results, indent=2, sort_keys=True) + "\n")
    print("CB37RESULT", json.dumps(results, sort_keys=True))
    return 0 if all(case[0] for case in results.values()) else 1


if __name__ == "__main__":
    sys.exit(main())
