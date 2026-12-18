#!/usr/bin/env python3
"""True ENet on localhost; two independent sessions and same-token fresh reconnect."""
import argparse
import json
import os
from pathlib import Path
import signal
import socket
import subprocess
import sys
import tempfile
import time

HOME = Path(__file__).resolve().parents[1]
SCRIPT = HOME / "tests" / "cb40_organica_portal_cut_process.gd"


def read(path):
    return json.loads(path.read_text()) if path.is_file() else {}


def run(project, out, variant):
    with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
        probe.bind(("127.0.0.1", 0))
        port = probe.getsockname()[1]
    procs = []

    def start(role):
        env = dict(os.environ, GODOT_SILENCE_ROOT_WARNING="1")
        owner = "host" if role == "host" else "guest"
        for suffix in ("data", "config", "cache"):
            path = out / (owner + "-" + suffix)
            path.mkdir(exist_ok=True)
            env["XDG_" + suffix.upper() + "_HOME"] = str(path)
        mode = ["--host", "--bind=127.0.0.1", "--hero=sabreur"] if role == "host" else [
            "--join=127.0.0.1", "--hero=mage", "--token=cb40-isolated-guest", "--stay"]
        cmd = [os.environ.get("GODOT", "godot"), "--headless", "--max-fps", "60", "--path", str(project),
               "--script", str(SCRIPT), "--", *mode, "--coop-biomes-trial", "--organica-trial", "--organica-bloc",
               "--resume", "--no-guide", "--no-journal", "--lag=80", "--loss=0.02", f"--port={port}",
               f"--save-dir={out / (owner + '-save')}", f"--cb40-role={role}", f"--cb40-out={out}", f"--cb40-variant={variant}"]
        with (out / f"{role}.log").open("w") as log:
            proc = subprocess.Popen(cmd, stdout=log, stderr=subprocess.STDOUT, env=env)
        procs.append(proc)
        return proc

    def wait_marker(name, max_s, *live):
        deadline = time.monotonic() + max_s
        marker = out / (name + ".json")
        while time.monotonic() < deadline and all(p.poll() is None for p in live):
            if marker.is_file():
                return read(marker)
            time.sleep(0.005 if name == "kill" else 0.030)
        raise RuntimeError(f"No {name} marker; codes={[p.poll() for p in live]}")

    codes = {}
    controls = {}
    try:
        host = start("host")
        wait_marker("ready", 30, host)
        guest = start("guest")
        controls["kill_trigger"] = wait_marker("kill", 42, host, guest)
        guest.send_signal(signal.SIGKILL)
        codes["guest"] = guest.wait(timeout=4)
        if codes["guest"] != -signal.SIGKILL:
            raise RuntimeError("guest was not stopped by actual SIGKILL")
        controls["server_reconnect_allowed"] = wait_marker("reconnect", 12, host)
        resume = start("resume")
        if resume.pid == guest.pid:
            raise RuntimeError("not a distinct OS process")
        controls["pids"] = [host.pid, guest.pid, resume.pid]
        codes["host"] = host.wait(timeout=38)
        codes["resume"] = resume.wait(timeout=8)
        return {"ok":codes == {"guest":-9, "host":0, "resume":0},
                "codes":codes, "controls":controls, "host":read(out / "host-result.json"),
                "resume":read(out / "resume-result.json"), "out":str(out)}
    except (RuntimeError, subprocess.TimeoutExpired) as exc:
        return {"ok":False, "message":str(exc), "codes":codes, "controls":controls, "host":read(out / "host-result.json"),
                "resume":read(out / "resume-result.json"), "out":str(out)}
    finally:
        for proc in procs:
            if proc.poll() is None:
                proc.kill()
                proc.wait(timeout=5)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--project", type=Path, default=HOME)
    parser.add_argument("--variant", choices=("all", "hold", "pending"), default="all")
    args = parser.parse_args()
    project = args.project.resolve()
    if not sys.platform.startswith("linux") or not (project / "project.godot").is_file():
        parser.error("Linux and an imported Godot project are required")
    root = Path(tempfile.mkdtemp(prefix="rb-cb40-", dir="/tmp"))
    print("CB40 ENet proof:", root, flush=True)
    results = {}
    for variant in ["hold", "pending"] if args.variant == "all" else [args.variant]:
        folder = root / variant
        folder.mkdir()
        results[variant] = run(project, folder, variant)
        print(variant, json.dumps(results[variant], sort_keys=True), flush=True)
    (root / "result.json").write_text(json.dumps(results, indent=2, sort_keys=True) + "\n")
    return 0 if all(case["ok"] for case in results.values()) else 1


if __name__ == "__main__":
    sys.exit(main())
