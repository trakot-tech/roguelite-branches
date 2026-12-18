#!/usr/bin/env python3
"""Native physical interact hold, private disposable Linux XDG roots."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

HOME = Path(__file__).resolve().parents[1]
SCRIPT = HOME / "tests" / "cb39_organica_portals_process.gd"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=HOME)
    parser.add_argument("--case", choices=["all", "native", "legacy", "off"], default="all")
    args = parser.parse_args()
    root = args.root.resolve()
    if not sys.platform.startswith("linux") or not (root / "project.godot").is_file():
        parser.error("Linux and an imported Godot project are required")
    out = Path(tempfile.mkdtemp(prefix="rb-cb39-", dir="/tmp"))
    print("CB39 proof:", out, flush=True)
    results = {}
    for role in ["native", "legacy", "off"] if args.case == "all" else [args.case]:
        folder = out / role
        folder.mkdir()
        env = dict(os.environ, GODOT_SILENCE_ROOT_WARNING="1")
        for key in ("XDG_DATA_HOME", "XDG_CACHE_HOME", "XDG_CONFIG_HOME"):
            home = folder / key.lower()
            home.mkdir()
            env[key] = str(home)
        mode = {"native":["--organica-bloc"], "legacy":[], "off":["--solo", "--no-guide"]}[role]
        cmd = [os.environ.get("GODOT", "godot"), "--headless", "--path", str(root), "--script", str(SCRIPT),
               "--", *mode, f"--cb39-role={role}", f"--cb39-proof={folder}"]
        log = folder / (role + ".log")
        with log.open("w") as stream:
            try:
                status = subprocess.run(cmd, stdout=stream, stderr=subprocess.STDOUT, env=env, cwd=root, timeout=60).returncode
            except subprocess.TimeoutExpired:
                status = 124
        proof = folder / (role + ".json")
        result = json.loads(proof.read_text()) if proof.exists() else {}
        results[role] = dict(result, rc=status, log=str(log), ok=status == 0 and result.get("ok", False))
        print(role, json.dumps(results[role], sort_keys=True), flush=True)
    if args.case == "all" and all(v["ok"] for v in results.values()):
        def outcome(role):
            return {key: value for key, value in results[role]["rows"][-1].items() if key in
                    {"result", "biome", "run_live", "block"}}
        results["same_exit"] = {"ok": outcome("native") == outcome("legacy")}
    (out / "result.json").write_text(json.dumps(results, indent=2, sort_keys=True) + "\n")
    return 0 if all(case["ok"] for case in results.values()) else 1


if __name__ == "__main__":
    sys.exit(main())
