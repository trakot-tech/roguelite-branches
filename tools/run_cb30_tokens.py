#!/usr/bin/env python3
"""Recette jetons native : processus jetables, une seule courte liaison ENet locale."""
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import time

if not sys.platform.startswith("linux"):
    raise SystemExit("Recette jetable Linux uniquement (XDG_DATA_HOME).")

root = pathlib.Path(tempfile.mkdtemp(prefix="cb30-token-"))
print(f"CB30 journaux : {root}", flush=True)
command = [os.getenv("GODOT", "godot"), "--headless", "--path", ".", "--script",
           "res://tests/cb30_token_process.gd", "--"]
port = os.getenv("CB30_TEST_PORT", "29472")


def start(kind, fixture, label):
    folder = root / fixture
    for part in ("data", "cache", "config"):
        (folder / part).mkdir(parents=True, exist_ok=True)
    env = dict(os.environ, XDG_DATA_HOME=str(folder / "data"), CB30_FIXTURE_DATA=str(folder / "data"),
               XDG_CACHE_HOME=str(folder / "cache"), XDG_CONFIG_HOME=str(folder / "config"))
    log = root / (label + ".log")
    with log.open("wb") as stream:
        process = subprocess.Popen(command + [f"--cb30-case={kind}", f"--cb30-port={port}"],
                                   env=env, stdout=stream, stderr=subprocess.STDOUT)
    return process, log


def finish(process, log):
    text = ""
    try:
        if process.wait(timeout=20) == 0:
            text = log.read_text()
    finally:
        if process.poll() is None:
            process.kill()
            process.wait()
    assert text and "CB30TOKEN KO" not in text and "SCRIPT ERROR" not in text, log
    print("\n".join(l for l in text.splitlines() if l.startswith("CB30TOKEN ")), flush=True)
    return text


if __name__ == "__main__":
    d1 = finish(*start("durable", "durable", "durable-1"))
    d2 = finish(*start("durable", "durable", "durable-2-processus"))
    ids1 = re.findall(r"^CB30HASH (\S+ [0-9a-f]{64})$", d1, re.M)
    ids2 = re.findall(r"^CB30HASH (\S+ [0-9a-f]{64})$", d2, re.M)
    assert len(set(ids1)) == 2 and ids1 == ids2
    print("CB30 OK mêmes empreintes des deux jetons après relance du processus", flush=True)
    for case in ("normal-refusal", "experimental-refusal"):
        for launch in (1, 2):
            finish(*start(case, case, f"{case}-{launch}"))
    host, hlog = start("pilot-host", "hote", "pilot-host")
    try:
        until = time.monotonic() + 8
        while host.poll() is None and "CB30PILOT_READY" not in hlog.read_text() and time.monotonic() < until:
            time.sleep(0.05)
        assert host.poll() is None and "CB30PILOT_READY" in hlog.read_text(), hlog
        finish(*start("pilot-client", "pilote-refuse", "pilot-client"))
        result = finish(host, hlog)
        assert "demande de connexion du pair" not in result, hlog
        print("CB30 OK aucune demande d'admission reçue par l'hôte", flush=True)
    finally:
        if host.poll() is None:
            host.terminate()
            host.wait()
