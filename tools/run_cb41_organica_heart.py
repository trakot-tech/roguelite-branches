#!/usr/bin/env python3
"""Native physical heart departure, real Quit, and three disposable processes."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

HOME = Path(__file__).resolve().parents[1]
SCRIPT = HOME / "tests" / "cb41_organica_heart_process.gd"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=HOME)
    parser.add_argument("--case", choices=["all", "off", "write"], default="all")
    parser.add_argument("--baseline", action="store_true", help="Require the old subtle scar route (same wounds/physics).")
    args = parser.parse_args()
    root = args.root.resolve()
    if not sys.platform.startswith("linux") or not (root / "project.godot").is_file():
        parser.error("Linux and an imported Godot project are required")
    out = Path(tempfile.mkdtemp(prefix="rb-cb41-", dir="/tmp"))
    print("CB41 proof:", out, flush=True)

    def launch(folder, role):
        env = dict(os.environ, GODOT_SILENCE_ROOT_WARNING="1")
        for key in ("XDG_DATA_HOME", "XDG_CACHE_HOME", "XDG_CONFIG_HOME"):
            home = folder / key.lower()
            home.mkdir(exist_ok=True)
            env[key] = str(home)
        mode = ["--organica-bloc"] if role != "off" else []
        if args.baseline:
            mode.append("--cb41-baseline")
        cmd = [os.environ.get("GODOT", "godot"), "--headless", "--path", str(root), "--script", str(SCRIPT),
               "--", *mode, f"--cb41-proof={folder}", f"--cb41-role={role}"]
        log = folder / (role + ".log")
        with log.open("w") as stream:
            try:
                status = subprocess.run(cmd, stdout=stream, stderr=subprocess.STDOUT, env=env, cwd=root, timeout=65).returncode
            except subprocess.TimeoutExpired:
                status = 124
        file = folder / (("confirmed" if status == 0 else "write") + ".json" if role == "write" else role + ".json")
        result = json.loads(file.read_text()) if file.exists() else {}
        if role == "write" and status == 0 and (folder / "expected.json").is_file():
            result["witness"] = json.loads((folder / "expected.json").read_text())
        result = dict(result, rc=status, log=str(log), ok=status == 0 and result.get("ok", False))
        print(role, json.dumps(result, sort_keys=True), flush=True)
        return result

    results = {}
    if args.case in ("all", "write"):
        folder = out / "run"
        folder.mkdir()
        results["write"] = launch(folder, "write")
        if args.case == "all" and results["write"]["ok"]:
            legacy = out / "legacy"
            shutil.copytree(folder, legacy)
            primary, = (legacy / "xdg_data_home").rglob("organica_bloc/reprise.sav")
            shutil.copyfile(legacy / "healthy_hall.sav", primary)
            backup = Path(str(primary) + ".bak")
            shutil.copyfile(legacy / "healthy_hall.sav", backup)
            results["resume"] = launch(folder, "resume")
            results["legacy"] = launch(legacy, "legacy")
    if args.case in ("all", "off"):
        folder = out / "off"
        folder.mkdir()
        results["off"] = launch(folder, "off")
    (out / "result.json").write_text(json.dumps(results, indent=2, sort_keys=True) + "\n")
    return 0 if all(case["ok"] for case in results.values()) else 1


if __name__ == "__main__":
    sys.exit(main())
