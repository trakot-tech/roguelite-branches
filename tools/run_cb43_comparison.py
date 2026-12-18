#!/usr/bin/env python3
"""Compare the same three actual CB42 portal scenes on separate Godot checkouts."""
import argparse
import hashlib
import json
import math
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import tempfile

HOME = Path(__file__).resolve().parents[1]
NAME = "organica_bloc_shots_640"
MODELS = ("04_valve_fermee.png", "05_valve_ouverte.png", "06_coeur_blesse.png")
CAMERA_KEYS = {"hero_feet", "camera_target", "camera_center", "canvas"}
FILES = (
    "project.godot", "scripts/arena/test_arena.gd", "scripts/arena/organica_block_camera.gd",
    "scripts/arena/organica_block_mount.gd", "tests/organica_bloc_shot_portals.gd",
    "tests/organica_bloc_shots.gd", "tests/organica_bloc_shot_heart.gd",
)


def equal(a, b, tol=0.0):
    if isinstance(a, bool) or isinstance(b, bool):
        return type(a) is type(b) and a == b
    if isinstance(a, (float, int)) and isinstance(b, (float, int)):
        return math.isclose(a, b, rel_tol=0.0, abs_tol=tol)
    if type(a) is not type(b):
        return False
    if isinstance(a, dict):
        return a.keys() == b.keys() and all(equal(a[k], b[k], tol) for k in a)
    if isinstance(a, list):
        return len(a) == len(b) and all(equal(x, y, tol) for x, y in zip(a, b))
    return a == b


def check_png(path):
    with path.open("rb") as f:
        header = f.read(24)
    return (len(header) == 24 and header[:8] == b"\x89PNG\r\n\x1a\n" and header[12:16] == b"IHDR"
            and struct.unpack(">II", header[16:24]) == (640, 360))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--before", type=Path, required=True, help="Extracted imported baseline checkout.")
    parser.add_argument("--after", type=Path, required=True, help="Extracted imported candidate checkout.")
    parser.add_argument("--dry-run", action="store_true", help="Compare deterministic states using actual simulation, no PNG.")
    parser.add_argument("--godot", default=os.environ.get("GODOT", "godot"))
    args = parser.parse_args()
    roots = {"before": args.before.resolve(), "after": args.after.resolve()}
    if not sys.platform.startswith("linux") or roots["before"] == roots["after"]:
        parser.error("Linux and two separate imported project roots are required")
    if not args.dry_run and not (os.environ.get("DISPLAY") or os.environ.get("WAYLAND_DISPLAY")):
        parser.error("no native display detected; use an authorized graphical Linux host, or explicit --dry-run (no screenshots)")
    for r in roots.values():
        if not (r / ".godot/global_script_class_cache.cfg").is_file() or any(not (r / f).is_file() for f in FILES):
            parser.error(f"not an imported CB42-compatible project: {r}")
    out = Path(tempfile.mkdtemp(prefix="rb-cb43-pairs-", dir="/tmp"))
    print("CB43 proof:", out, flush=True)
    results, manifests = {}, {}
    for role, root in roots.items():
        folder = out / role
        folder.mkdir()
        # Copy the imported project (including its caches) into a private
        # run tree so tests never write files into either supplied checkout.
        staged = folder / "project"
        shutil.copytree(root, staged, symlinks=True, ignore=shutil.ignore_patterns(".git"))
        for ext in ("gd", "tscn"):
            dest = staged / "tests" / f"{NAME}.{ext}"
            if dest.exists() or dest.is_symlink():
                dest.unlink()
            shutil.copyfile(HOME / "tests" / f"{NAME}.{ext}", dest)
        env = dict(os.environ, GODOT_SILENCE_ROOT_WARNING="1")
        for key in ("XDG_DATA_HOME", "XDG_CACHE_HOME", "XDG_CONFIG_HOME"):
            home = folder / key.lower()
            home.mkdir()
            env[key] = str(home)
        mode = ["--headless"] if args.dry_run else ["--audio-driver", "Dummy"]
        user = ["--dry-run-bloc-shots"] if args.dry_run else []
        cmd = [args.godot, "--path", str(staged), "--resolution", "640x360", "--fixed-fps", "60", *mode,
               f"res://tests/{NAME}.tscn", "--", f"--out={folder}", *user]
        log = folder / "godot.log"
        with log.open("w") as stream:
            try:
                status = subprocess.run(cmd, stdout=stream, stderr=subprocess.STDOUT, env=env, timeout=100).returncode
            except subprocess.TimeoutExpired:
                status = 124
        manifest = folder / "manifest.json"
        if manifest.is_file():
            manifests[role] = json.loads(manifest.read_text())
        m = manifests.get(role, {})
        valid = (status == 0 and m.get("size") == [640, 360] and m.get("screen") == [640, 360]
                 and m.get("mode") == ("dry-run" if args.dry_run else "native")
                 and set(m.get("states", {})) == set(MODELS)
                 and (not any(folder.glob("*.png")) if args.dry_run else all(
                     (folder / f).is_file() and check_png(folder / f) for f in MODELS)))
        repo_provenance = {f: hashlib.sha256((root / f).read_bytes()).hexdigest() for f in FILES}
        results[role] = {"ok": valid, "exit": status, "log": str(log), "manifest": str(manifest),
                         "selected_source_sha256": repo_provenance}
    matches = {}
    if all(r["ok"] for r in results.values()):
        for shot in MODELS:
            a = manifests["before"]["states"][shot]
            b = manifests["after"]["states"][shot]
            keys = (a.keys() | b.keys()) - {"legend"}
            bad = [k for k in sorted(keys) if not equal(a.get(k), b.get(k), 0.1 if k in CAMERA_KEYS else 0.0)]
            matches[shot] = {"ok": not bad, "mismatches": bad}
    final = {"rendered": not args.dry_run and all(r["ok"] for r in results.values()),
             "runs": results, "pairs": matches,
             "ok": len(matches) == len(MODELS) and all(x["ok"] for x in matches.values())}
    (out / "result.json").write_text(json.dumps(final, indent=2, sort_keys=True) + "\n")
    print("CB43RESULT", json.dumps(final, sort_keys=True), flush=True)
    return 0 if final["ok"] else 1


if __name__ == "__main__":
    sys.exit(main())
