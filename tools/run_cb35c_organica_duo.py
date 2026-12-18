#!/usr/bin/env python3
"""Organica Bloc : deux vrais Godot/ENet avec sorties et données jetables séparées."""
import argparse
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


def run_case(out, mode):
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        probe.bind(("127.0.0.1", 0))
        port = probe.getsockname()[1]
    processes = []

    def start(role):
        env = dict(os.environ, GODOT_SILENCE_ROOT_WARNING="1")
        for key in ("XDG_DATA_HOME", "XDG_CACHE_HOME", "XDG_CONFIG_HOME"):
            home = out / f"{role}-{key.lower()}"
            home.mkdir()
            env[key] = str(home)
        mode_args = (
            ["--host", "--bind=127.0.0.1", "--hero=sabreur"] if role == "host"
            else ["--join=127.0.0.1", "--stay", "--hero=mage", "--token=cb35c-native-test"]
        )
        flags = ["--coop-biomes-trial", "--organica-trial"]
        if mode == "on":
            flags.append("--organica-bloc")
        log = out / f"{role}.log"
        with log.open("w") as stream:
            proc = subprocess.Popen(
                [GODOT, "--headless", "--max-fps", "60", "--path", str(ROOT),
                 "--script", "res://tests/cb35c_organica_duo_process.gd", "--", *mode_args, *flags,
                 "--no-guide", "--no-journal", "--lag=80", "--loss=0.02", f"--port={port}", f"--save-dir={out / role}",
                 f"--cb35c-case={mode}", f"--cb35c-role={role}", f"--cb35c-marks={out}"],
                stdout=stream, stderr=subprocess.STDOUT, env=env,
            )
        processes.append((role, proc, log))
        return proc

    result = {"mode": mode, "port": port, "reports": {}}
    try:
        h = start("host")
        until = time.monotonic() + 17
        while not (out / "host-ready").exists() and time.monotonic() < until and h.poll() is None:
            time.sleep(0.03)
        if not (out / "host-ready").exists():
            result["error"] = "L’hôte ne démarre pas, consulter host.log."
            return 1, result
        g = start("guest")
        end = time.monotonic() + 36
        result["host_rc"] = h.wait(timeout=max(1, end - time.monotonic()))
        result["guest_rc"] = g.wait(timeout=max(1, end - time.monotonic()))
        for role in ("host", "guest"):
            p = out / f"{role}-result"
            result["reports"][role] = json.loads(p.read_text()) if p.is_file() else {}
        ok = (result["host_rc"] == result["guest_rc"] == 0
              and all(report.get("ok") for report in result["reports"].values()))
        return (0 if ok else 1), result
    except subprocess.TimeoutExpired:
        result["error"] = "Délai de la recette dépassé, consulter les journaux conservés."
        return 1, result
    finally:
        for role, proc, log in processes:
            if proc.poll() is None:
                proc.kill()
                proc.wait(timeout=5)
            if proc.returncode:
                print(f"{role}: {log}", file=sys.stderr)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--case", choices=["on", "off", "both"], default="both")
    args = parser.parse_args()
    if not sys.platform.startswith("linux"):
        parser.error("Données utilisateur isolées avec XDG_DATA_HOME (Linux).")
    parent = os.environ.get("CB35C_REPORT_DIR")
    if parent:
        Path(parent).mkdir(parents=True, exist_ok=True)
    root = Path(tempfile.mkdtemp(prefix="rb-cb35c-", dir=parent)).resolve()
    print(f"CB35C preuves : {root}", flush=True)
    rc = 0
    for name in (["off", "on"] if args.case == "both" else [args.case]):
        out = root / name
        out.mkdir()
        code, result = run_case(out, name)
        (out / "result.json").write_text(json.dumps(result, indent=2, sort_keys=True) + "\n")
        print("CB35CRESULT", json.dumps(result, sort_keys=True), flush=True)
        rc |= code
    return rc


if __name__ == "__main__":
    sys.exit(main())
